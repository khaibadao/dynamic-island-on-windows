import SwiftUI
import AppKit
import IslandCore

/// The black shape hanging from the top: square top corners (they sit under the menu bar,
/// against the real notch), round bottom ones.
/// The island's outline: round bottom corners and, at the top, two shoulders that curve out
/// into the screen's top edge, so it reads as the notch growing rather than a box stuck on.
struct NotchShape: Shape {
    var radius: CGFloat
    var shoulder: CGFloat = 0
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(radius, shoulder) }
        set { radius = newValue.first; shoulder = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let sh: CGFloat = min(shoulder, r.width / 4)
        let body = CGRect(x: r.minX + sh, y: r.minY, width: r.width - 2 * sh, height: r.height)
        let rad: CGFloat = min(radius, body.height / 2, body.width / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        // right shoulder: from the screen edge, curving down into the side
        p.addQuadCurve(to: CGPoint(x: body.maxX, y: body.minY + sh), control: CGPoint(x: body.maxX, y: body.minY))
        p.addLine(to: CGPoint(x: body.maxX, y: body.maxY - rad))
        p.addArc(center: CGPoint(x: body.maxX - rad, y: body.maxY - rad), radius: rad, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: body.minX + rad, y: body.maxY))
        p.addArc(center: CGPoint(x: body.minX + rad, y: body.maxY - rad), radius: rad, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: body.minX, y: body.minY + sh))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: body.minX, y: body.minY))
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
        return CGSize(width: model.collapsedWidth, height: model.pillHeight)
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
    /// Not boxy: the closed pill's ends are fully round (half its height), like a capsule
    /// hanging from the top edge.
    private var radius: CGFloat { model.expanded ? 23 : model.pillHeight / 2 }
    /// The curved shoulders where it meets the screen's top edge (none round the bare notch,
    /// which keeps exactly the notch's own shape).
    private var shoulder: CGFloat {
        if model.expanded { return 10 }
        let grown: Bool = model.collapsedWidth > model.notchSize.width + 1
        return grown ? 10 : 0
    }

    /// A faint edge on the open panel only.
    private var borderOpacity: Double {
        if model.expanded { return 0.10 }
        return 0   // no edge round the closed pill: it sits in the menu bar like the notch
    }


    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // the message: a dot slips out of the notch, drops a little, then spreads
                if !model.expanded, let a = model.alert {
                    AlertBubble(alert: a)
                        .padding(.top, model.alertOpen ? model.pillHeight + 6 : model.pillHeight - 8)
                        .transition(.asymmetric(insertion: .scale(scale: 0.2, anchor: .top).combined(with: .opacity),
                                                removal: .scale(scale: 0.2, anchor: .top).combined(with: .opacity)))
                }
            ZStack(alignment: .top) {
                if model.expanded {
                    AmbientBackdrop(palette: ambientPalette, moving: ambientMoving)
                        .transition(.opacity)
                } else {
                    Color.black
                }
                content.padding(.horizontal, shoulder)
            }
            .frame(width: size.width + 2 * shoulder, height: size.height, alignment: .top)
            .clipShape(NotchShape(radius: radius, shoulder: shoulder))
            .overlay(NotchShape(radius: radius, shoulder: shoulder).stroke(Color.white.opacity(borderOpacity), lineWidth: 1))
            .softShadow(model.expanded ? 0.5 : 0, radius: 18, y: 8)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.expanded)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.alert)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: model.collapsedWidth)
            }
            Spacer(minLength: 0)
        }
        .frame(width: NotchController.windowSize.width, height: NotchController.windowSize.height, alignment: .top)
    }

    @ViewBuilder private var content: some View {
        if model.expanded {
            ExpandedView()
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        } else {
            CollapsedView()
        }
    }
}

/// A message: drops out of the notch as a dot, spreads to both sides, shows its text; follows
/// two fingers to the right to be put away; a click opens where it belongs.
struct AlertBubble: View {
    @EnvironmentObject var model: IslandModel
    let alert: IslandAlert

    private var open: Bool { model.alertOpen }
    private var width: CGFloat { open ? model.alertBubbleWidth : IslandModel.alertDot }
    private var height: CGFloat {
        // the bubble lets go a little as the message is pushed away
        let give: CGFloat = min(12, model.alertDrag * 0.07)
        return open ? IslandModel.alertBubbleHeight - give : IslandModel.alertDot
    }
    private var fade: Double { max(0, 1 - Double(model.alertDrag) / 260) }
    private var shrink: CGFloat { 1 - min(0.08, model.alertDrag / 2400) }

