import SwiftUI

/// The Windows version's colours and pieces, so both look like one app.
enum Theme {
    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }

    static let music = rgb(0xFF, 0x5C, 0x7A)
    static let focus = rgb(0x34, 0xC7, 0x59)
    static let clipboard = rgb(0x4D, 0xA3, 0xFF)
    static let deadlines = rgb(0xB3, 0x8C, 0xFF)
    static let schedule = rgb(0x34, 0xC7, 0xC7)
    static let timer = rgb(0xFF, 0x9F, 0x0A)
    static let danger = rgb(0xFF, 0x5C, 0x5C)

    static let text = Color.white
    static let dim = Color.white.opacity(0.6)
    static let faint = Color.white.opacity(0.38)
    static let card = Color.white.opacity(0.07)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .default) }
    static func digits(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .rounded).monospacedDigit() }
}

// ── Small parts used by every tab ────────────────────────────────────

/// A row of choices in a dark rounded track (the "Tự do | Pomodoro" switch of the Windows app).
struct Segments<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    var tint: Color = .white

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.0) { value, label in
                Text(label)
                    .font(Theme.font(11.5, .semibold))
                    .foregroundStyle(value == selection ? Color.white : Theme.dim)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(value == selection ? Color.white.opacity(0.16) : .clear))
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { selection = value } }
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
    }
}

/// A pill button.
struct PillButton: View {
    let title: String
    var fill: Color = .white
    var ink: Color = .black
    let action: () -> Void
    var body: some View {
        Text(title).font(Theme.font(12, .semibold)).foregroundStyle(ink)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Capsule().fill(fill))
            .contentShape(Capsule())
            .onTapGesture(perform: action)
    }
}

/// The iOS-style switch, drawn (AppKit's toggle can't be styled or pictured).
struct Switch: View {
    @Binding var on: Bool
    var tint: Color = Theme.focus
    var body: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            Capsule().fill(on ? tint : Color.white.opacity(0.22)).frame(width: 36, height: 21)
            Circle().fill(.white).frame(width: 17, height: 17).padding(2).softShadow(0.3, radius: 1, y: 0.5)
        }
        .onTapGesture { withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { on.toggle() } }
    }
}

/// A thin slider drawn in SwiftUI (so it looks the same everywhere and can be pictured).
struct ThinSlider: View {
    @Binding var value: Double          // 0…1
    var tint: Color = .white
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22)).frame(height: 4)
                Capsule().fill(tint).frame(width: max(4, w * value), height: 4)
                Circle().fill(.white).frame(width: 12, height: 12).offset(x: max(0, min(w - 12, w * value - 6)))
            }
            .frame(height: g.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in value = min(1, max(0, v.location.x / w)) })
        }
        .frame(height: 14)
    }
}

/// A shape from a path-building closure. Used instead of Canvas, which needs a graphics
/// chip to draw off-screen (GitHub's build Macs don't have one, and they take the pictures).
struct Drawn: Shape {
    let make: (CGRect) -> Path
    func path(in rect: CGRect) -> Path { make(rect) }
}

/// The wavy seek bar of the Windows app: a gentle wave up to where the song is, flat after.
struct WavySeekBar: View {
    var progress: Double
    var playing: Bool
    var tint: Color = .white

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !playing)) { ctx in
            let phase = ctx.date.timeIntervalSinceReferenceDate * 4
            let p = CGFloat(min(1, max(0, progress)))
            ZStack {
                Drawn { r in
                    var rest = Path()
                    rest.move(to: CGPoint(x: r.width * p + 4, y: r.midY))
                    rest.addLine(to: CGPoint(x: r.width, y: r.midY))
                    return rest
                }
                .stroke(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                Drawn { r in
                    var wave = Path()
                    let x = r.width * p
                    wave.move(to: CGPoint(x: 0, y: r.midY + 2.6 * sin(-phase)))
                    var px: CGFloat = 1
                    while px <= x {
                        wave.addLine(to: CGPoint(x: px, y: r.midY + 2.6 * sin(px / 4.2 - phase)))
                        px += 1
                    }
                    return wave
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                Drawn { r in Path(ellipseIn: CGRect(x: r.width * p - 5, y: r.midY - 5, width: 10, height: 10)) }
                    .fill(Color.white)
            }
        }
        .frame(height: 14)
    }
}

