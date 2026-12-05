import Foundation

struct BreakTime: Codable, Equatable, Identifiable {
    var id = UUID()
    var start: Int
    var end: Int
}
struct WorkSchedule: Codable, Equatable {
    /// Daily take-home pay in CNY fen.
    var rateCents: Int64 = 116_610
    var weekdays: Set<Int> = [2,3,4,5,6]
    var start = 9 * 60
    var end = 17 * 60
    var breaks = [BreakTime(start: 720, end: 780)]
    var timeZone = TimeZone.current.identifier
    var paidMinutes: Int {
        let rest = breaks.reduce(0) { $0 + max(0, $1.end - $1.start) }
        return max(0, end - start - rest)
    }
    private enum CodingKeys: String, CodingKey {
        case hourlyCents, rateCents, rateUnit, currency, weekdays, start, end, breaks, timeZone
    }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weekdays = try c.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? [2,3,4,5,6]
        start = try c.decodeIfPresent(Int.self, forKey: .start) ?? 9 * 60
        end = try c.decodeIfPresent(Int.self, forKey: .end) ?? 17 * 60
        breaks = try c.decodeIfPresent([BreakTime].self, forKey: .breaks) ?? [BreakTime(start: 720, end: 780)]
        timeZone = try c.decodeIfPresent(String.self, forKey: .timeZone) ?? TimeZone.current.identifier
        let amount = try c.decodeIfPresent(Int64.self, forKey: .rateCents)
            ?? c.decodeIfPresent(Int64.self, forKey: .hourlyCents) ?? 2500
        let currency = try c.decodeIfPresent(String.self, forKey: .currency)
        if currency == "CNY" {
            rateCents = amount
        } else {
            // Earlier versions stored USD and allowed several pay periods.
            let unit = try c.decodeIfPresent(String.self, forKey: .rateUnit) ?? "hour"
            let daily: Double
            switch unit {
            case "second": daily = Double(amount) * Double(paidMinutes) * 60
            case "minute": daily = Double(amount) * Double(paidMinutes)
            case "day": daily = Double(amount)
            case "month": daily = Double(amount) * 12 / (Double(max(weekdays.count, 1)) * 52)
            default: daily = Double(amount) * Double(paidMinutes) / 60
            }
            guard daily.isFinite, daily > 0, daily <= 100_000_000 else {
                throw QuestError("原工资金额超出范围，请重新设置日薪。")
            }
            rateCents = Int64((daily * MoneyRate.cnyPerUsd).rounded())
        }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(rateCents, forKey: .rateCents)
        try c.encode("day", forKey: .rateUnit)
        try c.encode("CNY", forKey: .currency)
        try c.encode(weekdays, forKey: .weekdays)
        try c.encode(start, forKey: .start)
        try c.encode(end, forKey: .end)
        try c.encode(breaks, forKey: .breaks)
        try c.encode(timeZone, forKey: .timeZone)
    }
    func validate() throws {
        guard rateCents > 0, rateCents <= 100_000_000 else { throw QuestError("每日工资须在 ¥0.01 至 ¥1,000,000 之间。") }
        guard start >= 0, end <= 1439, start < end else { throw QuestError("上班时间须早于下班时间，且在同一天内。") }
        guard TimeZone(identifier: timeZone) != nil else { throw QuestError("Invalid time zone.") }
        var last = start
        for b in breaks.sorted(by: { $0.start < $1.start }) {
            guard b.start >= last, b.end > b.start, b.end <= end else { throw QuestError("休息时段须在上下班时间内，且不能重叠。") }
            last = b.end
        }
        guard paidMinutes > 0 else { throw QuestError("每天须保留至少一分钟的计薪时间。") }
    }
}
struct QuestError: LocalizedError { let message: String; init(_ s: String) { message = s }; var errorDescription: String? { message } }
struct PaidInterval { var start: Date; var end: Date }
struct IncomeSnapshot {
    var cents: Int64
    var earnedMilliseconds: Int64
    var totalMilliseconds: Int64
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
            return .init(cents: 0, earnedMilliseconds: 0, totalMilliseconds: 0, status: "Day off", remaining: [], day: day)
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
        let totalMilliseconds = pieces.reduce(Int64(0)) { $0 + Int64(($1.end.timeIntervalSince($1.start) * 1000).rounded(.down)) }
        let cents = totalMilliseconds > 0 ? milliseconds * s.rateCents / totalMilliseconds : 0
        return .init(cents: cents, earnedMilliseconds: milliseconds, totalMilliseconds: totalMilliseconds, status: status, remaining: remaining, day: day)
    }
    static func eta(targetCents: Int64, snapshot: IncomeSnapshot, schedule: WorkSchedule) -> Date? {
        // Solve against unrounded earnings, rather than adding a rounded balance.
        guard targetCents >= 0, targetCents <= schedule.rateCents, schedule.rateCents > 0, snapshot.totalMilliseconds > 0 else { return nil }
        let neededMS = (targetCents * snapshot.totalMilliseconds + schedule.rateCents - 1) / schedule.rateCents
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
            "Anker MagGo Power Bank":"Anker MagGo",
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
        case "mixue": return "蜜雪冰城柠檬水"
        case "bilibili": return "哔哩哔哩大会员"
        case "bbq": return "烤肉自助"
        case "labubu": return "Labubu挂件"
        case "lefit": return "乐刻健身月卡"
        case "babymonster": return "BABYMONSTER专辑"
        case "uniqlo": return "优衣库摇粒绒外套"
        case "duolingo": return "多邻国Super"
        case "anker": return "安克充电宝"
        case "stanley": return "Stanley杯"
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
    id,name,price_cny,emoji,icon
    mixue,蜜雪冰城柠檬水,5.00,🍋,mixue
    bilibili,哔哩哔哩大会员,15.00,📺,bilibili
    bbq,烤肉自助,65.00,🥩,bbq
    labubu,Labubu / Crybaby Charm,123.27,🧸,labubu
    lefit,乐刻健身月卡,135.00,💪,lefit
    babymonster,BABYMONS7ER Mini Album,166.59,💿,babymonster
    uniqlo,优衣库摇粒绒外套,200.00,🧥,uniqlo
    duolingo,Duolingo Super,306.52,🦉,duolingo
    anker,Anker MagGo Power Bank,333.17,🔋,anker
    stanley,Stanley Quencher 40 oz,333.17,🥤,stanley
    weeknd,The Weeknd Concert Ticket,446.45,🎟️,weeknd
    gta6,GTA VI PS5 Disc,533.01,💿,gta6
    jacquemus,Jacquemus Cuerda Cardholder,846.25,👛,jacquemus
    miami,NYC–Miami Nonstop Round Trip,1509.26,✈️,miami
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
        guard let header = rows.first, [ ["id","name","price_usd","emoji","icon"], ["id","name","price_cny","emoji","icon"] ].contains(header.1) else { throw QuestError("Line 1: expected id,name,price_cny,emoji,icon.") }
        let legacyUSD = header.1[2] == "price_usd"
        var ids = Set<String>(); var products: [Product] = []
        for (n, r) in rows.dropFirst() {
            guard r.count == 5 else { throw QuestError("Line \(n): expected 5 columns.") }
            let id = r[0].trimmingCharacters(in: .whitespaces)
            let name = r[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, !name.isEmpty, name.count <= 80 else { throw QuestError("Line \(n): ID and name are required; name limit is 80 characters.") }
            guard r[2].range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
                  let decimal = Decimal(string: r[2], locale: Locale(identifier: "en_US_POSIX")) else { throw QuestError("Line \(n): price must be a positive amount with at most 2 decimals.") }
            let cents = NSDecimalNumber(decimal: decimal * 100).int64Value
            guard cents > 0, cents <= 100_000_000 else { throw QuestError("Line \(n): price is out of range.") }
            guard ids.insert(id).inserted else { throw QuestError("Line \(n): duplicate ID.") }
            products.append(.init(id: id, name: name, cents: legacyUSD ? MoneyRate.cnyCents(fromUsdCents: cents) : cents, emoji: r[3], icon: r[4]))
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

}
func money(_ cents: Int64, symbol: String = "¥") -> String {
    let sign = cents < 0 ? "-" : ""
    let value = abs(cents)
    return String(format: "%@%@%lld.%02lld", sign, symbol, value / 100, value % 100)
}
