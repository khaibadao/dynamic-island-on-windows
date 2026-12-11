import SwiftUI
import AppKit
import IslandCore

/// The black shape hanging from the top: square top corners (they sit under the menu bar,
/// against the real notch), round bottom ones.
struct NotchShape: Shape {
    var radius: CGFloat
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let rad = min(radius, r.height / 2, r.width / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - rad))
        p.addArc(center: CGPoint(x: r.maxX - rad, y: r.maxY - rad), radius: rad, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + rad, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + rad, y: r.maxY - rad), radius: rad, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// The pill's outline without its top edge (that one runs along the top of the screen).
struct NotchBorder: Shape {
    var radius: CGFloat
    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = CGRect(x: rect.minX + 0.5, y: rect.minY, width: rect.width - 1, height: rect.height - 0.5)   // keep the line inside
        let rad = min(max(0, radius - 0.5), r.height / 2, r.width / 2)
        p.move(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - rad))
        p.addArc(center: CGPoint(x: r.maxX - rad, y: r.maxY - rad), radius: rad, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX + rad, y: r.maxY))
        p.addArc(center: CGPoint(x: r.minX + rad, y: r.maxY - rad), radius: rad, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: r.minX, y: r.minY))
        return p
    }
}

struct IslandView: View {
    @EnvironmentObject var model: IslandModel

