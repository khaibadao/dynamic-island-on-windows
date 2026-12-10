import SwiftUI
import AppKit

/// Two colours taken from the album art (a dark and a bright one), for the wash behind the panel.
struct Palette: Equatable {
    var a: Color
    var b: Color
    static let none = Palette(a: Theme.rgb(0x1C, 0x1E, 0x24), b: Theme.rgb(0x10, 0x11, 0x14))

    /// The art shrunk to 2 × 2: the top-left and bottom-right corners, a little brighter.
    static func from(_ image: NSImage) -> Palette {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .none }
        var px = [UInt8](repeating: 0, count: 16)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: &px, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .none }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        func colour(_ i: Int, lift: Double) -> Color {
            let r = Double(px[i]) / 255, g = Double(px[i + 1]) / 255, b = Double(px[i + 2]) / 255
            // keep the hue, make it rich enough to read as a colour on black
            let m = max(r, g, b, 0.001), k = min(1, max(lift, m) / m)
            return Color(red: r * k, green: g * k, blue: b * k)
        }
        return Palette(a: colour(0, lift: 0.62), b: colour(12, lift: 0.42))
    }
}

/// Behind the open panel: the song's colours, softly blurred, with music notes and little
/// sparkles drifting through like smoke (the Windows app's "loang màu").
struct AmbientBackdrop: View {
    var palette: Palette
    var moving: Bool
    private static let glyphs = ["♪", "♫", "♬", "♩", "♭", "♯", "𝄞", "𝄢", "♪"]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Color.black
                // soft colour pools (gradients rather than blurred shapes: same look, far cheaper)
                RadialGradient(colors: [palette.a.opacity(0.85), palette.a.opacity(0.35), .clear], center: UnitPoint(x: 0.12, y: 0.0),
                               startRadius: 0, endRadius: w * 0.62)
                RadialGradient(colors: [palette.b.opacity(0.8), palette.b.opacity(0.3), .clear], center: UnitPoint(x: 0.9, y: 1.0),
                               startRadius: 0, endRadius: w * 0.58)
                LinearGradient(colors: [.black.opacity(0.05), .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    Canvas { gc, size in
                        for i in 0..<Self.glyphs.count {
                            let seed = Double(i) * 1.7
                            let speed = 9 + Double(i % 4) * 3
                            let y = size.height + 20 - CGFloat((t * speed + seed * 60).truncatingRemainder(dividingBy: Double(size.height + 50)))
                            let x = size.width * CGFloat((Double(i) + 0.5) / Double(Self.glyphs.count)) + CGFloat(sin(t * 0.6 + seed) * 14)
                            let fade = min(1, max(0, Double(y) / Double(size.height))) * 0.22
                            gc.opacity = fade
                            gc.draw(Text(Self.glyphs[i]).font(.system(size: 13 + CGFloat(i % 3) * 3)).foregroundColor(.white),
                                    at: CGPoint(x: x, y: y))
                        }
                        for i in 0..<7 {
                            let seed = Double(i) * 2.3
                            let tw = 0.5 + 0.5 * sin(t * 1.3 + seed)
                            gc.opacity = 0.15 + 0.35 * tw
                            let p = CGPoint(x: size.width * CGFloat((seed * 0.137).truncatingRemainder(dividingBy: 1)),
                                            y: size.height * CGFloat((seed * 0.311 + 0.2).truncatingRemainder(dividingBy: 1)))
                            gc.draw(Text("✦").font(.system(size: 7 + CGFloat(tw) * 3)).foregroundColor(.white), at: p)
                        }
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.8), value: palette)
    }
}
