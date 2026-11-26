import AppKit
import CoreGraphics

/// Reads the KuroCat window frame and places the paycheck card above the cat's head.
/// This file never installs a keyboard hook, event tap, or HID listener.
enum CatAnchor {
    struct Slot {
        var window: CGRect
        var headTop: CGFloat
        var headCenterX: CGFloat
        var level: Int
    }

    /// Resting pose, measured on the 360×384 KuroCat window.
    /// The cat's ears start well below the window top; the keyboard sits under the body.
    private static let headTopFraction: CGFloat = 144.0 / 384.0
    private static let headCenterFraction: CGFloat = 190.0 / 360.0
    private static let cardWidthFraction: CGFloat = 230.0 / 360.0
    /// Collapsed card hugs its text. The old cat-height frame left the bottom half empty.
    static let collapsedWindowHeight: CGFloat = 176
    /// The route lays out four columns. Narrower than this and the labels overlap.
    static let expandedWindowWidth: CGFloat = 520
    /// Laid out once at the open width, then clipped. Animating this width reflows the route every frame.
    static var routeLayoutWidth: CGFloat { expandedWindowWidth - shadowPad * 2 - 28 }
    static let shadowPad: CGFloat = 12
    /// GSAP power3.out, the same curve as `1 - (1 - t)³`, over the core default-ish reveal.
    static let revealDuration: TimeInterval = 0.6
    static func power3Out(_ t: CGFloat) -> CGFloat {
        let p = min(1, max(0, t))
        return 1 - pow(1 - p, 3)
    }

    static func current() -> Slot? {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let target = 360.0 / 384.0
        var best: (frame: CGRect, level: Int, score: CGFloat)?
        for dict in info {
            guard (dict[kCGWindowOwnerName as String] as? String) == "KuroCat" else { continue }
            guard let raw = dict[kCGWindowBounds as String] as? [String: Any] else { continue }
            let cg = CGRect(x: number(raw["X"]), y: number(raw["Y"]), width: number(raw["Width"]), height: number(raw["Height"]))
            guard cg.width > 80, cg.height > 80 else { continue }
            let name = dict[kCGWindowName as String] as? String ?? ""
            let aspect = cg.width / cg.height
            let score = abs(aspect - target) + (name == "KuroCat" ? 0 : 0.25)
            guard score < 0.35 else { continue }
            let level = (dict[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 3
            if best == nil || score < best!.score {
                best = (appKitFrame(cg), level, score)
            }
        }
        guard let best else { return nil }
        return Slot(
            window: best.frame,
            headTop: best.frame.maxY - best.frame.height * headTopFraction,
            headCenterX: best.frame.minX + best.frame.width * headCenterFraction,
            level: best.level
        )
    }

    static func panelSize(cat: CGRect, routeExpanded: Bool) -> CGSize {
        let scale = cat.height / 384
        let narrow = cat.width * cardWidthFraction + shadowPad * 2
        let width = routeExpanded ? max(narrow, expandedWindowWidth) : narrow
        let height = collapsedWindowHeight + (routeExpanded ? 380 * scale : 0)
        return CGSize(width: width, height: height)
    }

    /// Bottom of the panel sits just above the ears. Growth extends upward.
    static func panelFrame(slot: Slot, size: CGSize) -> CGRect {
        CGRect(
            x: slot.headCenterX - size.width / 2,
            y: slot.headTop + 4,
            width: size.width,
            height: size.height
        )
    }

    private static func number(_ value: Any?) -> CGFloat {
        CGFloat(truncating: (value as? NSNumber) ?? 0)
    }

    /// KuroCat stores this in its own preferences. Missing value means Chinese.
    enum Language {
        static func isEnglish() -> Bool {
            let domain = "com.chanke.kurocat" as CFString
            CFPreferencesAppSynchronize(domain)
            let raw = CFPreferencesCopyAppValue("KuroCat.Language" as CFString, domain) as? String
            return raw == "en"
        }
    }

    private static func appKitFrame(_ cg: CGRect) -> CGRect {
        let primary = NSScreen.screens.first { $0.frame.origin == .zero } ?? NSScreen.main!
        return CGRect(
            x: cg.origin.x,
            y: primary.frame.height - cg.origin.y - cg.height,
            width: cg.width,
            height: cg.height
        )
    }
}