    private var size: CGSize {
        if model.expanded { return model.expandedSize }
        if model.alert != nil { return CGSize(width: model.collapsedWidth, height: model.notchSize.height + 50) }
        return CGSize(width: model.collapsedWidth, height: model.notchSize.height)
    }
    /// Loang màu: Đầy đủ (notes drift), Nhẹ (still), Tắt (plain black).
    private var ambientPalette: Palette {
        Store.shared.s.ambient == "off" || model.tab == .deadlines ? .none : model.music.palette
    }
    private var ambientMoving: Bool {
        let s = Store.shared.s
        if !model.expanded || s.ambient != "full" || model.inCall { return false }
        if s.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return false }
        return true
    }
    private var radius: CGFloat { model.expanded ? 23 : model.alert != nil ? 20 : 9 }

    /// A thin white line round the pill when it shows something (like the Windows pill's LED
    /// edge); none round the bare notch; faint on the open panel.
    private var borderOpacity: Double {
        if model.expanded { return 0.10 }
        return model.collapsedWidth > model.notchSize.width + 1 || model.alert != nil ? 0.55 : 0
    }

    /// The song's cover as a record spinning on its own beside the pill (only while closed).
    @ViewBuilder private var record: some View {
        let show: Bool = !model.expanded && model.alert == nil && model.pop == nil && model.music.track != nil
        let d: CGFloat = max(22, model.notchSize.height - 4)
        ZStack {
            if show {
                VinylRecord(artwork: model.music.artwork, spinning: model.music.track?.playing == true, size: d)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .frame(width: d, height: d)
        .offset(x: -(model.collapsedWidth / 2 + 8 + d / 2), y: (model.notchSize.height - d) / 2)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: show)
        .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.collapsedWidth)
        .allowsHitTesting(false)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if model.expanded {
                    AmbientBackdrop(palette: ambientPalette, moving: ambientMoving)
                        .transition(.opacity)
                } else {
                    Color.black
                }
                content
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipShape(NotchShape(radius: radius))
            .overlay(NotchBorder(radius: radius).stroke(Color.white.opacity(borderOpacity), lineWidth: 1))
            .softShadow(model.expanded ? 0.5 : 0, radius: 18, y: 8)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.expanded)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.alert)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.collapsedWidth)
            Spacer(minLength: 0)
        }
        .overlay(alignment: .top) { record }
        .frame(width: NotchController.windowSize.width, height: NotchController.windowSize.height, alignment: .top)
    }

    @ViewBuilder private var content: some View {
        if model.expanded {
            ExpandedView()
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        } else if let a = model.alert {
            VStack(spacing: 0) {
                CollapsedView().frame(height: model.notchSize.height)
                HStack(spacing: 10) {
                    Group {
                        if let k = a.tree {
                            TreeView(kind: k, dead: a.treeDead, animated: false, size: 26)
                                .frame(width: 30, height: 30).background(Circle().fill(a.treeDead ? Theme.rgb(0x3A, 0x2E, 0x26) : Theme.rgb(0x1F, 0x3A, 0x2A)))
                                .clipShape(Circle())
                        } else {
                            Image(systemName: a.symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(a.tint)
                                .frame(width: 30, height: 30).background(Circle().fill(Color.white.opacity(0.12)))
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.title).font(Theme.font(13, .semibold)).foregroundStyle(.white).lineLimit(1)
                        Text(a.subtitle).font(Theme.font(11.5)).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
            }
            .transition(.opacity)
        } else {
            CollapsedView()
        }
    }
}

/// Closed: the notch, with album art and moving bars on its two sides while music plays
/// (or the tree's leaf and countdown while one is growing), like the Windows pill.
struct CollapsedView: View {
    @EnvironmentObject var model: IslandModel

    /// iPhone-style: left the leaf (tree) or stopwatch (timer); right the time left (tree green /
    /// timer orange) and the sound bars. The cover spins as a record beside the pill.
    var body: some View {
        Group {
            if let pop = model.pop { PopView(pop: pop) } else { rest }
        }
        .padding(.horizontal, 10)
        .frame(height: model.notchSize.height)
    }

    @ViewBuilder private var rest: some View {
        let f = model.focus
        let focus = f.running || f.onBreak
        let timer = !focus ? model.quickTimer : nil
        let playing = model.music.track?.playing == true
        HStack(spacing: 0) {
            if focus {
                SwayingLeaf(onBreak: f.onBreak)
            } else if timer != nil {
                Image(systemName: "stopwatch.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.timer).frame(width: 24)
            }
            Spacer(minLength: 0)
            if focus {
                LedText(text: Self.mmss(f.onBreak ? f.breakRemaining : f.remaining), colour: f.onBreak ? Theme.timer : Theme.focus)
            } else if let t = timer {
                LedText(text: QuickTimer.format(t.end.timeIntervalSince(model.now)), colour: Theme.timer)
            }
            if playing {
                Bars(playing: true, tint: barTint).frame(width: 24, height: 14).padding(.leading, focus || timer != nil ? 7 : 0)
            }
        }
    }

    /// The sound bars take the song's colour (a little lighter), white without one.
    private var barTint: Color {
        let p = model.music.palette
        return p.isNone ? .white : p.accent.mix(.white, 0.25).color
    }

    static func mmss(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded(.up)))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

/// The leaf rocks a few degrees on its stem, like in a light breeze (Windows: SwayLeaf).
struct SwayingLeaf: View {
    let onBreak: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = AnimClock.t(ctx.date).truncatingRemainder(dividingBy: 3.2)
            Image(systemName: onBreak ? "cup.and.saucer.fill" : "leaf.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(onBreak ? Theme.timer : Theme.focus)
                .rotationEffect(.degrees(onBreak ? 0 : Self.angle(t)), anchor: .bottom)
                .frame(width: 24)
        }
    }
    /// Keyframes −7° at 0.9 s, 5° at 2.0 s, −2° at 2.7 s, 0 at 3.2 s (sine eased).
    static func angle(_ t: Double) -> Double {
        let keys: [(Double, Double)] = [(0, 0), (0.9, -7), (2.0, 5), (2.7, -2), (3.2, 0)]
        for i in 1..<keys.count where t <= keys[i].0 {
            let (t0, a0) = keys[i - 1], (t1, a1) = keys[i]
            let k: Double = (t - t0) / (t1 - t0)
            let e: Double = (1 - cos(Double.pi * k)) / 2
            return a0 + (a1 - a0) * e
        }
        return 0
    }
}

/// Volume, headset and charging, grown out of the pill for a moment.
struct PopView: View {
    let pop: PillPop
    var body: some View {
        switch pop {
        case let .volume(v, muted):
            HStack(spacing: 0) {
                Image(systemName: muted || v < 0.005 ? "speaker.slash.fill" : v < 0.34 ? "speaker.wave.1.fill" : v < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
                    .font(.system(size: 13)).foregroundStyle(.white).frame(width: 26, alignment: .leading)
                Spacer(minLength: 0)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.w(0x40))
                        Capsule().fill(.white).frame(width: g.size.width * CGFloat(muted ? 0 : min(1, max(0, v))))
                    }
                }
                .frame(width: 86, height: 4)
                Text(muted ? "Tắt" : "\(Int((v * 100).rounded()))").font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.w(0xCC))
                    .frame(minWidth: 26, alignment: .trailing)
            }
        case let .headset(name, percent, parts, low):
            let colour = percent <= 20 ? Color(hex: "#FF453A") : percent <= 50 ? Color(hex: "#FFB020") : Color(hex: "#34C759")
            HStack(spacing: 0) {
                Image(systemName: name.lowercased().contains("airpods") ? "airpodspro" : "headphones").font(.system(size: 15)).foregroundStyle(.white).padding(.trailing, 8)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(low ? "Pin yếu · nhớ sạc nhé" : parts >= 2 ? "Đã kết nối · \(parts) tai" : parts == 1 ? "Đã kết nối · 1 tai" : "Đã kết nối")
                        .font(.system(size: 10.5)).foregroundStyle(low ? colour : Color.w(0xAA)).lineLimit(1)
                }
                .frame(maxWidth: 120, alignment: .leading)
                Spacer(minLength: 0)
                BatteryIcon(percent: percent, colour: colour)
                Text("\(percent)%").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).frame(minWidth: 30, alignment: .trailing).padding(.leading, 7)
            }
        case let .charging(percent, charging):
            let colour = charging ? Color(hex: "#30D158") : percent <= 20 ? Color(hex: "#FF453A") : Color(hex: "#F2F2F2")
            HStack(spacing: 0) {
                Image(systemName: charging ? "battery.100percent.bolt" : "battery.50percent").font(.system(size: 15)).foregroundStyle(colour).padding(.trailing, 8)
                Text(charging ? "Đang sạc" : "Đã rút sạc").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                Spacer(minLength: 0)
                BatteryIcon(percent: percent, colour: colour)
                Text("\(percent)%").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).frame(minWidth: 30, alignment: .trailing).padding(.leading, 7)
            }
        }
    }
}