    var body: some View {
        let a = alert
        ZStack(alignment: .center) {
            RoundedRectangle(cornerRadius: open ? 24 : IslandModel.alertDot / 2, style: .continuous)
                .fill(Color.black)
            HStack(spacing: 12) {
                Group {
                    if let icon = a.appIcon {
                        Image(nsImage: icon).resizable().interpolation(.high).frame(width: 34, height: 34)
                            .frame(width: 40, height: 40)
                    } else if let k = a.tree {
                        TreeView(kind: k, dead: a.treeDead, animated: false, size: 32)
                            .frame(width: 40, height: 40).background(Circle().fill(a.treeDead ? Theme.rgb(0x3A, 0x2E, 0x26) : Theme.rgb(0x1F, 0x3A, 0x2A)))
                            .clipShape(Circle())
                    } else {
                        Image(systemName: a.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(a.tint)
                            .frame(width: 40, height: 40).background(Circle().fill(a.tint.opacity(0.22)))
                    }
                }
                .overlay(Circle().stroke(a.tint.opacity(a.urgent ? 0.9 : 0), lineWidth: 2).padding(-3))
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.title).font(Theme.font(15, .semibold)).foregroundStyle(a.urgent ? a.tint : .white).lineLimit(1)
                    if !a.subtitle.isEmpty {
                        Text(a.subtitle).font(Theme.font(12.5)).foregroundStyle(Color.white.opacity(0.78)).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(width: model.alertBubbleWidth, height: IslandModel.alertBubbleHeight, alignment: .leading)
            // follows the fingers to the right, fading and shrinking a touch
            .offset(x: model.alertDrag)
            .scaleEffect(shrink, anchor: .leading)
            .opacity(open ? fade : 0)
            .animation(.easeOut(duration: open ? 0.22 : 0.1).delay(open ? 0.1 : 0), value: open)
        }
        .frame(width: width, height: height, alignment: .center)
        .clipShape(RoundedRectangle(cornerRadius: open ? 24 : IslandModel.alertDot / 2, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: open ? 24 : IslandModel.alertDot / 2, style: .continuous)
            .strokeBorder(alert.tint.opacity(open ? 0.18 : 0), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { model.tapAlert() }
    }
}

/// Closed: the notch, with album art and moving bars on its two sides while music plays
/// (or the tree's leaf and countdown while one is growing), like the Windows pill.
struct CollapsedView: View {
    @EnvironmentObject var model: IslandModel

    /// Fits the menu bar: exactly the notch's height, no edge. Left the leaf (tree; a cup on a
    /// break), stopwatch or a music note; right the time left in round digits (or the sound
    /// bars) with a thin progress line right under it.
    var body: some View {
        Group {
            if let pop = model.pop { PopView(pop: pop) } else { rest }
        }
        .padding(.horizontal, 12)
        .frame(height: model.notchSize.height)
        .frame(height: model.pillHeight, alignment: .top)
        // The progress runs along the very bottom, all the way across: the pill reaches 3 pt
        // below the notch for it, so the line passes *under* the notch instead of behind it,
        // and it stays clear of the round corners.
        .overlay(alignment: .bottom) {
            if model.pop == nil, model.alert == nil, let pr = progress {
                ProgressUnderline(progress: pr.0, colour: pr.1)
                    .padding(.horizontal, 13)   // clear of the round ends
                    .padding(.bottom, 1)
            }
        }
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
                Image(systemName: "stopwatch.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.timer).frame(width: 18)
            } else if playing {
                Image(systemName: "music.note").font(.system(size: 12, weight: .semibold)).foregroundStyle(barTint).frame(width: 18)
            }
            Spacer(minLength: 0)
            Group {
                if focus {
                    PillTime(text: Self.mmss(f.onBreak ? f.breakRemaining : f.remaining), colour: f.onBreak ? Theme.timer : Theme.focus)
                } else if let t = timer {
                    PillTime(text: QuickTimer.format(t.end.timeIntervalSince(model.now)), colour: Theme.timer)
                } else if playing {
                    Bars(playing: true, tint: barTint).frame(width: 24, height: 14)
                }
            }

        }
    }

    /// How far along: the tree (green; a Pomodoro break orange), the quick timer (orange) or the song.
    private var progress: (Double, Color)? {
        let f = model.focus
        if f.running { return (f.progress, Theme.focus) }
        if f.onBreak { return (1, Theme.timer) }
        if let t = model.quickTimer {
            let total: Double = Double(max(1, t.minutes * 60))
            return (1 - t.end.timeIntervalSince(model.now) / total, Theme.timer)
        }
        if let tr = model.music.track, tr.playing, tr.duration > 0 { return (tr.position / tr.duration, barTint) }
        return nil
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

/// A short thin line under the time that fills left to right as the session (or song) goes.
struct ProgressUnderline: View {
    let progress: Double
    let colour: Color
    var body: some View {
        GeometryReader { g in
            let p: CGFloat = CGFloat(min(1, max(0, progress)))
            ZStack(alignment: .leading) {
                Capsule().fill(colour.opacity(0.22))
                Capsule().fill(colour).frame(width: max(2, g.size.width * p))
            }
            .animation(.linear(duration: 0.5), value: p)
        }
        .frame(height: 2)
        .allowsHitTesting(false)
    }
}

/// The time left in the pill: round, bold, steady digits (the same face as the panel's clock).
struct PillTime: View {
    let text: String
    let colour: Color
    var body: some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit()
            .foregroundStyle(colour)
            .lineLimit(1).fixedSize()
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
                .frame(width: 18)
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
    @ObservedObject private var audio = AudioLevels.shared
    static let speeds: [Double] = [0.42, 0.56, 0.36, 0.50, 0.44, 0.62, 0.38]
    static let rest: [Double] = [0.3, 0.55, 0.4, 0.7, 0.45, 0.6, 0.35]
    var body: some View {
        if playing && audio.live {
            // The real sound: low notes left, high notes right
            HStack(alignment: .center, spacing: 1.6) {
                ForEach(0..<7, id: \.self) { i in
                    Capsule().fill(tint).frame(width: 2)
                        .scaleEffect(x: 1, y: CGFloat(0.15 + 0.85 * Double(audio.levels[i])), anchor: .center)
                }
            }
            .animation(.linear(duration: 0.05), value: audio.levels)
        } else {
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
}
