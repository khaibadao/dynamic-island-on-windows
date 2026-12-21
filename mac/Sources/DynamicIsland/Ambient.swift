import SwiftUI
import AppKit

/// A colour as three 0…1 numbers, so it can be scaled and mixed like on Windows.
struct RGB: Equatable, Hashable {
    var r: Double, g: Double, b: Double
    var color: Color { Color(red: r, green: g, blue: b) }
    func scaled(_ k: Double) -> RGB { RGB(r: r * k, g: g * k, b: b * k) }
    func lifted(_ by: Double) -> RGB { RGB(r: min(1, r + by), g: min(1, g + by), b: min(1, b + by)) }
    func mix(_ o: RGB, _ t: Double) -> RGB { RGB(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t) }
    static let white = RGB(r: 1, g: 1, b: 1)

    /// Windows' ColorExtractor.Vivid: a bright, saturated version for accents on black.
    var vivid: RGB {
        let mx = max(r, g, b), mn = min(r, g, b)
        let l = (mx + mn) / 2, d = mx - mn
        if d < 0.001 { return .white }
        let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
        if s < 0.04 { return .white }
        var h = mx == r ? (g - b) / d + (g < b ? 6 : 0) : mx == g ? (b - r) / d + 2 : (r - g) / d + 4
        h /= 6
        return RGB.hsl(h, max(s, s < 0.15 ? 0.45 : 0.6), 0.64)
    }
    var hsl: (h: Double, s: Double, l: Double) {
        let mx = max(r, g, b), mn = min(r, g, b)
        let l = (mx + mn) / 2, d = mx - mn
        if d < 0.0001 { return (0, 0, l) }
        let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
        var h = mx == r ? (g - b) / d + (g < b ? 6 : 0) : mx == g ? (b - r) / d + 2 : (r - g) / d + 4
        h /= 6
        return (h, s, l)
    }

    static func hsl(_ h: Double, _ s: Double, _ l: Double) -> RGB {
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q
        func hue(_ t0: Double) -> Double {
            var t = t0
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6 { return p + (q - p) * 6 * t }
            if t < 0.5 { return q }
            if t < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - t) * 6 }
            return p
        }
        return RGB(r: hue(h + 1.0 / 3), g: hue(h), b: hue(h - 1.0 / 3))
    }
}

/// Three colours from the album art, picked exactly like the Windows app does: the cover
/// shrunk to 64 px and softened, then the average around three spots (top-left, top-right,
/// bottom-middle), each mixed half-way with its vivid version.
struct Palette: Equatable, Hashable {
    var colours: [RGB]
    var accent: RGB { colours.first?.vivid ?? .white }
    var isNone: Bool { colours.isEmpty }
    static let none = Palette(colours: [])

    static func from(_ image: NSImage) -> Palette {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .none }
        let S = 64
        var px = [UInt8](repeating: 0, count: S * S * 4)
        guard let ctx = CGContext(data: &px, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .none }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: S, height: S))
        Blur.box(&px, width: S, height: S, radius: 3, passes: 3)
        // CGContext rows run bottom-up, Windows' top-down: flip y
        func sample(_ fx: Double, _ fy: Double) -> RGB {
            let cx = Int(fx * Double(S)), cy = Int((1 - fy) * Double(S))
            var r = 0, g = 0, b = 0, n = 0
            for y in max(0, cy - 8)..<min(S, cy + 8) {
                for x in max(0, cx - 8)..<min(S, cx + 8) {
                    let i = (y * S + x) * 4
                    r += Int(px[i]); g += Int(px[i + 1]); b += Int(px[i + 2]); n += 1
                }
            }
            let c = RGB(r: Double(r / max(1, n)) / 255, g: Double(g / max(1, n)) / 255, b: Double(b / max(1, n)) / 255)
            return c.mix(c.vivid, 0.5)
        }
        return Palette(colours: [sample(0.25, 0.3), sample(0.75, 0.35), sample(0.5, 0.8)]).rich
    }

    /// Deep and saturated, never washed out: a grey or pale cover used to give a whitish-grey
    /// backdrop. Each colour keeps its hue but gets real saturation and a darker lightness; a
    /// colour with no hue borrows the most colourful one's (or a deep blue-violet if the whole
    /// cover is grey).
    var rich: Palette {
        let parts = colours.map { $0.hsl }
        let lead = parts.max { $0.s < $1.s }
        let fallbackHue: Double = (lead?.s ?? 0) > 0.12 ? lead!.h : 0.68
        return Palette(colours: parts.map { c in
            let hue = c.s > 0.12 ? c.h : fallbackHue
            let sat = min(1, max(0.62, c.s * 1.25))
            // capped low (was up to 0.46): a light cover gave a backdrop bright enough to wash
            // out the white text; the colour stays, its brightness doesn't
            let light = min(0.34, max(0.2, c.l * 0.65))
            return RGB.hsl(hue, sat, light)
        })
    }
}