/// The little battery drawn on Windows (24 × 12, a tip, a fill in the colour).
struct BatteryIcon: View {
    let percent: Int
    let colour: Color
    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).stroke(Color.w(0xCC), lineWidth: 1).frame(width: 21, height: 12)
                RoundedRectangle(cornerRadius: 1.5).fill(colour).frame(width: max(1.5, 16 * CGFloat(percent) / 100), height: 7).padding(.leading, 2.5)
            }
            RoundedRectangle(cornerRadius: 1).fill(Color.w(0xCC)).frame(width: 2, height: 5)
        }
    }
}

/// Digits drawn like a seven-segment LED clock ("18:28"); unlit segments show faintly behind,
/// every digit the same width. Port of the Windows LedClock.
struct LedText: View {
    let text: String
    let colour: Color
    var height: CGFloat = 13

    /// One shape for the lit segments and one for the faint unlit ones.
    var body: some View {
        let w = LedShape.width(text, height)
        ZStack {
            LedShape(text: text, lit: false).fill(colour.opacity(0.12))
            LedShape(text: text, lit: true).fill(colour)
        }
        .frame(width: w, height: height)
        .fixedSize()
    }
}

struct LedShape: Shape {
    let text: String
    let lit: Bool

    static func width(_ text: String, _ h: CGFloat) -> CGFloat {
        let digits = CGFloat(text.filter { $0 != ":" }.count), colons = CGFloat(text.filter { $0 == ":" }.count)
        let gaps = CGFloat(max(0, text.count - 1))
        return digits * h * 0.56 + colons * h * 0.2 + gaps * h * 0.16
    }

    // segments a b c d e f g
    static let on: [[Bool]] = [
        [true, true, true, true, true, true, false], [false, true, true, false, false, false, false],
        [true, true, false, true, true, false, true], [true, true, true, true, false, false, true],
        [false, true, true, false, false, true, true], [true, false, true, true, false, true, true],
        [true, false, true, true, true, true, true], [true, true, true, false, false, false, false],
        [true, true, true, true, true, true, true], [true, true, true, true, false, true, true],
    ]

    func path(in r: CGRect) -> Path {
        var p = Path()
        let h = r.height, w = h * 0.56, t = max(1.4, h * 0.13), gap = h * 0.16
        var x = r.minX
        for ch in text {
            if ch == ":" {
                if lit {
                    let d = h * 0.14, cx = x + h * 0.1
                    p.addEllipse(in: CGRect(x: cx - d / 2, y: r.minY + h * 0.3 - d / 2, width: d, height: d))
                    p.addEllipse(in: CGRect(x: cx - d / 2, y: r.minY + h * 0.7 - d / 2, width: d, height: d))
                }
                x += h * 0.2 + gap
                continue
            }
            let digit = Int(String(ch)) ?? -1
            let states = digit >= 0 && digit <= 9 ? Self.on[digit] : [Bool](repeating: false, count: 7)
            let segs: [CGRect] = [
                CGRect(x: t * 0.6, y: 0, width: w - t * 1.2, height: t),                  // a
                CGRect(x: w - t, y: t * 0.6, width: t, height: h / 2 - t * 0.9),          // b
                CGRect(x: w - t, y: h / 2 + t * 0.3, width: t, height: h / 2 - t * 0.9),  // c
                CGRect(x: t * 0.6, y: h - t, width: w - t * 1.2, height: t),              // d
                CGRect(x: 0, y: h / 2 + t * 0.3, width: t, height: h / 2 - t * 0.9),      // e
                CGRect(x: 0, y: t * 0.6, width: t, height: h / 2 - t * 0.9),              // f
                CGRect(x: t * 0.6, y: h / 2 - t / 2, width: w - t * 1.2, height: t),      // g
            ]
            for i in 0..<7 where states[i] == lit {
                p.addRoundedRect(in: segs[i].offsetBy(dx: x, dy: r.minY), cornerSize: CGSize(width: t / 2, height: t / 2))
            }
            x += w + gap
        }
        return p
    }
}

