import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var model: QuestModel
    @State var draft: WorkSchedule
    @State var rate: String
    @State var notice: String = ""
    init(model: QuestModel) {
        self.model = model; _draft = State(initialValue:model.schedule)
        _rate = State(initialValue:String(format:"%.2f",Double(model.schedule.rateCents)/100))
    }
    var body: some View {
        let days = model.english ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"] : ["日","一","二","三","四","五","六"]
        Form {
            Section { 
                HStack { Text(model.t("每日工资（人民币）", "Daily pay (CNY)")); Spacer(); TextField("25.00",text:$rate).labelsHidden().frame(width:100).multilineTextAlignment(.trailing) }
                Text(model.t("按设定的上下班时间累计日薪，保存后重算今天。", "Your daily take-home pay accrues during your shift. Saving recalculates today.")).font(.caption).foregroundStyle(.secondary)
            } header: { Text(model.t("每日税后工资", "Daily take-home pay")) }
            Section {
                HStack {
                    ForEach(Array(zip(1...7,days)),id:\.0) { day,label in
                        Toggle(label,isOn:Binding(get:{draft.weekdays.contains(day)},set:{ if $0 { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) } })).toggleStyle(.button)
                    }
                }
                timePicker(model.t("开始", "Start"),minutes:$draft.start)
                timePicker(model.t("结束", "End"),minutes:$draft.end)
                LabeledContent(model.t("时区", "Time zone"),value:draft.timeZone).font(.caption)
            } header: { Text(model.t("工作日", "Your workweek")) }
            Section {
                ForEach($draft.breaks) { $b in
                    HStack {
                        timePicker(model.t("从", "From"),minutes:$b.start)
                        timePicker(model.t("到", "To"),minutes:$b.end)
                        Button { draft.breaks.removeAll { $0.id == b.id } } label: { Image(systemName:"minus.circle") }.buttonStyle(.borderless).help(model.t("删除休息", "Remove break"))
                    }
                }
                Button(model.t("添加休息", "Add break")) { draft.breaks.append(.init(start:draft.start,end:min(draft.start+15,draft.end))) }
            } header: { Text(model.t("无薪休息", "Unpaid breaks")) }
            Section {
                Picker(model.t("主题", "Theme"),selection:Binding(get:{model.appearance},set:{model.setAppearance($0)})) {
                    Text(model.t("浅色", "Light")).tag("light"); Text(model.t("深色", "Dark")).tag("dark")
                }
                Button(model.t("在访达中显示商品表", "Reveal products.csv in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([model.productURL]) }
                Text(model.t("用文本编辑器改 CSV，然后在菜单栏选择「重新加载商品」。", "Edit the CSV with an AI or text editor, then choose Reload Products in the menu bar.")).font(.caption).foregroundStyle(.secondary)
            } header: { Text(model.t("外观与目标", "Appearance & goals")) }
            Section {
                HStack {
                    Text(notice).font(.caption).foregroundStyle(notice == "Saved." || notice == "已保存。" ? Color.green : .secondary)
                    Spacer()
                    Button(model.t("保存排班", "Save schedule")) {
                        do {
                            guard rate.range(of:#"^\d+(\.\d{1,2})?$"#,options:.regularExpression) != nil,
                                  let amount = Decimal(string:rate,locale:Locale(identifier:"en_US_POSIX")) else { throw QuestError(model.t("请输入最多两位小数的金额。", "Enter an amount with up to 2 decimal places.")) }
                            guard amount > 0, amount <= 1_000_000 else { throw QuestError(model.t("日薪须在 ¥0.01 至 ¥1,000,000 之间。", "Daily pay must be between ¥0.01 and ¥1,000,000.")) }
                            let entered = NSDecimalNumber(decimal:amount * 100).int64Value
                            draft.rateCents = entered
                            try model.save(draft); notice = model.t("已保存。", "Saved.")
                        } catch { notice = error.localizedDescription }
                    }.buttonStyle(.borderedProminent).tint(Color(red:0.15,green:0.48,blue:0.35))
                }
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden)
            .environment(\.locale,Locale(identifier: model.english ? "en_US" : "zh_CN"))
            .frame(minWidth:540,minHeight:610)
            .preferredColorScheme(model.colorScheme)
    }
    func timePicker(_ title: String, minutes: Binding<Int>) -> some View {
        DatePicker(title,selection:Binding(get:{
            Calendar.current.startOfDay(for:Date()).addingTimeInterval(Double(minutes.wrappedValue)*60)
        },set:{ value in let c = Calendar.current.dateComponents([.hour,.minute],from:value); minutes.wrappedValue = (c.hour ?? 0)*60 + (c.minute ?? 0) }),displayedComponents:.hourAndMinute)
    }
}
struct PaySettingsView: View {
    @ObservedObject var model: QuestModel
    @State private var draft: WorkSchedule
    @State private var amount: String
    @State private var notice = ""
    @State private var saved = false

    init(model: QuestModel) {
        self.model = model
        _draft = State(initialValue: model.schedule)
        _amount = State(initialValue: String(format: "%.2f", Double(model.schedule.rateCents) / 100))
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    LabeledContent(model.t("每日税后工资", "Daily take-home pay")) {
                        HStack(spacing: 8) {
                            Text("¥").foregroundStyle(.secondary)
                            TextField("350.00", text: $amount)
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 120)
                                .accessibilityLabel(model.t("每日工资（人民币）", "Daily pay (CNY)"))
                            Text(model.t("元 / 天", "CNY / day")).foregroundStyle(.secondary)
                        }
                    }
                    LabeledContent(model.t("计数单位", "Count by"), value: model.t("按天", "Per day"))
                } header: { Text(model.t("工资", "Pay")) }

                Section {
                    timePicker(model.t("上班时间", "Start work"), minutes: $draft.start)
                    timePicker(model.t("下班时间", "Finish work"), minutes: $draft.end)
                    LabeledContent(model.t("每日计薪时长", "Paid time each day"), value: paidTime)
                    Text(model.t("按工作时段进度累计收入，下班时达到完整日薪。", "Earnings accrue through your shift and reach your full daily pay at the end."))
                        .font(.caption).foregroundStyle(.secondary)
                } header: { Text(model.t("上下班时间", "Working hours")) }

                Section {
                    HStack(spacing: 8) {
                        ForEach(Array(zip(1...7, model.english ? ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"] : ["日", "一", "二", "三", "四", "五", "六"])), id: \.0) { day, label in
                            Toggle(label, isOn: Binding(get: { draft.weekdays.contains(day) }, set: {
                                if $0 { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) }
                            })).toggleStyle(.button)
                                .frame(maxWidth: .infinity)
                        }
                    }
                } header: { Text(model.t("工作日", "Workdays")) }

                Section {
                    ForEach($draft.breaks) { $rest in
                        HStack {
                            timePicker(model.t("开始", "From"), minutes: $rest.start)
                            timePicker(model.t("结束", "To"), minutes: $rest.end)
                            Button {
                                draft.breaks.removeAll { $0.id == rest.id }
                            } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                                .help(model.t("删除休息", "Remove break"))
                        }
                    }
                    Button(model.t("添加休息时段", "Add break")) {
                        let start = draft.breaks.map(\.end).max() ?? draft.start
                        draft.breaks.append(.init(start: start, end: min(start + 15, draft.end)))
                    }.disabled((draft.breaks.map(\.end).max() ?? draft.start) >= draft.end)
                    Text(model.t("休息期间暂停累计收入。", "Earnings pause during unpaid breaks."))
                        .font(.caption).foregroundStyle(.secondary)
                } header: { Text(model.t("无薪休息", "Unpaid breaks")) }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 8, for: .scrollContent)

            Divider()
            HStack {
                Text(notice).font(.caption).foregroundStyle(saved ? Color.green : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Button(model.t("保存设置", "Save settings"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.15, green: 0.48, blue: 0.35))
            }.padding(20)
        }
        .frame(minWidth: 500, minHeight: 620)
        .environment(\.locale, Locale(identifier: model.english ? "en_GB" : "zh_CN"))
        .preferredColorScheme(model.colorScheme)
    }

    private var paidTime: String {
        model.t("\(draft.paidMinutes / 60) 小时 \(draft.paidMinutes % 60) 分钟", "\(draft.paidMinutes / 60) hr \(draft.paidMinutes % 60) min")
    }

    private func timePicker(_ title: String, minutes: Binding<Int>) -> some View {
        DatePicker(title, selection: Binding(get: {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: draft.timeZone) ?? .current
            return calendar.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: Date())!
        }, set: { date in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: draft.timeZone) ?? .current
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }), displayedComponents: .hourAndMinute)
        .datePickerStyle(.field)
        .environment(\.timeZone, TimeZone(identifier: draft.timeZone) ?? .current)
    }

    private func save() {
        saved = false
        let input = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        guard input.range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: input, locale: Locale(identifier: "en_US_POSIX")),
              value > 0, value <= 1_000_000 else {
            notice = model.t("请输入 ¥0.01 至 ¥1,000,000 的日薪，最多两位小数。", "Enter daily pay from ¥0.01 to ¥1,000,000, with up to two decimals.")
            return
        }
        draft.rateCents = NSDecimalNumber(decimal: value * 100).int64Value
        do {
            try model.save(draft)
            notice = model.t("已保存，今日收入已重算。", "Saved. Today’s earnings have been recalculated.")
            saved = true
        } catch {
            notice = error.localizedDescription
        }
    }
}

