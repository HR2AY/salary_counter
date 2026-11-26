import Foundation

struct BreakTime: Codable, Equatable, Identifiable {
    var id = UUID()
    var start: Int
    var end: Int
}
struct WorkSchedule: Codable, Equatable {
    var hourlyCents: Int64 = 2500
    /// Amount the user typed, in `rateUnit` (cents). Older saves only have `hourlyCents`.
    var rateCents: Int64 = 2500
    /// second, minute, hour, day, or month.
    var rateUnit: String = "hour"
    var weekdays: Set<Int> = [2,3,4,5,6]
    var start = 9 * 60
    var end = 17 * 60
    var breaks = [BreakTime(start: 720, end: 780)]
    var timeZone = TimeZone.current.identifier
    var paidMinutes: Int {
        let rest = breaks.reduce(0) { $0 + max(0, $1.end - $1.start) }
        return max(0, end - start - rest)
    }
    /// Keeps the live counter on an hourly rate derived from the chosen unit.
    mutating func syncHourlyRate() {
        let amount = Double(rateCents)
        let dayHours = Double(paidMinutes) / 60
        let monthHours = dayHours * Double(max(weekdays.count, 1)) * 52 / 12
        let hourly: Double
        switch rateUnit {
        case "second": hourly = amount * 3600
        case "minute": hourly = amount * 60
        case "day": hourly = dayHours > 0 ? amount / dayHours : amount
        case "month": hourly = monthHours > 0 ? amount / monthHours : amount
        default: hourly = amount
        }
        hourlyCents = max(1, Int64(hourly.rounded()))
    }
    private enum CodingKeys: String, CodingKey {
        case hourlyCents, rateCents, rateUnit, weekdays, start, end, breaks, timeZone
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hourlyCents = try c.decodeIfPresent(Int64.self, forKey: .hourlyCents) ?? 2500
        weekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? [2,3,4,5,6]
        start = try c.decodeIfPresent(Int.self, forKey: .start) ?? 9 * 60
        end = try c.decodeIfPresent(Int.self, forKey: .end) ?? 17 * 60
        breaks = try c.decodeIfPresent([BreakTime].self, forKey: .breaks) ?? [BreakTime(start: 720, end: 780)]
        timeZone = try c.decodeIfPresent(String.self, forKey: .timeZone) ?? TimeZone.current.identifier
        rateUnit = try c.decodeIfPresent(String.self, forKey: .rateUnit) ?? "hour"
        rateCents = try c.decodeIfPresent(Int64.self, forKey: .rateCents) ?? hourlyCents
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(hourlyCents, forKey: .hourlyCents)
        try c.encode(rateCents, forKey: .rateCents)
        try c.encode(rateUnit, forKey: .rateUnit)
        try c.encode(weekdays, forKey: .weekdays)
        try c.encode(start, forKey: .start)
        try c.encode(end, forKey: .end)
        try c.encode(breaks, forKey: .breaks)
        try c.encode(timeZone, forKey: .timeZone)
    }
    func validate() throws {
        guard hourlyCents > 0, hourlyCents <= 100_000_000 else { throw QuestError("Enter an hourly rate between $0.01 and $1,000,000.") }
        guard start >= 0, end <= 1439, start < end else { throw QuestError("The shift must start and end on the same day.") }
        guard TimeZone(identifier: timeZone) != nil else { throw QuestError("Invalid time zone.") }
        var last = start
        for b in breaks.sorted(by: { $0.start < $1.start }) {
            guard b.start >= last, b.end > b.start, b.end <= end else { throw QuestError("Breaks must be inside the shift and cannot overlap.") }
            last = b.end
        }
    }
}
struct QuestError: LocalizedError { let message: String; init(_ s: String) { message = s }; var errorDescription: String? { message } }
struct PaidInterval { var start: Date; var end: Date }
struct IncomeSnapshot {
    var cents: Int64
    var earnedMilliseconds: Int64
    var status: String
    var remaining: [PaidInterval]
    var day: Date
}
enum IncomeCalculator {
    static func calculate(at now: Date, schedule s: WorkSchedule) -> IncomeSnapshot {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: s.timeZone) ?? .current
        let day = cal.startOfDay(for: now)
        func date(_ minutes: Int) -> Date {
            cal.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day, matchingPolicy: .nextTime, repeatedTimePolicy: .first)!
        }
        guard s.weekdays.contains(cal.component(.weekday, from: now)) else {
            return .init(cents: 0, earnedMilliseconds: 0, status: "Day off", remaining: [], day: day)
        }
        var pieces: [PaidInterval] = []
        var cursor = s.start
        for b in s.breaks.sorted(by: { $0.start < $1.start }) {
            if cursor < b.start { pieces.append(.init(start: date(cursor), end: date(b.start))) }
            cursor = b.end
        }
        if cursor < s.end { pieces.append(.init(start: date(cursor), end: date(s.end))) }
        let milliseconds = pieces.reduce(Int64(0)) { total, p in
            total + Int64((max(0, min(now, p.end).timeIntervalSince(p.start)) * 1000).rounded(.down))
        }
        let status = now < date(s.start) ? "Shift starts soon" : now >= date(s.end) ? "Shift complete" : pieces.contains(where: { now >= $0.start && now < $0.end }) ? "On the clock" : "On a break"
        let remaining = pieces.filter { $0.end > now }.map { PaidInterval(start: max(now, $0.start), end: $0.end) }
        return .init(cents: milliseconds * s.hourlyCents / 3_600_000, earnedMilliseconds: milliseconds, status: status, remaining: remaining, day: day)
    }
    static func eta(targetCents: Int64, snapshot: IncomeSnapshot, schedule: WorkSchedule) -> Date? {
        // Solve against unrounded earnings, rather than adding a rounded balance.
        let neededMS = (targetCents * 3_600_000 + schedule.hourlyCents - 1) / schedule.hourlyCents
        var seconds = Double(max(0, neededMS - snapshot.earnedMilliseconds)) / 1000
        for interval in snapshot.remaining {
            let duration = interval.end.timeIntervalSince(interval.start)
            if seconds <= duration { return interval.start.addingTimeInterval(seconds) }
            seconds -= duration
        }
        return nil
    }
}
struct Product: Identifiable, Equatable {
    var id: String
    var name: String
    var cents: Int64
    var emoji: String
    var icon: String
    var widgetName: String {
        let labels = [
            "Labubu / Crybaby Charm":"Labubu / Crybaby",
            "BABYMONS7ER Mini Album":"BABYMONS7ER",
            "Jellycat Amuseables":"Jellycat Plush",
            "Spotify Premium Gift Card (3–6 mo)":"Spotify Premium",
            "Anker MagGo Power Bank":"Anker MagGo",
            "Sony DualSense Controller":"Sony DualSense",
            "Stanley Quencher 40 oz":"Stanley 40 oz",
            "The Weeknd Concert Ticket":"The Weeknd",
            "GTA VI PS5 Disc":"GTA VI · PS5",
            "Jacquemus Cuerda Cardholder":"Jacquemus Cuerda",
            "NYC–Miami Nonstop Round Trip":"NYC ⇄ Miami"
        ]
        return labels[name] ?? name
    }
    var chineseName: String? {
        switch id {
        case "labubu": return "Labubu挂件"
        case "babymonster": return "BABYMONSTER专辑"
        case "jellycat": return "Jellycat玩偶"
        case "duolingo": return "多邻国Super"
        case "spotify": return "Spotify会员卡"
        case "anker": return "安克充电宝"
        case "stanley": return "Stanley杯"
        case "dualsense": return "DualSense手柄"
        case "weeknd": return "威肯演唱会门票"
        case "gta6": return "GTA6光盘"
        case "jacquemus": return "Jacquemus卡包"
        case "miami": return "纽约⇄迈阿密机票"
        default: return nil
        }
    }
}
enum ProductCSV {
    static let example = """
    id,name,price_usd,emoji,icon
    labubu,Labubu / Crybaby Charm,18.50,🧸,labubu
    babymonster,BABYMONS7ER Mini Album,25.00,💿,babymonster
    jellycat,Jellycat Amuseables,31.50,🧸,jellycat
    duolingo,Duolingo Super,46.00,🦉,duolingo
    spotify,Spotify Premium Gift Card (3–6 mo),49.50,🎵,spotify
    anker,Anker MagGo Power Bank,50.00,🔋,anker
    stanley,Stanley Quencher 40 oz,50.00,🥤,stanley
    dualsense,Sony DualSense Controller,59.00,🎮,dualsense
    weeknd,The Weeknd Concert Ticket,67.00,🎟️,weeknd
    gta6,GTA VI PS5 Disc,79.99,💿,gta6
    jacquemus,Jacquemus Cuerda Cardholder,127.00,👛,jacquemus
    miami,NYC–Miami Nonstop Round Trip,226.50,✈️,miami
    """ + "\n"
    static func parse(_ text: String) throws -> [Product] {
        // RFC-style quoted fields, escaped quotes and multiline UTF-8 names.
        let chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n"))
        var rows: [(Int,[String])] = []; var row: [String] = []; var field = ""
        var quoted = false; var closed = false; var line = 1; var rowLine = 1; var i = 0
        while i < chars.count {
            let c = chars[i]
            if quoted {
                if c == "\"" {
                    if i+1 < chars.count && chars[i+1] == "\"" { field.append("\""); i += 1 }
                    else { quoted = false; closed = true }
                } else { field.append(c); if c == "\n" { line += 1 } }
            } else if c == "," { row.append(field); field = ""; closed = false }
            else if c == "\n" {
                row.append(field); if !row.allSatisfy({ $0.isEmpty }) { rows.append((rowLine,row)) }
                row = []; field = ""; closed = false; line += 1; rowLine = line
            } else if c == "\"" && field.isEmpty && !closed { quoted = true }
            else {
                if closed || c == "\"" { throw QuestError("Line \(line): malformed quoted field.") }
                field.append(c)
            }
            i += 1
        }
        guard !quoted else { throw QuestError("Line \(rowLine): unclosed quote.") }
        row.append(field); if !row.allSatisfy({ $0.isEmpty }) { rows.append((rowLine,row)) }
        guard let header = rows.first, header.1 == ["id","name","price_usd","emoji","icon"] else { throw QuestError("Line 1: expected id,name,price_usd,emoji,icon.") }
        var ids = Set<String>(); var products: [Product] = []
        for (n, r) in rows.dropFirst() {
            guard r.count == 5 else { throw QuestError("Line \(n): expected 5 columns.") }
            let id = r[0].trimmingCharacters(in: .whitespaces)
            let name = r[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, !name.isEmpty, name.count <= 80 else { throw QuestError("Line \(n): ID and name are required; name limit is 80 characters.") }
            guard r[2].range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
                  let decimal = Decimal(string: r[2], locale: Locale(identifier: "en_US_POSIX")) else { throw QuestError("Line \(n): price must be positive USD with at most 2 decimals.") }
            let cents = NSDecimalNumber(decimal: decimal * 100).int64Value
            guard cents > 0, cents <= 100_000_000 else { throw QuestError("Line \(n): price is out of range.") }
            guard ids.insert(id).inserted else { throw QuestError("Line \(n): duplicate ID.") }
            products.append(.init(id: id, name: name, cents: cents, emoji: r[3], icon: r[4]))
        }
        guard !products.isEmpty else { throw QuestError("Line 2: add at least one product.") }
        return products.enumerated().sorted { $0.element.cents == $1.element.cents ? $0.offset < $1.offset : $0.element.cents < $1.element.cents }.map(\.element)
    }
}
struct AchievementSnapshot {
    var previous: Product?
    var next: Product?
    var progress: Double
    var previousGroup: [Product]
    var nextGroup: [Product]
}
enum AchievementEngine {
    static func snapshot(cents: Int64, products: [Product]) -> AchievementSnapshot {
        let previousPrice = products.last { $0.cents <= cents }?.cents
        let previousGroup = products.filter { $0.cents == previousPrice }
        let previous = previousGroup.first
        let next = products.first { $0.cents > cents }
        let lower = previous?.cents ?? 0
        let progress = next.map { Double(cents - lower) / Double($0.cents - lower) } ?? 1
        return .init(previous: previous, next: next, progress: max(0, min(1, progress)), previousGroup: previousGroup, nextGroup: products.filter { $0.cents == next?.cents })
    }
}
struct DemoClock {
    var startingCents: Int64 = 400
    var accumulated: TimeInterval = 0
    var started: TimeInterval?
    mutating func restart(at time: TimeInterval) { accumulated = 0; started = time }
    mutating func toggle(at time: TimeInterval) {
        if let start = started { accumulated += max(0,time-start); started = nil } else { started = time }
    }
    func cents(at time: TimeInterval) -> Int64 { startingCents + Int64(((accumulated + (started.map { max(0,time-$0) } ?? 0)) * 200).rounded(.down)) }
}
enum MoneyRate {
    /// 2026-11-26 美元兑人民币银行中间价：1 USD = 6.6634 CNY。
    static let cnyPerUsd = 6.6634
    static func cnyCents(fromUsdCents cents: Int64) -> Int64 {
        Int64((Double(cents) * cnyPerUsd).rounded())
    }
    static func usdCents(fromCnyCents cents: Int64) -> Int64 {
        max(1, Int64((Double(cents) / cnyPerUsd).rounded()))
    }
}
func money(_ cents: Int64, symbol: String = "$") -> String {
    let sign = cents < 0 ? "-" : ""
    let value = abs(cents)
    return String(format: "%@%@%lld.%02lld", sign, symbol, value / 100, value % 100)
}
