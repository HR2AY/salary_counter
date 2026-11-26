import SwiftUI
import AppKit

@MainActor final class QuestModel: ObservableObject {
    @Published var schedule = WorkSchedule()
    @Published var products = (try? ProductCSV.parse(ProductCSV.example)) ?? []
    @Published var income: Int64 = 0
    @Published var status = "On the clock"
    @Published var eta = ""
    @Published var demo = false
    @Published var paused = false
    @Published var routeExpanded = UserDefaults.standard.bool(forKey:"routeExpanded")
    /// Stays up through the collapse so the route can be clipped away instead of reflowed.
    @Published var routeVisible = UserDefaults.standard.bool(forKey:"routeExpanded")
    @Published var expanded = UserDefaults.standard.object(forKey: "expanded") as? Bool ?? true
    @Published var perched = false
    @Published var english = CatAnchor.Language.isEnglish()
    @Published var celebration: Product?
    @Published var celebrationCount = 1
    @Published var error: String?
    @Published var appearance = UserDefaults.standard.string(forKey: "appearance") ?? "system"
    var onResize: (() -> Void)?
    var clock = DemoClock()
    var timer: Timer?
    private var lastDay: Date?
    private var lastTick: TimeInterval = 0
    private var celebrationTask: Task<Void, Never>?
    let directory: URL
    var productURL: URL { directory.appendingPathComponent("products.csv") }
    var usesCNY: Bool { !english }
    func displayCents(fromUsd cents: Int64) -> Int64 { usesCNY ? MoneyRate.cnyCents(fromUsdCents: cents) : cents }
    func storeCents(fromDisplay cents: Int64) -> Int64 { usesCNY ? MoneyRate.usdCents(fromCnyCents: cents) : cents }
    func text(_ displayCents: Int64) -> String { money(displayCents, symbol: usesCNY ? "¥" : "$") }
    var viewIncome: Int64 { displayCents(fromUsd: income) }
    /// Chinese milestones are priced in CNY. GTA6 光盘 is the last goal; the two pricier items are omitted.
    var viewProducts: [Product] {
        let source: [Product]
        if usesCNY, let cap = products.first(where: { $0.id == "gta6" })?.cents {
            source = products.filter { $0.cents <= cap }
        } else {
            source = products
        }
        return source.map { item in
            var copy = item
            copy.cents = displayCents(fromUsd: item.cents)
            if usesCNY, let name = item.chineseName { copy.name = name }
            return copy
        }
    }
    var achievements: AchievementSnapshot { AchievementEngine.snapshot(cents: viewIncome, products: viewProducts) }
    var colorScheme: ColorScheme? { appearance == "dark" ? .dark : appearance == "light" ? .light : nil }
    init() {
        directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("PaycheckQuest")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let configURL = directory.appendingPathComponent("schedule.json")
            if FileManager.default.fileExists(atPath: configURL.path) {
                let decoded = try JSONDecoder().decode(WorkSchedule.self, from: Data(contentsOf: configURL))
                try decoded.validate(); schedule = decoded
            } else {
                try JSONEncoder().encode(schedule).write(to: configURL, options: .atomic)
            }
        } catch { self.error = error.localizedDescription }
        do {
            if !FileManager.default.fileExists(atPath: productURL.path) { try ProductCSV.example.write(to: productURL, atomically: true, encoding: .utf8) }
            let text = try String(contentsOf: productURL, encoding: .utf8)
            products = try ProductCSV.parse(text)
            try text.write(to:directory.appendingPathComponent("products.last-good.csv"),atomically:true,encoding:.utf8)
        } catch {
            self.error = error.localizedDescription
            if let text = try? String(contentsOf:directory.appendingPathComponent("products.last-good.csv"),encoding:.utf8), let cached = try? ProductCSV.parse(text) { products = cached }
        }
        tick(celebrate: false)
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.tick(celebrate: false) }
        }
    }
    func tick(celebrate: Bool = true) {
        let now = Date(); let uptime = ProcessInfo.processInfo.systemUptime
        let snapshot = IncomeCalculator.calculate(at: now, schedule: schedule)
        let old = achievements.previous
        let contiguous = uptime - lastTick < 3 && lastDay == snapshot.day
        income = demo ? clock.cents(at: uptime) : snapshot.cents
        status = demo ? (paused ? "Demo paused" : "Making work feel rewarding") : snapshot.status
        if let next = achievements.next {
            if demo {
                let seconds = max(1, Int(ceil(Double(next.cents - income) / 200)))
                eta = paused ? t("演示已暂停", "Demo paused") : t("约 \(seconds) 秒后解锁", "~\(seconds)s to unlock")
            }
            else if let target = IncomeCalculator.eta(targetCents: products.first(where: { $0.id == next.id })?.cents ?? next.cents, snapshot: snapshot, schedule: schedule) {
                let f = DateFormatter()
                f.locale = Locale(identifier: english ? "en_US" : "zh_CN")
                f.timeZone = TimeZone(identifier: schedule.timeZone)
                f.dateFormat = english ? "h:mm a" : "ah:mm"
                let clock = f.string(from: target)
                eta = t("\(clock) 解锁", "Unlocks at \(clock)")
            } else { eta = t("超出今日班次", "Beyond today’s shift") }
        } else { eta = t("今日目标都达成了", "Every goal, earned.") }
        if celebrate && contiguous, let newest = achievements.previous, newest.id != old?.id, newest.cents > (old?.cents ?? 0) {
            celebrationTask?.cancel(); celebrationCount = achievements.previousGroup.count; celebration = newest
            celebrationTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(1.2))
                guard !Task.isCancelled else { return }; self?.celebration = nil
            }
        }
        lastDay = snapshot.day; lastTick = uptime
    }
    func save(_ new: WorkSchedule) throws {
        try new.validate()
        try JSONEncoder().encode(new).write(to: directory.appendingPathComponent("schedule.json"), options: .atomic)
        schedule = new; celebration = nil; tick(celebrate: false)
    }
    func reload() {
        do {
            let text = try String(contentsOf: productURL, encoding: .utf8)
            let new = try ProductCSV.parse(text)
            try text.write(to:directory.appendingPathComponent("products.last-good.csv"),atomically:true,encoding:.utf8)
            products = new; self.error = nil; celebration = nil; tick(celebrate: false)
        }
        catch { self.error = error.localizedDescription }
    }
    func startDemo() {
        demo = true; paused = false; clock.startingCents = max(0, (products.first?.cents ?? 500)-100); clock.restart(at: ProcessInfo.processInfo.systemUptime)
        celebration = nil; tick(celebrate: false)
        if !expanded { toggleExpanded() }
    }
    func pauseDemo() { clock.toggle(at: ProcessInfo.processInfo.systemUptime); paused.toggle(); tick(celebrate: false) }
    func stopDemo() { demo = false; paused = false; celebration = nil; tick(celebrate: false) }
    func toggleRoute() {
        routeExpanded.toggle()
        if routeExpanded { routeVisible = true }
        UserDefaults.standard.set(routeExpanded, forKey:"routeExpanded")
        onResize?()
    }
    func toggleExpanded() { expanded.toggle(); UserDefaults.standard.set(expanded, forKey: "expanded"); onResize?() }
    func setAppearance(_ value: String) { appearance = value; UserDefaults.standard.set(value, forKey: "appearance") }
    func t(_ zh: String, _ en: String) -> String { english ? en : zh }
    var rateText: String {
        let amount = text(displayCents(fromUsd: schedule.rateCents))
        switch schedule.rateUnit {
        case "second": return t("每秒 \(amount)", "\(amount)/sec")
        case "minute": return t("每分钟 \(amount)", "\(amount)/min")
        case "day": return t("每天 \(amount)", "\(amount)/day")
        case "month": return t("每月 \(amount)", "\(amount)/mo")
        default: return t("每小时 \(amount)", "\(amount)/hr")
        }
    }
    var statusText: String {
        if demo { return paused ? t("演示已暂停", "Demo paused") : t("演示中", "Demo running") }
        switch status {
        case "On the clock": return t("工作中", "On the clock")
        case "On a break": return t("休息中", "On a break")
        case "Shift starts soon": return t("即将上班", "Shift starts soon")
        case "Shift complete": return t("班次结束", "Shift complete")
        case "Day off": return t("休息日", "Day off")
        case "Making work feel rewarding": return t("演示中", "Demo running")
        default: return status
        }
    }
    func syncLanguage() {
        let next = CatAnchor.Language.isEnglish()
        guard next != english else { return }
        english = next
        tick(celebrate: false)
    }
}