/// Mây's head, drawn from the same shapes as on Windows (40 × 40 units).
struct CatHead: View {
    var happy = false

    private static let fur = Theme.rgb(0xF5, 0xA6, 0x23), line = Theme.rgb(0xD9, 0x82, 0x2B), pink = Theme.rgb(0xFF, 0x9F, 0xB0)
    private static let cream = Theme.rgb(0xFF, 0xE7, 0xB3), eye = Theme.rgb(0x2A, 0x1A, 0x10)

    /// A path in the 40 × 40 drawing, scaled to the view.
    private func unit(_ build: @escaping () -> Path) -> Drawn {
        Drawn { r in
            let s = min(r.width, r.height) / 40
            return build().applying(CGAffineTransform(translationX: (r.width - 40 * s) / 2, y: (r.height - 40 * s) / 2).scaledBy(x: s, y: s))
        }
    }
    private static func poly(_ pts: [(CGFloat, CGFloat)]) -> Path {
        var p = Path(); p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
        pts.dropFirst().forEach { p.addLine(to: CGPoint(x: $0.0, y: $0.1)) }
        p.closeSubpath(); return p
    }
    private static func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    var body: some View {
        let ears = unit { var p = Self.poly([(10.2, 11.5), (10.8, 2.2), (17.5, 7.2)]); p.addPath(Self.poly([(29.8, 11.5), (29.2, 2.2), (22.5, 7.2)])); return p }
        let head = unit { Self.oval(20, 15, 11, 9.3) }
        ZStack {
            ears.fill(Self.fur)
            ears.stroke(Self.line, lineWidth: 0.6)
            unit { var p = Self.poly([(11.8, 9), (12.1, 4.6), (15.3, 7.2)]); p.addPath(Self.poly([(28.2, 9), (27.9, 4.6), (24.7, 7.2)])); return p }.fill(Self.pink)
            head.fill(Self.fur)
            head.stroke(Self.line, lineWidth: 0.6)
            unit { Self.oval(20, 18.8, 4.8, 3.3) }.fill(Self.cream)
            unit { var p = Self.oval(12.8, 18, 1.8, 1.1); p.addPath(Self.oval(27.2, 18, 1.8, 1.1)); return p }.fill(Self.pink.opacity(0.5))
            if happy {
                unit {
                    var e = Path()
                    e.move(to: CGPoint(x: 14, y: 15)); e.addQuadCurve(to: CGPoint(x: 17.2, y: 15), control: CGPoint(x: 15.6, y: 12.4))
                    e.move(to: CGPoint(x: 22.8, y: 15)); e.addQuadCurve(to: CGPoint(x: 26, y: 15), control: CGPoint(x: 24.4, y: 12.4))
                    return e
                }
                .stroke(Self.eye, style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            } else {
                unit { var p = Self.oval(15.6, 14.4, 1.6, 2.1); p.addPath(Self.oval(24.4, 14.4, 1.6, 2.1)); return p }.fill(Self.eye)
                unit { var p = Self.oval(16.1, 13.6, 0.5, 0.5); p.addPath(Self.oval(24.9, 13.6, 0.5, 0.5)); return p }.fill(Color.white)
            }
            unit { Self.poly([(19, 17.2), (21, 17.2), (20, 18.3)]) }.fill(Theme.rgb(0xFF, 0x7F, 0x95))
        }
    }
}

extension Theme {
    /// Set when drawing pictures on a Mac without a graphics chip, where shadows can't be drawn.
    static var noGPU = false
}

extension View {
    @ViewBuilder func softShadow(_ opacity: Double, radius: CGFloat, y: CGFloat) -> some View {
        if Theme.noGPU { self } else { shadow(color: .black.opacity(opacity), radius: radius, y: y) }
    }
}

/// Vietnamese date and time text, 24-hour, like the Windows app.
enum VN {
    static let locale = Locale(identifier: "vi_VN")
    private static func make(_ f: String) -> DateFormatter {
        let d = DateFormatter(); d.locale = locale; d.dateFormat = f; return d
    }
    static let time = make("HH:mm")
    static let day: DateFormatter = {
        let d = make("HH:mm · EEEE dd/MM")
        return d
    }()
}