/// A plain box blur on RGBA bytes (three passes look like a Gaussian). Done on the CPU so it
/// works on any Mac, with or without a graphics chip, and only ever on small pictures.
enum Blur {
    static func box(_ px: inout [UInt8], width w: Int, height h: Int, radius r: Int, passes: Int) {
        guard r > 0 else { return }
        var tmp = [UInt8](repeating: 0, count: px.count)
        for _ in 0..<passes {
            for y in 0..<h {                                  // across
                for c in 0..<4 {
                    var sum = 0
                    for k in -r...r { sum += Int(px[(y * w + min(w - 1, max(0, k))) * 4 + c]) }
                    for x in 0..<w {
                        tmp[(y * w + x) * 4 + c] = UInt8(sum / (2 * r + 1))
                        let out = min(w - 1, max(0, x - r)), inn = min(w - 1, max(0, x + r + 1))
                        sum += Int(px[(y * w + inn) * 4 + c]) - Int(px[(y * w + out) * 4 + c])
                    }
                }
            }
            for x in 0..<w {                                  // down
                for c in 0..<4 {
                    var sum = 0
                    for k in -r...r { sum += Int(tmp[(min(h - 1, max(0, k)) * w + x) * 4 + c]) }
                    for y in 0..<h {
                        px[(y * w + x) * 4 + c] = UInt8(sum / (2 * r + 1))
                        let out = min(h - 1, max(0, y - r)), inn = min(h - 1, max(0, y + r + 1))
                        sum += Int(tmp[(inn * w + x) * 4 + c]) - Int(tmp[(out * w + x) * 4 + c])
                    }
                }
            }
        }
    }

    /// A music glyph in a colour, blurred like coloured smoke. Made once and kept, like the
    /// Windows app's cached notes; moving a ready picture costs almost nothing.
    private static var cache: [String: NSImage] = [:]
    static func glyph(_ text: String, size: CGFloat, colour: RGB, alpha: Double) -> NSImage {
        let key = "\(text)|\(size)|\(colour.r),\(colour.g),\(colour.b)"
        if let img = cache[key] { return img }
        let scale: CGFloat = 2, pad: CGFloat = 14
        let font = NSFont.systemFont(ofSize: size)
        let str = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: NSColor(red: colour.r, green: colour.g, blue: colour.b, alpha: alpha)])
        let box = str.size()
        let W = Int((box.width + pad * 2) * scale), H = Int((box.height + pad * 2) * scale)
        var px = [UInt8](repeating: 0, count: W * H * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.scaleBy(x: scale, y: scale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            str.draw(at: NSPoint(x: pad, y: pad))
            NSGraphicsContext.restoreGraphicsState()
        }
        Blur.box(&px, width: W, height: H, radius: Int(4.5 * scale), passes: 3)
        let data = CFDataCreate(nil, px, px.count)!
        let cg = CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4, space: space,
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                         provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        let made = NSImage(cgImage: cg, size: NSSize(width: CGFloat(W) / scale, height: CGFloat(H) / scale))
        cache[key] = made
        return made
    }
}

