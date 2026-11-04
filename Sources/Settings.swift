import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var model: QuestModel
    @State var draft: WorkSchedule
    @State var rate: String
    @State var notice: String = ""
    init(model: QuestModel) {
        self.model = model; _draft = State(initialValue:model.schedule)
        _rate = State(initialValue:String(format:"%.2f",Double(model.schedule.hourlyCents)/100))
    }
    var body: some View {
        Form {
            Section("Take-home pay") {
                HStack { Text("Hourly rate (USD)"); Spacer(); TextField("25.00",text:$rate).labelsHidden().frame(width:100).multilineTextAlignment(.trailing) }
                Text("Your rate is already after tax. Changes recalculate all of today.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Your workweek") {
                HStack {
                    ForEach(Array(zip(1...7,["Sun","Mon","Tue","Wed","Thu","Fri","Sat"])),id:\.0) { day,label in
                        Toggle(label,isOn:Binding(get:{draft.weekdays.contains(day)},set:{ if $0 { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) } })).toggleStyle(.button)
                    }
                }
                timePicker("Start",minutes:$draft.start)
                timePicker("End",minutes:$draft.end)
                LabeledContent("Time zone",value:draft.timeZone).font(.caption)
            }
            Section("Unpaid breaks") {
                ForEach($draft.breaks) { $b in
                    HStack {
                        timePicker("From",minutes:$b.start)
                        timePicker("To",minutes:$b.end)
                        Button { draft.breaks.removeAll { $0.id == b.id } } label: { Image(systemName:"minus.circle") }.buttonStyle(.borderless).help("Remove break")
                    }
                }
                Button("Add break") { draft.breaks.append(.init(start:draft.start,end:min(draft.start+15,draft.end))) }
            }
            Section("Appearance & goals") {
                Picker("Theme",selection:Binding(get:{model.appearance},set:{model.setAppearance($0)})) {
                    Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
                }
                Button("Reveal products.csv in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.productURL]) }
                Text("Edit the CSV with an AI or text editor, then choose Reload Products in the menu bar.").font(.caption).foregroundStyle(.secondary)
            }
            Section {
                HStack {
                    Text(notice).font(.caption).foregroundStyle(notice == "Saved." ? Color.green : .secondary)
                    Spacer()
                    Button("Save schedule") {
                        do {
                            guard rate.range(of:#"^\d+(\.\d{1,2})?$"#,options:.regularExpression) != nil,
                                  let amount = Decimal(string:rate,locale:Locale(identifier:"en_US_POSIX")) else { throw QuestError("Enter a USD amount with up to 2 decimal places.") }
                            draft.hourlyCents = NSDecimalNumber(decimal:amount * 100).int64Value
                            try model.save(draft); notice = "Saved."
                        } catch { notice = error.localizedDescription }
                    }.buttonStyle(.borderedProminent).tint(Color(red:0.15,green:0.48,blue:0.35))
                }
            }
        }.formStyle(.grouped).scrollContentBackground(.hidden)
            .environment(\.locale,Locale(identifier:"en_US"))
            .frame(minWidth:540,minHeight:610)
            .preferredColorScheme(model.colorScheme)
    }
    func timePicker(_ title: String, minutes: Binding<Int>) -> some View {
        DatePicker(title,selection:Binding(get:{
            Calendar.current.startOfDay(for:Date()).addingTimeInterval(Double(minutes.wrappedValue)*60)
        },set:{ value in let c = Calendar.current.dateComponents([.hour,.minute],from:value); minutes.wrappedValue = (c.hour ?? 0)*60 + (c.minute ?? 0) }),displayedComponents:.hourAndMinute)
    }
}
@MainActor final class SettingsController: NSWindowController, NSWindowDelegate {
    init(model: QuestModel) {
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:560,height:650),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "Paycheck Quest Settings"; window.toolbar = NSToolbar(identifier:"SettingsToolbar")
        window.titlebarAppearsTransparent = true; window.minSize = NSSize(width:540,height:610)
        window.contentView = NSHostingView(rootView:SettingsView(model:model)); window.center()
        super.init(window:window); window.delegate = self
    }
    required init?(coder:NSCoder) { fatalError() }
    func present() { NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps:true); showWindow(nil); window?.makeKeyAndOrderFront(nil) }
    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}