func clock(_ t: TimeInterval) -> String {
    let s = max(0, Int(t.rounded(.up)))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

struct Artwork: View {
    let image: NSImage?
    let size: CGFloat
    var radius: CGFloat?
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Theme.music, Theme.rgb(0x8E, 0x5C, 0xFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius ?? size * 0.2, style: .continuous))
    }
}

/// The sound bars (7, bass to treble), each rising and falling at its own speed (Windows:
/// AnimateBars, 0.2–1.0 with 420–620 ms sine swings).
struct Bars: View {
    let playing: Bool
    var tint: Color = .white
    static let speeds: [Double] = [0.42, 0.56, 0.36, 0.50, 0.44, 0.62, 0.38]
    static let rest: [Double] = [0.3, 0.55, 0.4, 0.7, 0.45, 0.6, 0.35]
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing)) { ctx in
            let t = AnimClock.t(ctx.date)
            HStack(alignment: .center, spacing: 1.6) {
                ForEach(0..<7, id: \.self) { i in
                    Capsule().fill(tint).frame(width: 2)
                        .scaleEffect(x: 1, y: CGFloat(playing ? AnimClock.swing(t, 0.2, 1.0, Self.speeds[i]) : Self.rest[i]), anchor: .center)
                }
            }
        }
    }
}

/// A record: black vinyl with fine grooves, the cover as its label, a small hole in the middle.
/// Turns while the song plays (one turn every 4 s), stops where it is when paused; the light
/// on the grooves stays put, like on a real turntable.
struct VinylRecord: View {
    let artwork: NSImage?
    let spinning: Bool
    let size: CGFloat
    @StateObject private var spin = Spin()

    final class Spin: ObservableObject {
        var angle: Double = 0
        var last: TimeInterval?
        func advance(_ t: TimeInterval, _ on: Bool) -> Double {
            if let l = last, on { angle = (angle + (t - l) * 90).truncatingRemainder(dividingBy: 360) }
            last = t
            return angle
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !spinning)) { ctx in
            let a = spin.advance(AnimClock.t(ctx.date), spinning)
            ZStack {
                Circle().fill(Color(red: 0.05, green: 0.05, blue: 0.06))
                Group {
                    ForEach(0..<4, id: \.self) { i in
                        Circle().stroke(Color.white.opacity(0.07), lineWidth: 0.5)
                            .frame(width: size * (0.62 + CGFloat(i) * 0.1), height: size * (0.62 + CGFloat(i) * 0.1))
                    }
                    Group {
                        if let artwork {
                            Image(nsImage: artwork).resizable().scaledToFill()
                        } else {
                            LinearGradient(colors: [Theme.music, Theme.rgb(0x8E, 0x5C, 0xFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        }
                    }
                    .frame(width: size * 0.5, height: size * 0.5)
                    .clipShape(Circle())
                }
                .rotationEffect(.degrees(a))
                // light caught by the grooves (does not turn)
                Circle().fill(AngularGradient(stops: [.init(color: .white.opacity(0), location: 0),
                                                      .init(color: .white.opacity(0.16), location: 0.12),
                                                      .init(color: .white.opacity(0), location: 0.25),
                                                      .init(color: .white.opacity(0), location: 0.5),
                                                      .init(color: .white.opacity(0.12), location: 0.62),
                                                      .init(color: .white.opacity(0), location: 0.75),
                                                      .init(color: .white.opacity(0), location: 1)], center: .center))
                    .mask(Circle().strokeBorder(Color.white, lineWidth: size * 0.25))
                Circle().fill(Color.black).frame(width: size * 0.09, height: size * 0.09)
                Circle().strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
            }
            .frame(width: size, height: size)
        }
    }
}