/// The animation clock. Normally the real time; the picture-taking mode sets fixed moments
/// to show how things move.
enum AnimClock {
    static var fixed: TimeInterval?
    static func t(_ date: Date) -> TimeInterval { fixed ?? date.timeIntervalSinceReferenceDate }

    /// WPF's DoubleAnimation(from, to) with AutoReverse and SineEase in-out, `seconds` each way.
    static func swing(_ t: TimeInterval, _ from: Double, _ to: Double, _ seconds: Double, delay: Double = 0) -> Double {
        let x = ((t + delay).truncatingRemainder(dividingBy: seconds * 2) + seconds * 2).truncatingRemainder(dividingBy: seconds * 2) / seconds
        let p = x <= 1 ? x : 2 - x
        return from + (to - from) * (1 - cos(.pi * p)) / 2
    }
}

/// Behind the open panel: a port of the Windows app's "loang màu". The song's colours as a
/// bright gradient, three big soft glows of them wandering underneath, music notes blurred
/// like coloured smoke drifting sideways (bobbing and tilting), and little four-pointed
/// sparks twinkling along — same paths, sizes and timings as on Windows.
struct AmbientBackdrop: View {
    var palette: Palette
    var moving: Bool

    // glyph, x, y (share of the panel), size, seconds to cross, bob, tilt, colour
    private static let notes: [(String, Double, Double, CGFloat, Double, Double, Double, Int)] = [
        ("\u{266A}", 0.06, 0.52, 62, 130, 14, 14, 0),
        ("\u{266B}", 0.20, 0.25, 56, 160, 18, 10, 1),
        ("\u{1D11E}", 0.34, 0.58, 80, 215, 10, 8, 2),
        ("\u{266F}", 0.47, 0.28, 44, 150, 16, 16, 0),
        ("\u{266C}", 0.58, 0.68, 58, 120, 20, 18, 1),
        ("\u{1D122}", 0.70, 0.32, 56, 185, 12, 12, 2),
        ("\u{266D}", 0.82, 0.60, 44, 155, 14, 12, 0),
        ("\u{2669}", 0.92, 0.22, 50, 140, 15, 14, 1),
        ("\u{266B}", 0.40, 0.88, 52, 175, 12, 10, 2),
    ]
    // x0, y0, x1, y1, seconds across, seconds down
    private static let blobs: [(Double, Double, Double, Double, Double, Double)] = [
        (-170, -50, 150, 40, 19, 13), (150, 30, -120, -40, 23, 16), (0, 70, 60, -60, 29, 21),
    ]

