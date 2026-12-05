import SwiftUI
import AppKit
import ImageIO

struct Doodle: View {
    let icon: String
    var emoji: String = "✨"
    var size: CGFloat = 46
    let known = ["coffee","burger","ticket","game","sneaker","start","trophy"]
    private static let stickers: [String:NSImage] = {
        let ids = ["mixue","bilibili","bbq","labubu","lefit","babymonster","uniqlo","duolingo","anker","stanley","weeknd","gta6","jacquemus","miami"]
        return Dictionary(uniqueKeysWithValues: ids.compactMap { id in
            guard let url = Bundle.main.url(forResource:id,withExtension:"png",subdirectory:"Stickers"),
                  let source = CGImageSourceCreateWithURL(url as CFURL,nil),
                  let cgImage = CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:256,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) else { return nil }
            return (id,NSImage(cgImage:cgImage,size:NSSize(width:cgImage.width,height:cgImage.height)))
        })
    }()
    var body: some View {
        Group {
            if let image = Self.stickers[icon] {
                Image(nsImage:image).resizable().interpolation(.high).scaledToFit()
            } else if known.contains(icon) {
                Canvas { context, dimensions in
                    let scale = dimensions.width / 64
                    context.scaleBy(x: scale, y: scale)
                    func draw(_ points: [CGPoint], close: Bool = false, fill: Color? = nil) {
                        var p = Path(); if let first = points.first { p.move(to: first) }; for point in points.dropFirst() { p.addLine(to: point) }; if close { p.closeSubpath() }
                        if let fill { context.fill(p, with: .color(fill)) }
                        context.stroke(p, with: .color(Color.primary.opacity(0.82)), style: StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round))
                    }
                    func line(_ xy: [(CGFloat,CGFloat)], close: Bool = false, fill: Color? = nil) { draw(xy.map { CGPoint(x:$0.0,y:$0.1) }, close: close, fill: fill) }
                    let cream = Color(red:0.96,green:0.78,blue:0.45)
                    switch icon {
                    case "coffee":
                        line([(16,24),(19,51),(43,52),(47,24)],close:true,fill:cream.opacity(0.7))
                        line([(15,23),(48,22)]); line([(46,29),(55,30),(55,40),(46,42)]); line([(15,56),(49,55)])
                        line([(25,16),(23,11),(27,5)]); line([(36,16),(34,10),(38,4)])
                        line([(24,32),(25,43)])
                    case "burger":
                        var p = Path(); p.move(to: .init(x:11,y:27)); p.addCurve(to:.init(x:53,y:27),control1:.init(x:12,y:3),control2:.init(x:52,y:3)); p.closeSubpath()
                        context.fill(p,with:.color(cream)); context.stroke(p,with:.color(.primary),style:.init(lineWidth:2.3,lineCap:.round))
                        line([(10,33),(19,37),(27,32),(36,37),(45,32),(54,35)],fill:nil)
                        line([(12,42),(52,42),(49,53),(16,53)],close:true,fill:cream)
                        line([(11,40),(53,40)]); line([(24,17),(26,18)]); line([(37,15),(39,16)])
                    case "ticket":
                        line([(8,21),(48,10),(51,22),(47,27),(54,30),(58,43),(18,55),(14,43),(18,38),(11,35)],close:true,fill:cream.opacity(0.55))
                        line([(37,16),(39,22)]); line([(42,29),(44,35)]); line([(46,41),(48,46)])
                        line([(26,28),(30,31),(34,30),(32,35),(34,39),(29,38),(25,41),(25,36),(21,34),(26,33)],close:true)
                    case "game":
                        line([(16,20),(46,20),(55,43),(53,50),(45,51),(37,42),(26,42),(18,51),(9,49),(8,42)],close:true,fill:Color.purple.opacity(0.23))
                        line([(18,28),(18,38)]); line([(13,33),(23,33)]); line([(41,29),(42,29)]); line([(46,35),(47,35)])
                    case "sneaker":
                        line([(10,20),(23,23),(29,17),(38,34),(54,41),(57,51),(9,51),(7,42)],close:true,fill:Color.mint.opacity(0.3))
                        line([(9,45),(55,46)]); line([(29,27),(35,24)]); line([(33,33),(39,30)]); line([(37,38),(43,35)]); line([(14,29),(12,39),(24,39)])
                    case "trophy":
                        line([(19,12),(46,12),(43,34),(33,42),(22,34)],close:true,fill:cream)
                        line([(18,17),(9,17),(11,30),(22,34)]); line([(46,17),(55,17),(53,29),(43,34)])
                        line([(33,42),(33,52)]); line([(22,55),(44,55)])
                    default:
                        line([(18,47),(18,17),(45,21),(18,30)]); line([(11,50),(26,50)])
                    }
                    // Tiny off-axis sparkle is shared across the illustration family.
                    line([(55,7),(55,13)]); line([(52,10),(58,10)])
                }
            } else { Text(emoji.isEmpty ? "✨" : emoji).font(.system(size:size * 0.7)) }
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
