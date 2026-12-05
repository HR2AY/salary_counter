import SwiftUI

enum QuestPalette {
    static let cream = Color(red: 0.97, green: 0.94, blue: 0.88)
    static let brown = Color(red: 0.28, green: 0.18, blue: 0.12)
    static let dark = Color(red: 0.10, green: 0.13, blue: 0.12)
    static let green = Color(red: 0.52, green: 0.91, blue: 0.73)
}

struct QuestView: View {
    @ObservedObject var model: QuestModel
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    var onControlRects: (([CGRect]) -> Void)? = nil
    @State var hover = false
    var mint: Color { scheme == .dark ? QuestPalette.green : QuestPalette.brown }
    var corner: CGFloat { model.perched ? 22 : (model.expanded ? 26 : 32) }
    var body: some View {
        let a = model.achievements
        ZStack {
            RoundedRectangle(cornerRadius:corner,style:.continuous)
                .fill(scheme == .dark ? QuestPalette.dark : QuestPalette.cream)
            if !reduceTransparency && scheme == .dark {
                RoundedRectangle(cornerRadius:corner).fill(.ultraThinMaterial).opacity(0.28)
            }
            if model.perched {
                perchedCard(a)
            } else if model.expanded {
                VStack(alignment:.leading,spacing:14) {
                    HStack(alignment:.firstTextBaseline,spacing:9) {
                        Text(model.text(model.viewIncome)).font(.system(size:38,weight:.semibold,design:.rounded)).monospacedDigit().tracking(-1.7)
                            .contentTransition(.numericText())
                        Text(model.t("今日收入", "earned today")).font(.system(size:12)).foregroundStyle(.secondary)
                        Spacer(minLength:0)
                        if model.demo { Text("DEMO").font(.system(size:9,weight:.bold)).tracking(1).padding(.horizontal,7).padding(.vertical,3).background(mint.opacity(0.13),in:Capsule()).foregroundStyle(mint) }
                        control
                    }.accessibilityElement(children:.contain)
                    HStack(spacing:12) {
                        product(a.previous, start:true, group:a.previousGroup)
                        VStack(spacing:8) {
                            HStack {
                                Text(a.next.map { model.t("还差 \(model.text($0.cents-model.viewIncome))", "\(model.text($0.cents-model.viewIncome)) to go") } ?? model.t("都赚到了", "You did that."))
                                    .font(.system(size:11,weight:.semibold)).foregroundStyle(mint)
                                Spacer(minLength:0)
                                Image(systemName:a.next == nil ? "checkmark" : "arrow.right").font(.system(size:10,weight:.semibold)).foregroundStyle(mint)
                            }
                            progress(a.progress)
                            Text(model.eta).font(.system(size:10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth:.infinity,alignment:.leading)
                        }
                        product(a.next, start:false, group:a.nextGroup)
                    }
                    HStack(spacing:5) {
                        Circle().fill(model.status == "On the clock" || model.demo && !model.paused ? mint : Color.secondary).frame(width:5,height:5)
                        Text(model.statusText).font(.system(size:10))
                        Spacer()
                        if model.demo {
                            Button(action:model.pauseDemo) { Image(systemName:model.paused ? "play.fill" : "pause.fill") }.help(model.paused ? "Resume demo" : "Pause demo").captureControlBounds()
                            Button(action:model.startDemo) { Image(systemName:"arrow.counterclockwise") }.help("Replay demo").captureControlBounds()
                            Button(action:model.stopDemo) { Image(systemName:"xmark") }.help("Exit demo").captureControlBounds()
                        } else { Text(model.rateText).font(.system(size:10)) }
                    }.foregroundStyle(.secondary).buttonStyle(.plain).font(.system(size:10))
                        .frame(height:22).overlay { routeDisclosure }
                    if model.routeVisible {
                        VStack(spacing:10) {
                            Rectangle().fill(.primary.opacity(0.08)).frame(height:1)
                            HStack {
                                Text(model.t("今日路线", "YOUR ROUTE")).font(.system(size:9,weight:.semibold)).tracking(1.6)
                                Spacer()
                                Text(model.t("已达成 \(model.viewProducts.filter { $0.cents <= model.viewIncome }.count) / \(model.viewProducts.count)", "\(model.viewProducts.filter { $0.cents <= model.viewIncome }.count) / \(model.viewProducts.count) earned"))
                                    .font(.system(size:10)).monospacedDigit()
                            }.foregroundStyle(.secondary).frame(height:16)
                            MetroRouteView(products:model.viewProducts,income:model.viewIncome,mint:mint,format:model.text)
                        }.padding(.top,8)
                            .transition(.opacity)
                    }
                }.padding(.horizontal,22).padding(.vertical,18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                HStack(spacing:12) {
                    Doodle(icon:a.previous?.icon ?? "start",emoji:a.previous?.emoji ?? "",size:38)
                    VStack(alignment:.leading,spacing:5) {
                        HStack(alignment:.firstTextBaseline) {
                            Text(model.text(model.viewIncome)).font(.system(size:19,weight:.semibold,design:.rounded)).monospacedDigit()
                            Spacer(minLength:1)
                            Text(model.demo ? model.t("演示", "DEMO") : model.t("今天", "TODAY")).font(.system(size:8,weight:.semibold)).tracking(1).foregroundStyle(.secondary)
                        }
                        progress(a.progress)
                    }
                    Doodle(icon:a.next?.icon ?? "trophy",emoji:a.next?.emoji ?? "",size:36)
                    control
                }.padding(.horizontal,17)
            }
            if let product = model.celebration {
                HStack(spacing:9) {
                    Image(systemName:"checkmark.seal.fill").foregroundStyle(mint)
                        .symbolEffect(.bounce, value: reduceMotion ? nil : model.celebration?.id)
                    Text(model.celebrationCount > 1 ? model.t("解锁了 \(model.celebrationCount) 个目标！", "\(model.celebrationCount) goals unlocked!") : model.t("\(product.name) 已解锁！", "\(product.name) unlocked!")).font(.system(size:12,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName:"sparkles").foregroundStyle(mint)
                }.padding(.horizontal,16).padding(.vertical,11)
                    .background(scheme == .dark ? Color(red:0.16,green:0.22,blue:0.18) : QuestPalette.cream,in:Capsule())
                    .overlay(Capsule().stroke(mint.opacity(0.3),lineWidth:1))
                    .shadow(color:.black.opacity(0.12),radius:12,y:4)
                    .transition(reduceMotion ? .opacity : .scale(scale:0.85).combined(with:.opacity))
                    .offset(y:model.expanded ? 4 : 0)
                    .allowsHitTesting(false)
            }
        }
        .overlay(RoundedRectangle(cornerRadius:corner).stroke(scheme == .dark ? .white.opacity(0.12) : .black.opacity(0.07),lineWidth:1))
        .shadow(color:.black.opacity(scheme == .dark ? 0.28 : 0.14),radius:13,y:6)
        .padding(model.perched ? CatAnchor.shadowPad : 18)
        .onHover { hover = $0 }
        .animation(reduceMotion ? nil : .spring(response:0.28,dampingFraction:0.8),value:model.celebration?.id)
        .coordinateSpace(name:"widget")
        .onPreferenceChange(ControlRectsKey.self) { onControlRects?($0) }
        .foregroundStyle(scheme == .dark ? Color.primary : QuestPalette.brown)
        .preferredColorScheme(model.colorScheme)
    }
    func perchedCard(_ a: AchievementSnapshot) -> some View {
        VStack(alignment:.leading, spacing:10) {
            HStack(alignment:.firstTextBaseline, spacing:8) {
                Text(model.text(model.viewIncome)).font(.system(size:32, weight:.semibold, design:.rounded)).monospacedDigit().tracking(-1.2)
                    .contentTransition(.numericText()).minimumScaleFactor(0.6).lineLimit(1)
                Spacer(minLength:4)
                Text(model.demo ? model.t("演示", "DEMO") : model.t("今天", "TODAY")).font(.system(size:9, weight:.semibold)).tracking(1).foregroundStyle(.secondary)
            }
            HStack(spacing:8) {
                Doodle(icon:a.previous?.icon ?? "start", emoji:a.previous?.emoji ?? "", size:44)
                VStack(alignment:.leading, spacing:6) {
                    Text(a.next.map { model.t("还差 \(model.text($0.cents - model.viewIncome))", "\(model.text($0.cents - model.viewIncome)) to go") } ?? model.t("都赚到了", "You did that."))
                        .font(.system(size:12, weight:.semibold)).foregroundStyle(mint).lineLimit(1).minimumScaleFactor(0.7)
                    progress(a.progress)
                    Text(model.eta).font(.system(size:10)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                Doodle(icon:a.next?.icon ?? "trophy", emoji:a.next?.emoji ?? "", size:44)
            }
            HStack(spacing:5) {
                Circle().fill(model.status == "On the clock" || model.demo && !model.paused ? mint : Color.secondary).frame(width:5, height:5)
                Text(model.statusText).font(.system(size:10)).lineLimit(1)
                Spacer(minLength:4)
                if model.demo {
                    Button(action:model.pauseDemo) { Image(systemName:model.paused ? "play.fill" : "pause.fill") }.captureControlBounds()
                    Button(action:model.stopDemo) { Image(systemName:"xmark") }.captureControlBounds()
                } else {
                    Text(model.rateText).font(.system(size:10)).lineLimit(1)
                }
                routeDisclosure
            }.foregroundStyle(.secondary).buttonStyle(.plain)
            if model.routeVisible {
                Rectangle().fill(.primary.opacity(0.08)).frame(height:1)
                MetroRouteView(products:model.viewProducts, income:model.viewIncome, mint:mint, format:model.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth:.infinity, maxHeight: .infinity, alignment:.top)
    }
    var control: some View {
        Button(action:model.toggleExpanded) {
            Image(systemName:model.expanded ? "chevron.up" : "chevron.down")
                .font(.system(size:10,weight:.bold)).foregroundStyle(.secondary)
                .frame(width:22,height:22).background(.primary.opacity(hover ? 0.07 : 0.025),in:Circle())
        }.buttonStyle(.plain).captureControlBounds().help(model.expanded ? "Collapse widget" : "Expand widget")
            .accessibilityLabel(model.expanded ? "Collapse widget" : "Expand widget")
    }
    var routeDisclosure: some View {
        Button(action:model.toggleRoute) {
            Image(systemName:model.routeExpanded ? "chevron.down" : "chevron.up")
                .font(.system(size:10,weight:.semibold)).foregroundStyle(mint)
                .contentTransition(.symbolEffect(.replace))
                .frame(width:44,height:22)
                .background(mint.opacity(model.routeExpanded ? 0.12 : 0.06),in:Capsule())
                .overlay(Capsule().stroke(mint.opacity(0.10),lineWidth:0.5))
                .contentShape(Capsule())
        }.buttonStyle(.plain).captureControlBounds()
            .help(model.routeExpanded ? model.t("收起路线", "Hide full route") : model.t("查看全部目标", "Show all goals"))
            .accessibilityLabel(model.routeExpanded ? model.t("收起路线", "Hide full route") : model.t("查看全部目标", "Show all goals"))
            .accessibilityValue(model.routeExpanded ? "Expanded" : "Collapsed")
    }
    func progress(_ value: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment:.leading) {
                Capsule().fill(mint.opacity(0.12))
                Capsule().fill(mint.gradient).frame(width:max(3,g.size.width*value))
            }
        }.frame(height:5).accessibilityLabel("Goal progress").accessibilityValue("\(Int(value*100)) percent")
    }
    func product(_ p: Product?, start: Bool, group: [Product]) -> some View {
        let label = group.count > 1 ? group.map { String($0.name.split(separator:" ").first ?? "Goal") }.joined(separator:" + ") : p?.widgetName ?? (start ? model.t("出发", "Let’s go") : model.t("全部达成", "All earned"))
        return VStack(spacing:3) {
            ZStack {
                if group.count > 1 {
                    Doodle(icon:group[1].icon,emoji:group[1].emoji,size:48).rotationEffect(.degrees(12)).offset(x:15,y:-2)
                }
                Doodle(icon:p?.icon ?? (start ? "start" : "trophy"),emoji:p?.emoji ?? "",size:56)
                    .offset(x:group.count > 1 ? -11 : 0)
            }.frame(height:56)
            Text(label).font(.system(size:10,weight:.medium)).lineLimit(2).multilineTextAlignment(.center)
                .frame(width:82).fixedSize(horizontal:false,vertical:true).frame(height:26,alignment:.top)
            Text(p.map { model.text($0.cents) } ?? (start ? model.text(0) : model.t("漂亮", "Nice work")))
                .font(.system(size:9)).foregroundStyle(.secondary)
        }.frame(width:82).help(group.isEmpty ? label : group.map(\.name).joined(separator:" + "))
            .accessibilityElement(children:.combine)
    }
}

// SwiftUI supplies actual button bounds to AppKit so expanding the route never
// turns the disclosure or demo controls into window drag regions.
struct ControlRectsKey: PreferenceKey {
    static let defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value += nextValue() }
}
private extension View {
    func captureControlBounds() -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key:ControlRectsKey.self,value:[proxy.frame(in:.named("widget"))])
        })
    }
}