    var body: some View {
        ZStack {
            Color.black
            if !palette.isNone {
                ZStack {
                    // Measure outside the clock: a paused clock (Loang màu Nhẹ) kept drawing the
                    // colours at the panel's old size, leaving a lighter block in one corner
                    // when the panel grew.
                    GeometryReader { g in
                        let w: CGFloat = g.size.width, h: CGFloat = g.size.height
                        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { ctx in
                            layer(t: AnimClock.t(ctx.date), w: w, h: h)
                        }
                        .id(Int(w) * 10_000 + Int(h))   // a new size draws afresh
                    }
                    // a thin dark veil over all of it, darker at the top (status row) and bottom,
                    // so text and icons stay clear on any cover
                    LinearGradient(stops: [.init(color: .black.opacity(0.46), location: 0),
                                           .init(color: .black.opacity(0.30), location: 0.4),
                                           .init(color: .black.opacity(0.52), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .id(palette)                                     // a new song fades in over the old one
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 1.6), value: palette)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func layer(t: TimeInterval, w: CGFloat, h: CGFloat) -> some View {
        let c = palette.colours
        ZStack(alignment: .topLeading) {
            // base: the song's colours, bright and clear
            LinearGradient(stops: [.init(color: c[0].scaled(0.88).color, location: 0),
                                   .init(color: c[2].scaled(0.72).color, location: 0.6),
                                   .init(color: Color(red: 22 / 255, green: 18 / 255, blue: 30 / 255), location: 1)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

            // three soft glows wandering underneath
            ForEach(0..<3, id: \.self) { i in
                let b = Self.blobs[i], col = c[i]
                Ellipse()
                    .fill(RadialGradient(stops: [.init(color: col.color.opacity(0xB8 / 255.0), location: 0),
                                                 .init(color: col.color.opacity(0x55 / 255.0), location: 0.5),
                                                 .init(color: col.color.opacity(0), location: 1)],
                                         center: .center, startRadius: 0, endRadius: 210))
                    .frame(width: 420, height: 300)
                    .position(x: w / 2 + AnimClock.swing(t, b.0, b.2, b.4), y: h / 2 + AnimClock.swing(t, b.1, b.3, b.5))
            }

            // the notes: blurred smoke drifting sideways, bobbing and tilting
            ForEach(0..<Self.notes.count, id: \.self) { i in
                let n = Self.notes[i]
                let tint = c[n.7].lifted(64 / 255)   // Windows lifts by 40; a little more reads better on a Retina panel
                let img = Blur.glyph(n.0, size: n.3, colour: tint, alpha: 0xD8 / 255.0)
                let from = -Double(n.3) * 1.5, to = Double(w) + Double(n.3) * 0.5
                let start = n.1 * Double(w)
                let progress = ((t / n.4 + (start - from) / (to - from)).truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1)
                let x = from + (to - from) * progress
                let y0 = n.2 * Double(h) - Double(n.3) * 0.7
                let y = AnimClock.swing(t, y0 - n.5, y0 + n.5, 9 + Double(n.7) * 1.3)
                Image(nsImage: img)
                    .rotationEffect(.degrees(AnimClock.swing(t, -n.6, n.6, 14 + Double(n.7) * 2)))
                    .position(x: x + img.size.width / 2, y: y + img.size.height / 2)
            }

            // small sparks of light drifting along, twinkling
            ForEach(0..<7, id: \.self) { i in
                let size = 3 + Double(i % 3) * 1.2
                let sx = (Double(i) * 0.37 + 0.11).truncatingRemainder(dividingBy: 1) * Double(w)
                let sy = (Double(i) * 0.53 + 0.2).truncatingRemainder(dividingBy: 1) * Double(h)
                let cross = 140 + Double(i % 3) * 40
                let span = Double(w) + 40
                let x = -20 + ((t / cross * span + sx + 20).truncatingRemainder(dividingBy: span) + span).truncatingRemainder(dividingBy: span)
                Spark()
                    .fill(Color(red: 1, green: 0xFA / 255, blue: 0xEB / 255))
                    .frame(width: size * 2, height: size * 2)
                    .opacity(AnimClock.swing(t, 0.2, 0.95, 0.8 + Double(i % 4) * 0.35))
                    .position(x: x, y: sy)
            }
        }
        .frame(width: w, height: h)
        .clipped()
    }
}

/// The four-pointed spark: M0,-a L b,-b L a,0 L b,b L0,a L-b,b L-a,0 L-b,-b Z (b = a / 4).
struct Spark: Shape {
    func path(in r: CGRect) -> Path {
        let a = min(r.width, r.height) / 2, b = a * 0.25, c = CGPoint(x: r.midX, y: r.midY)
        var p = Path()
        let pts: [(CGFloat, CGFloat)] = [(0, -a), (b, -b), (a, 0), (b, b), (0, a), (-b, b), (-a, 0), (-b, -b)]
        p.move(to: CGPoint(x: c.x + pts[0].0, y: c.y + pts[0].1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: c.x + q.0, y: c.y + q.1)) }
        p.closeSubpath()
        return p
    }
}