struct GeneralSettingsView: View {
    @ObservedObject var model: QuestModel
    @StateObject private var updater = UpdateChecker()

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    skin("light", title: model.t("亮色", "Light"), background: QuestPalette.cream, foreground: QuestPalette.brown)
                    skin("dark", title: model.t("暗色", "Dark"), background: QuestPalette.dark, foreground: QuestPalette.green)
                }
                Text(model.t("选择后立即生效，并自动保存。", "Changes apply immediately and are saved automatically."))
                    .font(.caption).foregroundStyle(.secondary)
            } header: { Text(model.t("皮肤", "Appearance")) }
            Section {
                LabeledContent(model.t("当前版本", "Current version"), value: updater.currentVersion)
                switch updater.state {
                case .idle:
                    Text(model.t("从 GitHub 检查最新 macOS 版本。", "Check GitHub for the latest macOS release."))
                        .font(.caption).foregroundStyle(.secondary)
                case .checking:
                    HStack { ProgressView().controlSize(.small); Text(model.t("正在检查更新…", "Checking for updates…")) }
                case .current:
                    Label(model.t("当前已是最新版", "You’re up to date"), systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                case .available(let release):
                    Label(model.t("发现新版本 \(release.tagName)", "Update available \(release.tagName)"), systemImage: "arrow.down.circle")
                    Button(model.t("下载更新", "Download update")) { updater.download(release) }
                        .buttonStyle(.borderedProminent)
                case .failed(let message):
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                Button(model.t("检查更新", "Check for updates")) { Task { await updater.check() } }
                    .disabled(updater.checking)
            } header: { Text(model.t("软件更新", "Software updates")) }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 8, for: .scrollContent)
        .frame(minWidth: 440, minHeight: 290)
        .preferredColorScheme(model.colorScheme)
    }

    private func skin(_ value: String, title: String, background: Color, foreground: Color) -> some View {
        Button { model.setAppearance(value) } label: {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("¥350.03").font(.system(size: 24, weight: .semibold, design: .rounded))
                    Capsule().fill(foreground.opacity(0.15)).frame(height: 5)
                        .overlay(alignment: .leading) { Capsule().fill(foreground).frame(width: 76, height: 5) }
                    Text(model.t("今日收入", "Earned today")).font(.caption)
                }
                .foregroundStyle(foreground)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(background, in: RoundedRectangle(cornerRadius: 14))
                HStack {
                    Text(title)
                    Spacer()
                    Image(systemName: model.appearance == value ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(model.appearance == value ? foreground : Color.secondary)
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 18).stroke(model.appearance == value ? foreground.opacity(0.65) : Color.secondary.opacity(0.2), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(model.appearance == value ? model.t("已选择", "Selected") : "")
    }
}

enum SettingsMode { case schedule, pay, general }
@MainActor final class SettingsController: NSWindowController, NSWindowDelegate {
    init(model: QuestModel, mode: SettingsMode = .schedule) {
        let size: NSSize
        let title: String
        let content: AnyView
        switch mode {
        case .pay:
            size = NSSize(width: 540, height: 680)
            title = model.t("设定工资", "Set Pay")
            content = AnyView(PaySettingsView(model: model))
        case .general:
            size = NSSize(width: 480, height: 510)
            title = model.t("通用设置", "General Settings")
            content = AnyView(GeneralSettingsView(model: model))
        case .schedule:
            size = NSSize(width: 560, height: 650)
            title = model.t("工资计数器设置", "Paycheck Quest Settings")
            content = AnyView(SettingsView(model: model))
        }
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = title
        window.toolbar = NSToolbar(identifier: "SettingsToolbar")
        window.titlebarAppearsTransparent = true
        window.minSize = size
        window.contentView = NSHostingView(rootView: content)
        window.center()
        super.init(window:window); window.delegate = self
    }
    required init?(coder:NSCoder) { fatalError() }
    func present() { NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps:true); showWindow(nil); window?.makeKeyAndOrderFront(nil) }
    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}
