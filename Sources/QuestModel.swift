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
    @Published var expanded = UserDefaults.standard.object(forKey: "expanded") as? Bool ?? true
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
    var achievements: AchievementSnapshot { AchievementEngine.snapshot(cents: income, products: products) }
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
            if demo { eta = paused ? "Demo paused" : "~\(max(1,Int(ceil(Double(next.cents-income)/200))))s to unlock" }
            else if let target = IncomeCalculator.eta(targetCents: next.cents, snapshot: snapshot, schedule: schedule) {
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.timeZone = TimeZone(identifier: schedule.timeZone); f.dateFormat = "h:mm a"
                eta = "Unlocks at \(f.string(from: target))"
            } else { eta = "Beyond today’s shift" }
        } else { eta = "Every goal, earned." }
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
    func toggleRoute() { routeExpanded.toggle(); UserDefaults.standard.set(routeExpanded, forKey:"routeExpanded"); onResize?() }
    func toggleExpanded() { expanded.toggle(); UserDefaults.standard.set(expanded, forKey: "expanded"); onResize?() }
    func setAppearance(_ value: String) { appearance = value; UserDefaults.standard.set(value, forKey: "appearance") }
}
