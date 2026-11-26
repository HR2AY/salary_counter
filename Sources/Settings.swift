import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var model: QuestModel
    @State var draft: WorkSchedule
    @State var rate: String
    @State var notice: String = ""
    init(model: QuestModel) {
        self.model = model; _draft = State(initialValue:model.schedule)
        _rate = State(initialValue:String(format:"%.2f",Double(model.displayCents(fromUsd:model.schedule.hourlyCents))/100))
    }
    var body: some View {
        let days = model.english ? ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"] : ["日","一","二","三","四","五","六"]
        Form {
            Section { 
                HStack { Text(model.t("时薪（人民币）", "Hourly rate (USD)")); Spacer(); TextField("25.00",text:$rate).labelsHidden().frame(width:100).multilineTextAlignment(.trailing) }
                Text(model.t("时薪已是税后金额。保存后会重算今天。", "Your rate is already after tax. Changes recalculate all of today.")).font(.caption).foregroundStyle(.secondary)
            } header: { Text(model.t("税后时薪", "Take-home pay")) }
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
                    Text(model.t("跟随系统", "System")).tag("system"); Text(model.t("浅色", "Light")).tag("light"); Text(model.t("深色", "Dark")).tag("dark")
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
                            let entered = NSDecimalNumber(decimal:amount * 100).int64Value
                            draft.hourlyCents = model.storeCents(fromDisplay: entered)
                            draft.rateCents = draft.hourlyCents
                            draft.rateUnit = "hour"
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
    @State var amount: String
    @State var unit: String
    @State var notice = ""
    init(model: QuestModel) {
        self.model = model
        _amount = State(initialValue: String(format: "%.2f", Double(model.displayCents(fromUsd: model.schedule.rateCents)) / 100))
        let known = ["second", "minute", "hour", "day", "month"]
        _unit = State(initialValue: known.contains(model.schedule.rateUnit) ? model.schedule.rateUnit : "hour")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(model.t("设定工资", "Set pay")).font(.system(size: 20, weight: .semibold))
            LabeledContent(model.t("工资金额（人民币）", "Amount (USD)")) {
                TextField("25.00", text: $amount)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 140)
            }
            Picker(model.t("计数单位", "Count by"), selection: $unit) {
                Text(model.t("每秒", "Per second")).tag("second")
                Text(model.t("每分钟", "Per minute")).tag("minute")
                Text(model.t("每小时", "Per hour")).tag("hour")
                Text(model.t("每天", "Per day")).tag("day")
                Text(model.t("每月", "Per month")).tag("month")
            }
            .pickerStyle(.radioGroup)
            Text(preview).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(notice).font(.caption).foregroundStyle(notice == model.t("已保存。", "Saved.") ? Color.green : .secondary)
                Spacer()
                Button(model.t("保存", "Save"), action: save).buttonStyle(.borderedProminent).tint(Color(red: 0.15, green: 0.48, blue: 0.35))
            }
        }
        .padding(24)
        .frame(width: 380)
        .environment(\.locale, Locale(identifier: model.english ? "en_US" : "zh_CN"))
    }
    var preview: String {
        guard let cents = parsedCents else { return model.t("输入金额后，会按当前班次换算成实时收入。汇率 1 USD = 6.6634 CNY。", "Enter an amount. Today’s counter uses your shift.") }
        var draft = model.schedule
        draft.rateCents = model.storeCents(fromDisplay: cents)
        draft.rateUnit = unit
        draft.syncHourlyRate()
        let hourly = model.text(model.displayCents(fromUsd: draft.hourlyCents))
        return model.t("按当前班次，约合每小时 \(hourly)。汇率 1 USD = 6.6634 CNY。", "On this shift, about \(hourly) per hour.")
    }
    var parsedCents: Int64? {
        guard amount.range(of: #"^\d+(\.\d{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: amount, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        let cents = NSDecimalNumber(decimal: value * 100).int64Value
        return cents > 0 ? cents : nil
    }
    func save() {
        guard let cents = parsedCents else {
            notice = model.t("请输入最多两位小数的金额。", "Enter an amount with up to 2 decimal places.")
            return
        }
        var draft = model.schedule
        draft.rateCents = model.storeCents(fromDisplay: cents)
        draft.rateUnit = unit
        draft.syncHourlyRate()
        do {
            try model.save(draft)
            notice = model.t("已保存。", "Saved.")
        } catch {
            notice = error.localizedDescription
        }
    }
}
enum SettingsMode { case schedule, pay }
@MainActor final class SettingsController: NSWindowController, NSWindowDelegate {
    init(model: QuestModel, mode: SettingsMode = .schedule) {
        let pay = mode == .pay
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width: pay ? 400 : 560,height: pay ? 420 : 650),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = pay ? (model.english ? "Set Pay" : "设定工资") : (model.english ? "Paycheck Quest Settings" : "工资计数器设置")
        window.toolbar = NSToolbar(identifier:"SettingsToolbar")
        window.titlebarAppearsTransparent = true
        window.minSize = pay ? NSSize(width: 380, height: 400) : NSSize(width:540,height:610)
        window.contentView = NSHostingView(rootView: pay ? AnyView(PaySettingsView(model:model)) : AnyView(SettingsView(model:model)))
        window.center()
        super.init(window:window); window.delegate = self
    }
    required init?(coder:NSCoder) { fatalError() }
    func present() { NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps:true); showWindow(nil); window?.makeKeyAndOrderFront(nil) }
    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}