private struct RouteStop: Identifiable {
    var id: Int64 { cents }
    var cents: Int64
    var products: [Product]
    var title: String {
        if products.isEmpty { return "Start" }
        if products.count > 1 { return products.map { String($0.name.split(separator:" ").first ?? "Goal") }.joined(separator:" + ") }
        return products[0].widgetName
    }
}
private struct MetroRouteView: View {
    let products: [Product]
    let income: Int64
    let mint: Color
    var format: (Int64) -> String = { money($0) }
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    private var stops: [RouteStop] {
        [.init(cents:0,products:[])] + Dictionary(grouping:products,by: \.cents).sorted { $0.key < $1.key }.map { .init(cents:$0.key,products:$0.value) }
    }
    private var routePosition: Double {
        let list = stops
        guard let upper = list.firstIndex(where: { $0.cents > income }) else { return Double(list.count-1) }
        guard upper > 0 else { return 0 }
        let lower = list[upper-1].cents
        return Double(upper-1) + Double(max(0,income-lower))/Double(list[upper].cents-lower)
    }
    private func point(_ index: Int, width: CGFloat) -> CGPoint {
        let row = index / 4
        let column = row.isMultiple(of:2) ? index % 4 : 3-index % 4
        return CGPoint(x:42 + CGFloat(column)*(width-84)/3,y:54+CGFloat(row)*116)
    }
    private func between(_ a: CGPoint, _ b: CGPoint, t: Double, width: CGFloat) -> CGPoint {
        let u = CGFloat(t)
        if abs(a.y-b.y) < 1 { return CGPoint(x:a.x+(b.x-a.x)*u,y:a.y) }
        let side: CGFloat = a.x > width/2 ? 24 : -24
        return CGPoint(x:a.x+3*side*u*(1-u),y:a.y+(b.y-a.y)*(3*u*u-2*u*u*u))
    }
    private func routePath(until limit: Double, width: CGFloat) -> Path {
        var path = Path(); path.move(to:point(0,width:width))
        for index in 0..<max(0,stops.count-1) {
            let portion = min(1,max(0,limit-Double(index)))
            guard portion > 0 else { break }
            let a = point(index,width:width), b = point(index+1,width:width)
            for sample in 1...24 { path.addLine(to:between(a,b,t:portion*Double(sample)/24,width:width)) }
        }
        return path
    }
    var body: some View {
        let list = stops
        let contentHeight = CGFloat((list.count-1)/4)*116+114
        ScrollView(.vertical) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let segment = min(Int(routePosition),max(0,list.count-2))
                let fraction = min(1,routePosition-Double(segment))
                let current = between(point(segment,width:width),point(segment+1,width:width),t:fraction,width:width)
                ZStack(alignment:.topLeading) {
                    routePath(until:Double(list.count-1),width:width)
                        .stroke(mint.opacity(scheme == .dark ? 0.16 : 0.12),style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
                    routePath(until:routePosition,width:width)
                        .stroke(mint,style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
                    ForEach(Array(list.enumerated()),id:\.element.id) { index,stop in
                        let p = point(index,width:width)
                        let earned = income >= stop.cents
                        ZStack {
                            Circle().fill(scheme == .dark ? QuestPalette.dark : QuestPalette.cream)
                            Circle().stroke(earned ? mint : mint.opacity(0.28),lineWidth:2.5)
                        }.frame(width:12,height:12).position(p)
                        HStack(spacing:-9) {
                            if stop.products.isEmpty { Image(systemName:"flag.fill").font(.system(size:18)).foregroundStyle(mint.opacity(0.7)).frame(width:32,height:32) }
                            ForEach(stop.products) { product in Doodle(icon:product.icon,emoji:product.emoji,size:32) }
                        }.opacity(earned ? 1 : 0.70).position(x:p.x,y:p.y-38)
                        VStack(spacing:3) {
                            Text(stop.title).font(.system(size:9,weight:earned ? .medium : .regular)).multilineTextAlignment(.center)
                                .lineLimit(2).frame(width:79,height:26,alignment:.top)
                            Text(format(stop.cents)).font(.system(size:8)).monospacedDigit().foregroundStyle(earned ? mint : .secondary)
                        }.foregroundStyle(earned ? .primary : .secondary)
                            .frame(width:82,height:42,alignment:.top).position(x:p.x,y:p.y+41)
                            .help(stop.products.isEmpty ? "Start of today’s earnings" : stop.products.map(\.name).joined(separator:" + "))
                            .accessibilityElement(children:.ignore)
                            .accessibilityLabel("\(stop.title), \(format(stop.cents)), \(earned ? "earned" : "upcoming")")
                    }
                    ZStack {
                        Circle().fill(mint.opacity(0.12)).frame(width:56,height:56)
                        Circle().fill(scheme == .dark ? Color(red:0.10,green:0.16,blue:0.13) : QuestPalette.cream).frame(width:42,height:42)
                        Circle().stroke(mint,lineWidth:3).frame(width:42,height:42)
                        Text("NOW").font(.system(size:8,weight:.heavy,design:.rounded)).tracking(0.6).foregroundStyle(mint)
                    }.shadow(color:mint.opacity(0.15),radius:5,y:1)
                        .position(current)
                        .accessibilityElement(children:.ignore)
                        .accessibilityLabel("Current earnings: \(format(income))")
                        .animation(reduceMotion ? nil : .easeInOut(duration:0.35),value:income)
                }
            }.frame(height:contentHeight)
        }.scrollIndicators(.hidden).frame(height:346)
    }
}
