import AppKit
import SwiftUI
import AVFoundation
import QuartzCore

final class FloatingPanel: NSPanel {
    var controlRects: [CGRect] = []
    var anchored = false
    var onRightClick: ((NSEvent) -> Void)?
    var didMove: (() -> Void)?
    private var origin: NSPoint?
    private var initial: NSPoint?
    private var dragging = false
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .rightMouseDown { onRightClick?(event); return }
        if anchored { super.sendEvent(event); return }
        if CommandLine.arguments.contains("--trace") && [.leftMouseDown,.leftMouseDragged,.leftMouseUp].contains(event.type) { print("EVENT",event.type.rawValue,event.locationInWindow,frame); fflush(stdout) }
        let p = event.locationInWindow
        let location = CGPoint(x:p.x,y:frame.height-p.y)
        let isControl = controlRects.contains { $0.insetBy(dx:-3,dy:-3).contains(location) }
        switch event.type {
        case .leftMouseDown where !isControl:
            origin = convertPoint(toScreen:event.locationInWindow); initial = frame.origin; dragging = false; return
        case .leftMouseDragged where origin != nil:
            let now = convertPoint(toScreen:event.locationInWindow); let start = origin!
            if hypot(now.x-start.x,now.y-start.y) > 4 { dragging = true }
            if dragging, let initial { setFrameOrigin(NSPoint(x:initial.x+now.x-start.x,y:initial.y+now.y-start.y)) }
            return
        case .leftMouseUp where origin != nil:
            origin = nil; initial = nil; if dragging { didMove?() }; dragging = false; return
        default: super.sendEvent(event)
        }
    }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = QuestModel()
    var panel: FloatingPanel!
    var statusItem: NSStatusItem!
    var settings: SettingsController?
    var anchorTimer: Timer?
    var displayLink: CADisplayLink?
    var nextLanguagePoll = Date.distantPast
    var sizeReveal: (from: CGSize, to: CGSize, start: TimeInterval)?
    /// Host view stays at this size during the ease so SwiftUI lays the route out once.
    var pinnedContent: CGSize?
    var slotCache: CatAnchor.Slot?
    var slotCacheAt: TimeInterval = -.infinity
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        panel = FloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.hidesOnDeactivate = false; panel.isFloatingPanel = true; panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.isReleasedWhenClosed = false
        let host = NSHostingView(rootView:QuestView(model:model,onControlRects:{ [weak self] rects in self?.panel.controlRects = rects }))
        host.sizingOptions = []
        panel.contentView = host
        panel.onRightClick = { [weak self] event in self?.showWidgetMenu(event) }
        panel.didMove = { [weak self] in self?.clamp(); self?.savePosition() }
        model.onResize = { [weak self] in self?.resize(animated:true) }
        let screen = NSScreen.main!.visibleFrame
        resize(animated:false)
        if !panel.anchored {
            if let id = UserDefaults.standard.object(forKey:"panelScreen") as? Int,
               let savedScreen = NSScreen.screens.first(where:{ ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue == id }),
               let offset = UserDefaults.standard.string(forKey:"panelOffset") {
                let p = NSPointFromString(offset)
                panel.setFrameOrigin(NSPoint(x:savedScreen.visibleFrame.minX+p.x,y:savedScreen.visibleFrame.minY+p.y))
            }
            else if UserDefaults.standard.object(forKey:"panelScreen") == nil, let position = UserDefaults.standard.string(forKey:"panelOrigin") { panel.setFrameOrigin(NSPointFromString(position)) }
            else { panel.setFrameOrigin(NSPoint(x:screen.maxX-panel.frame.width-6,y:screen.maxY-panel.frame.height-6)) }
            clamp()
        }
        panel.orderFrontRegardless()
        syncClock()
        statusItem = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName:"dollarsign.circle",accessibilityDescription:"Paycheck Quest")
        statusItem.menu = makeMenu(); statusItem.menu?.delegate = self
        NotificationCenter.default.addObserver(self,selector:#selector(screenChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        if let i = CommandLine.arguments.firstIndex(of:"--qa"), CommandLine.arguments.count > i+1 {
            let path = CommandLine.arguments[i+1]
            Task { await captureQA(path) }
        }
        if CommandLine.arguments.contains("--demo") { model.startDemo() }
        if CommandLine.arguments.contains("--settings") { openSettings() }
        if CommandLine.arguments.contains("--pay") { openPaySettings() }
        if CommandLine.arguments.contains("--menu") { DispatchQueue.main.asyncAfter(deadline:.now()+1) { self.showMenu() } }
    }
    func followCat() {
        guard let slot = cachedSlot() else {
            slotCache = nil
            if panel.anchored {
                panel.anchored = false
                model.perched = false
                panel.level = .floating
                finishReveal(showing: model.routeExpanded)
                resize(animated: false)
                placeHost(in: panel.frame)
            }
            syncClock()
            return
        }
        if !model.perched { model.perched = true }
        if Date() >= nextLanguagePoll {
            nextLanguagePoll = Date().addingTimeInterval(0.4)
            model.syncLanguage()
        }
        if !panel.anchored {
            panel.anchored = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        }
        let level = NSWindow.Level(rawValue: min(slot.level + 1, Int(CGWindowLevelForKey(.screenSaverWindow)) - 1))
        if panel.level != level { panel.level = level }
        let size = revealedSize(toward: CatAnchor.panelSize(cat: slot.window, routeExpanded: model.routeExpanded))
        var frame = CatAnchor.panelFrame(slot: slot, size: size)
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(slot.window) }) ?? NSScreen.main {
            let bounds = screen.visibleFrame.insetBy(dx: 4, dy: 4)
            frame.origin.x = min(max(frame.minX, bounds.minX), bounds.maxX - frame.width)
            if frame.maxY > bounds.maxY { frame.origin.y = bounds.maxY - frame.height }
            if frame.minY < bounds.minY { frame.origin.y = bounds.minY }
        }
        let current = panel.frame
        if abs(current.minX - frame.minX) > 0.5 || abs(current.minY - frame.minY) > 0.5
            || abs(current.width - frame.width) > 0.5 || abs(current.height - frame.height) > 0.5 {
            panel.setFrame(frame, display: true)
        }
        placeHost(in: panel.frame)
        syncClock()
    }
    /// Window list is the expensive read. Position updates reuse it between polls.
    func cachedSlot() -> CatAnchor.Slot? {
        let now = ProcessInfo.processInfo.systemUptime
        if now - slotCacheAt < 1.0 / 30.0 { return slotCache }
        slotCacheAt = now
        slotCache = CatAnchor.current()
        return slotCache
    }
    /// Size eases with GSAP power3.out. The route stays at its final size and the window clips it.
    func revealedSize(toward target: CGSize) -> CGSize {
        let now = ProcessInfo.processInfo.systemUptime
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || panel.frame.width < 20 {
            if sizeReveal != nil || pinnedContent != nil || model.routeVisible != model.routeExpanded {
                finishReveal(showing: model.routeExpanded)
            }
            return target
        }
        if var sizeReveal {
            let toggled = abs(sizeReveal.to.width - target.width) > 40 || abs(sizeReveal.to.height - target.height) > 40
            if toggled {
                sizeReveal = (sample(sizeReveal, at: now), target, now)
                self.sizeReveal = sizeReveal
                showRouteForReveal(from: sizeReveal.from, to: target)
            }
            let t = (now - sizeReveal.start) / CatAnchor.revealDuration
            if t >= 1 {
                finishReveal(showing: model.routeExpanded)
                return target
            }
            let eased = CatAnchor.power3Out(CGFloat(t))
            return CGSize(
                width: sizeReveal.from.width + (sizeReveal.to.width - sizeReveal.from.width) * eased,
                height: sizeReveal.from.height + (sizeReveal.to.height - sizeReveal.from.height) * eased
            )
        }
        let dw = abs(panel.frame.width - target.width)
        let dh = abs(panel.frame.height - target.height)
        if dw > 12 || dh > 12 {
            let from = panel.frame.size
            sizeReveal = (from, target, now)
            showRouteForReveal(from: from, to: target)
            return from
        }
        if model.routeVisible != model.routeExpanded { model.routeVisible = model.routeExpanded }
        return target
    }
    func showRouteForReveal(from: CGSize, to: CGSize) {
        if !model.routeVisible { model.routeVisible = true }
        let width = max(pinnedContent?.width ?? 0, max(from.width, to.width))
        let height = max(pinnedContent?.height ?? 0, max(from.height, to.height))
        pinnedContent = CGSize(width: width, height: height)
    }
    func finishReveal(showing route: Bool) {
        sizeReveal = nil
        pinnedContent = nil
        if model.routeVisible != route { model.routeVisible = route }
    }
    /// Keeps the hosting view at the opened size so the route is not laid out again on each frame.
    func placeHost(in frame: CGRect) {
        guard let host = panel.contentView else { return }
        if let pin = pinnedContent {
            if host.autoresizingMask != [] { host.autoresizingMask = [] }
            let origin = NSPoint(x: 0, y: frame.height - pin.height)
            if host.frame.size != pin {
                host.frame = NSRect(origin: origin, size: pin)
            } else if host.frame.origin != origin {
                host.setFrameOrigin(origin)
            }
        } else if host.autoresizingMask != [.width, .height] {
            host.autoresizingMask = [.width, .height]
            host.frame = NSRect(origin: .zero, size: frame.size)
        }
    }
    func syncClock() {
        if sizeReveal != nil {
            guard displayLink == nil else { return }
            anchorTimer?.invalidate()
            anchorTimer = nil
            let link = panel.displayLink(target: self, selector: #selector(onDisplayLink(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        } else if anchorTimer == nil {
            displayLink?.invalidate()
            displayLink = nil
            let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.followCat() }
            }
            RunLoop.main.add(timer, forMode: .common)
            anchorTimer = timer
        }
    }
    @objc func onDisplayLink(_ link: CADisplayLink) {
        followCat()
    }
    func sample(_ reveal: (from: CGSize, to: CGSize, start: TimeInterval), at now: TimeInterval) -> CGSize {
        let t = min(1, max(0, (now - reveal.start) / CatAnchor.revealDuration))
        let eased = CatAnchor.power3Out(CGFloat(t))
        return CGSize(
            width: reveal.from.width + (reveal.to.width - reveal.from.width) * eased,
            height: reveal.from.height + (reveal.to.height - reveal.from.height) * eased
        )
    }
    func resize(animated: Bool) {
        if panel.anchored { followCat(); return }
        let size = model.expanded ? NSSize(width:436,height:model.routeExpanded ? 672 : 266) : NSSize(width:376,height:100)
        var r = panel.frame
        r.origin.x += r.width-size.width; r.origin.y += r.height-size.height; r.size = size
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = CatAnchor.revealDuration
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.33, 1, 0.68, 1)
                panel.animator().setFrame(r,display:true)
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+CatAnchor.revealDuration + 0.05) { [weak self] in self?.clamp(); self?.savePosition() }
        } else { panel.setFrame(r,display:true); clamp() }
    }
    func clamp() {
        let center = NSPoint(x:panel.frame.midX,y:panel.frame.midY)
        let screen = NSScreen.screens.first { $0.visibleFrame.contains(center) } ?? NSScreen.main!
        let bounds = screen.visibleFrame.insetBy(dx:6,dy:6); var r = panel.frame
        r.origin.x = min(max(r.minX,bounds.minX),bounds.maxX-r.width)
        r.origin.y = min(max(r.minY,bounds.minY),bounds.maxY-r.height)
        panel.setFrame(r,display:true)
    }
    func savePosition() {
        let d = UserDefaults.standard
        d.set(NSStringFromPoint(panel.frame.origin),forKey:"panelOrigin")
        if let screen = panel.screen {
            d.set((screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue,forKey:"panelScreen")
            d.set(NSStringFromPoint(NSPoint(x:panel.frame.minX-screen.visibleFrame.minX,y:panel.frame.minY-screen.visibleFrame.minY)),forKey:"panelOffset")
        }
    }
    @objc func screenChanged() { clamp(); savePosition() }
    @objc func showMenu() { statusItem.button?.performClick(nil) }
    func menuNeedsUpdate(_ menu: NSMenu) {
        let updated = makeMenu(); menu.removeAllItems()
        for item in updated.items { updated.removeItem(item); menu.addItem(item) }
    }
    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        func item(_ title: String,_ action: Selector) { let i = NSMenuItem(title:title,action:action,keyEquivalent:""); i.target = self; menu.addItem(i) }
        let zh = !model.english
        if model.perched {
            let note = NSMenuItem(title: zh ? "在小猫头顶" : "Above KuroCat", action: nil, keyEquivalent: "")
            note.isEnabled = false
            menu.addItem(note)
        }
        item(panel.isVisible ? (zh ? "隐藏组件" : "Hide Widget") : (zh ? "显示组件" : "Show Widget"),#selector(toggleVisible))
        item(model.expanded ? (zh ? "收起组件" : "Collapse Widget") : (zh ? "展开组件" : "Expand Widget"),#selector(toggleExpanded))
        menu.addItem(.separator()); item(zh ? "设置…" : "Settings…",#selector(openSettings)); item(zh ? "打开商品表…" : "Reveal Products CSV…",#selector(reveal)); item(zh ? "重新加载商品" : "Reload Products",#selector(reload))
        menu.addItem(.separator()); item(model.demo ? (zh ? "重播演示" : "Replay Demo") : (zh ? "开始演示" : "Start Demo"),#selector(demo))
        if model.demo { item(model.paused ? (zh ? "继续演示" : "Resume Demo") : (zh ? "暂停演示" : "Pause Demo"),#selector(pause)); item(zh ? "退出演示" : "Exit Demo",#selector(stop)) }
        if let error = model.error { menu.addItem(.separator()); let i = NSMenuItem(title:(zh ? "提示：" : "Notice: ") + error,action:nil,keyEquivalent:""); i.isEnabled = false; menu.addItem(i) }
        menu.addItem(.separator()); item(zh ? "退出工资计数器" : "Quit Paycheck Quest",#selector(quit))
        return menu
    }
    @objc func toggleVisible() { if panel.isVisible { panel.orderOut(nil) } else { clamp(); panel.orderFrontRegardless() } }
    @objc func toggleExpanded() { model.toggleExpanded() }
    func showWidgetMenu(_ event: NSEvent) {
        let menu = NSMenu()
        let pay = NSMenuItem(title: model.t("设定工资…", "Set Pay…"), action: #selector(openPaySettings), keyEquivalent: "")
        pay.target = self
        menu.addItem(pay)
        guard let view = panel.contentView else { return }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
    @objc func openPaySettings() { settings?.close(); settings = SettingsController(model:model, mode:.pay); settings?.present() }
    @objc func openSettings() { settings?.close(); settings = SettingsController(model:model, mode:.schedule); settings?.present() }
    @objc func reveal() { NSWorkspace.shared.activateFileViewerSelecting([model.productURL]) }
    @objc func reload() { model.reload(); if let e = model.error { let a = NSAlert(); a.messageText = "Couldn’t reload products"; a.informativeText = e; a.runModal() } }
    @objc func demo() { model.startDemo(); panel.orderFrontRegardless() }
    @objc func pause() { model.pauseDemo() }
    @objc func stop() { model.stopDemo() }
    @objc func quit() { savePosition(); NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { savePosition() }
    func captureQA(_ path: String) async {
        model.timer?.invalidate()
        let originalFrame = panel.frame
        let originalAppearance = model.appearance; let originalExpanded = model.expanded; let originalRoute = model.routeExpanded
        model.routeExpanded = false
        let cases: [(String,String,Bool,Int64,String,Bool)] = [
            ("light-expanded","light",true,2250,"On the clock",false),
            ("dark-expanded","dark",true,2250,"On the clock",false),
            ("light-capsule","light",false,2250,"On the clock",false),
            ("dark-capsule","dark",false,2250,"On the clock",false),
            ("break","light",true,7500,"On a break",false),
            ("complete","dark",true,25000,"Shift complete",false),
            ("unlock","light",true,1852,"On the clock",true),
            ("same-price-goals","light",true,5000,"On the clock",false),
            ("miami-goal","dark",true,17500,"Shift complete",false)
        ]
        for (name,theme,expanded,cents,status,celebrate) in cases {
            model.appearance = theme; model.expanded = expanded; model.income = cents; model.status = status
            model.eta = cents >= 22650 ? "Every goal, earned." : cents == 17500 ? "Beyond today’s shift" : cents == 7500 ? "Unlocks at 1:12 PM" : cents == 5000 ? "Unlocks at 11:21 AM" : "Unlocks at 10:00 AM"
            model.celebration = celebrate ? model.products.first : nil
            resize(animated:false)
            try? await Task.sleep(for:.milliseconds(550))
            guard let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { continue }
            view.cacheDisplay(in:view.bounds,to:rep)
            if let data = rep.representation(using:.png,properties:[:]) { try? data.write(to:URL(fileURLWithPath:path).appendingPathComponent(name+".png")) }
        }
        for (name,theme,cents) in [("route-light","light",Int64(5650)),("route-dark","dark",Int64(5650)),("route-start","light",Int64(0)),("route-complete","dark",Int64(25000))] {
            model.appearance = theme; model.expanded = true; model.routeExpanded = true
            model.income = cents; model.celebration = nil; model.status = "On the clock"
            model.eta = "Unlocks at 11:21 AM"; resize(animated:false)
            try? await Task.sleep(for:.milliseconds(600))
            if let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                view.cacheDisplay(in:view.bounds,to:rep)
                if let data = rep.representation(using:.png,properties:[:]) { try? data.write(to:URL(fileURLWithPath:path).appendingPathComponent(name+".png")) }
            }
        }
        model.routeExpanded = false
        model.appearance = "light"; model.expanded = true; model.celebration = nil; resize(animated:false)
        await recordDemo(URL(fileURLWithPath:path).deletingLastPathComponent().appendingPathComponent("Demo.mov"))
        model.appearance = originalAppearance; model.expanded = originalExpanded; model.routeExpanded = originalRoute; resize(animated:false); panel.setFrame(originalFrame,display:true)
        model.celebration = nil; model.stopDemo()
        model.timer = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in Task { @MainActor in self?.model.tick() } }
    }
    func recordDemo(_ url: URL) async {
        try? FileManager.default.removeItem(at:url)
        do {
            let writer = try AVAssetWriter(outputURL:url,fileType:.mov)
            let width = 872, height = 532
            let input = AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height])
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32ARGB,kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,kCVPixelBufferCGImageCompatibilityKey as String:true,kCVPixelBufferCGBitmapContextCompatibilityKey as String:true])
            writer.add(input); writer.startWriting(); writer.startSession(atSourceTime:.zero)
            model.startDemo()
            for frame in 0..<100 {
                model.clock.restart(at:ProcessInfo.processInfo.systemUptime-Double(frame)/20)
                model.tick()
                try? await Task.sleep(for:.milliseconds(50))
                guard let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) else { continue }
                view.cacheDisplay(in:view.bounds,to:rep)
                guard let cg = rep.cgImage else { continue }
                var optional: CVPixelBuffer?
                CVPixelBufferCreate(kCFAllocatorDefault,width,height,kCVPixelFormatType_32ARGB,[kCVPixelBufferCGImageCompatibilityKey:true,kCVPixelBufferCGBitmapContextCompatibilityKey:true] as CFDictionary,&optional)
                guard let buffer = optional else { continue }
                CVPixelBufferLockBaseAddress(buffer,[])
                if let ctx = CGContext(data:CVPixelBufferGetBaseAddress(buffer),width:width,height:height,bitsPerComponent:8,bytesPerRow:CVPixelBufferGetBytesPerRow(buffer),space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipFirst.rawValue) {
                    ctx.setFillColor(CGColor(red:0.91,green:0.92,blue:0.89,alpha:1)); ctx.fill(CGRect(x:0,y:0,width:width,height:height))
                    ctx.draw(cg,in:CGRect(x:0,y:0,width:width,height:height))
                }
                CVPixelBufferUnlockBaseAddress(buffer,[])
                while !input.isReadyForMoreMediaData { try? await Task.sleep(for:.milliseconds(5)) }
                adaptor.append(buffer,withPresentationTime:CMTime(value:Int64(frame),timescale:20))
            }
            input.markAsFinished(); await writer.finishWriting()
        } catch { model.error = "Demo export: \(error.localizedDescription)" }
    }

}
@main struct PaycheckQuestApp {
    @MainActor static func main() {
        let app = NSApplication.shared; let delegate = AppDelegate(); app.delegate = delegate; app.run()
    }
}
