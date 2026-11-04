import AppKit
import SwiftUI
import AVFoundation

final class FloatingPanel: NSPanel {
    var controlRects: [CGRect] = []
    var didMove: (() -> Void)?
    private var origin: NSPoint?
    private var initial: NSPoint?
    private var dragging = false
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func sendEvent(_ event: NSEvent) {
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
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        panel = FloatingPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.hidesOnDeactivate = false; panel.isFloatingPanel = true; panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView:QuestView(model:model,onControlRects:{ [weak self] rects in self?.panel.controlRects = rects }))
        panel.didMove = { [weak self] in self?.clamp(); self?.savePosition() }
        model.onResize = { [weak self] in self?.resize(animated:true) }
        let screen = NSScreen.main!.visibleFrame
        resize(animated:false)
        if let id = UserDefaults.standard.object(forKey:"panelScreen") as? Int,
           let savedScreen = NSScreen.screens.first(where:{ ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue == id }),
           let offset = UserDefaults.standard.string(forKey:"panelOffset") {
            let p = NSPointFromString(offset)
            panel.setFrameOrigin(NSPoint(x:savedScreen.visibleFrame.minX+p.x,y:savedScreen.visibleFrame.minY+p.y))
        }
        else if UserDefaults.standard.object(forKey:"panelScreen") == nil, let position = UserDefaults.standard.string(forKey:"panelOrigin") { panel.setFrameOrigin(NSPointFromString(position)) }
        else { panel.setFrameOrigin(NSPoint(x:screen.maxX-panel.frame.width-6,y:screen.maxY-panel.frame.height-6)) }
        clamp(); panel.orderFrontRegardless()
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
        if CommandLine.arguments.contains("--menu") { DispatchQueue.main.asyncAfter(deadline:.now()+1) { self.showMenu() } }
    }
    func resize(animated: Bool) {
        let size = model.expanded ? NSSize(width:436,height:model.routeExpanded ? 672 : 266) : NSSize(width:376,height:100)
        var r = panel.frame
        r.origin.x += r.width-size.width; r.origin.y += r.height-size.height; r.size = size
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0.25; panel.animator().setFrame(r,display:true) }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.28) { [weak self] in self?.clamp(); self?.savePosition() }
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
        item(panel.isVisible ? "Hide Widget" : "Show Widget",#selector(toggleVisible))
        item(model.expanded ? "Collapse Widget" : "Expand Widget",#selector(toggleExpanded))
        menu.addItem(.separator()); item("Settings…",#selector(openSettings)); item("Reveal Products CSV…",#selector(reveal)); item("Reload Products",#selector(reload))
        menu.addItem(.separator()); item(model.demo ? "Replay Demo" : "Start Demo",#selector(demo))
        if model.demo { item(model.paused ? "Resume Demo" : "Pause Demo",#selector(pause)); item("Exit Demo",#selector(stop)) }
        if let error = model.error { menu.addItem(.separator()); let i = NSMenuItem(title:"Notice: \(error)",action:nil,keyEquivalent:""); i.isEnabled = false; menu.addItem(i) }
        menu.addItem(.separator()); item("Quit Paycheck Quest",#selector(quit))
        return menu
    }
    @objc func toggleVisible() { if panel.isVisible { panel.orderOut(nil) } else { clamp(); panel.orderFrontRegardless() } }
    @objc func toggleExpanded() { model.toggleExpanded() }
    @objc func openSettings() { settings?.close(); settings = SettingsController(model:model); settings?.present() }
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
