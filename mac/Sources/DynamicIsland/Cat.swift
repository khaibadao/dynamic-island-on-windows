import SwiftUI

/// What Mây is doing (same moods as the Windows app).
enum CatMood: Equatable, CaseIterable {
    case idle, dance, focus, happy, sad, sleep, excited, curious, worried, study, stretch, yawn, still

    var caption: String {
        switch self {
        case .dance: return "Mây đang nhảy theo nhạc"
        case .focus: return "Mây đang ngồi canh cây"
        case .happy, .excited: return "Mây đang vui"
        case .sad: return "Mây buồn"
        case .sleep: return "Mây đang ngủ"
        case .curious: return "Mây tò mò"
        case .worried: return "Mây lo lắng vì sắp tới hạn"
        case .study: return "Mây đang học cùng bạn"
        case .stretch: return "Mây đang vươn vai giờ nghỉ"
        case .yawn: return "Mây buồn ngủ rồi, khuya lắm rồi đó"
        case .still, .idle: return "Mây"
        }
    }
}

/// A shape from a WPF path string ("M10,2 L5,3 C… Q… Z"), so Mây's drawing is copied from the
/// Windows app number for number. Coordinates are in a 40 × 40 space, scaled to the frame.
struct WPFPath: Shape {
    let data: String
    var space: CGFloat = 40

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / space
        return Self.parse(data).applying(CGAffineTransform(translationX: rect.minX + (rect.width - space * s) / 2,
                                                           y: rect.minY + (rect.height - space * s) / 2).scaledBy(x: s, y: s))
    }

    private static var cache: [String: Path] = [:]
    static func parse(_ d: String) -> Path {
        if let p = cache[d] { return p }
        var p = Path()
        var tokens: [String] = []
        var cur = ""
        for ch in d {
            if "MLCQZmlcqz".contains(ch) {
                if !cur.isEmpty { tokens.append(cur); cur = "" }
                tokens.append(String(ch))
            } else if ch == "," || ch == " " {
                if !cur.isEmpty { tokens.append(cur); cur = "" }
            } else { cur.append(ch) }
        }
        if !cur.isEmpty { tokens.append(cur) }
        var i = 0, cmd = "M"
        func num() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
        func pt() -> CGPoint { let x = num(); return CGPoint(x: x, y: num()) }
        while i < tokens.count {
            if Double(tokens[i]) == nil { cmd = tokens[i].uppercased(); i += 1; if cmd == "Z" { p.closeSubpath(); continue } }
            switch cmd {
            case "M": p.move(to: pt()); cmd = "L"
            case "L": p.addLine(to: pt())
            case "C": let c1 = pt(), c2 = pt(); p.addCurve(to: pt(), control1: c1, control2: c2)
            case "Q": let c = pt(); p.addQuadCurve(to: pt(), control: c)
            default: i += 1
            }
        }
        cache[d] = p
        return p
    }
}

/// An ellipse in the 40 × 40 space.
struct Oval: Shape {
    let cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 40
        let ox = rect.minX + (rect.width - 40 * s) / 2, oy = rect.minY + (rect.height - 40 * s) / 2
        return Path(ellipseIn: CGRect(x: ox + (cx - rx) * s, y: oy + (cy - ry) * s, width: rx * 2 * s, height: ry * 2 * s))
    }
}

enum Fur {
    static let fur = Theme.rgb(0xF5, 0xA6, 0x23), tail = Theme.rgb(0xF0, 0xA0, 0x30), line = Theme.rgb(0xD9, 0x82, 0x2B)
    static let cream = Theme.rgb(0xFF, 0xE7, 0xB3), paw = Theme.rgb(0xFF, 0xF1, 0xD2), pink = Theme.rgb(0xFF, 0x9F, 0xB0)
    static let nose = Theme.rgb(0xFF, 0x7F, 0x95), eye = Theme.rgb(0x2A, 0x1A, 0x10), mouth = Theme.rgb(0x8A, 0x50, 0x20)
    static let blush = Color(red: 1, green: 0x8F / 255, blue: 0xA3 / 255).opacity(0x70 / 255.0), tear = Theme.rgb(0x5A, 0xC8, 0xFA)
}

/// A 40 × 40 layer, rotated about a point given in the 40 × 40 space (WPF RotateTransform(angle, cx, cy)).
private struct Turn: ViewModifier {
    let angle: Double, cx: CGFloat, cy: CGFloat
    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(angle), anchor: UnitPoint(x: cx / 40, y: cy / 40))
    }
}
private extension View {
    func turn(_ a: Double, _ cx: CGFloat, _ cy: CGFloat) -> some View { modifier(Turn(angle: a, cx: cx, cy: cy)) }
    func show(_ on: Bool) -> some View { opacity(on ? 1 : 0) }
}

/// How each part of Mây moves at time t in a mood (the Windows animations, as formulas).
private struct Pose {
    var sway = 0.0, hop = 0.0, breathe = 1.0, tail = 0.0, headTilt = 0.0, leftEar = 0.0, rightEar = 0.0
    var eyesOpen = true, happy = false, closed = false, eyeScale = 1.0
    var tear = false, zzz = false, sweat = false, yawnMouth = 0.0, question = false, sparkles = false
    var book = false, wide = false, stretchX = 1.0, stretchY = 1.0
    var zzzY = 0.0, zzzAlpha = 0.0, sweatY = 0.0, sweatAlpha = 0.0, questionY = 0.0

    static func at(_ t: TimeInterval, _ mood: CatMood) -> Pose {
        var p = Pose()
        func sw(_ t: TimeInterval, _ a: Double, _ b: Double, _ s: Double) -> Double { AnimClock.swing(t, a, b, s) }
        func blink(every: Double) -> Double {
            let ph = t.truncatingRemainder(dividingBy: every)
            if ph >= 0.16 { return 1 }
            let k: Double = 1 - abs(ph - 0.08) / 0.08
            return 1 - 0.9 * k
        }
        func hop(_ height: Double) -> Double {           // QuadraticEase out, 240 ms each way
            let x = t.truncatingRemainder(dividingBy: 0.48) / 0.24
            let q = x <= 1 ? x : 2 - x
            return -height * (1 - (1 - q) * (1 - q))
        }
        switch mood {
        case .dance:
            p.happy = true; p.eyesOpen = false
            p.sway = sw(t, -8, 8, 0.48); p.headTilt = sw(t, 5, -5, 0.48); p.tail = sw(t, -14, 14, 0.48)
        case .happy:
            p.happy = true; p.eyesOpen = false
            p.hop = hop(5); p.tail = sw(t, -12, 12, 0.26)
        case .sad:
            p.leftEar = -22; p.rightEar = 22; p.headTilt = 7; p.tail = 30; p.tear = true
        case .sleep:
            p.closed = true; p.eyesOpen = false; p.headTilt = -6
            p.breathe = sw(t, 1, 1.035, 1.6)
            let z = t.truncatingRemainder(dividingBy: 1.8) / 1.8
            p.zzz = true; p.zzzY = 2 - 9 * z; p.zzzAlpha = 1 - z
        case .still:
            break
        case .excited:
            p.happy = true; p.eyesOpen = false
            p.hop = hop(6); p.tail = sw(t, -16, 16, 0.13); p.sparkles = true
        case .curious:
            p.leftEar = 8; p.rightEar = -8; p.eyeScale = 1.2
            p.headTilt = sw(t, 0, -10, 1.2); p.tail = sw(t, -6, 6, 1.1)
            p.question = true; p.questionY = sw(t, 0, -3, 0.6)
        case .worried:
            p.leftEar = -16; p.rightEar = 16; p.eyeScale = 1.15
            p.headTilt = sw(t, -2.5, 2.5, 0.32); p.tail = sw(t, -16, 16, 0.25)
            let d = t.truncatingRemainder(dividingBy: 1.6) / 1.6
            p.sweat = true; p.sweatY = 5 * d; p.sweatAlpha = 1 - d
        case .study:
            p.book = true; p.eyeScale = 0.65; p.headTilt = 4; p.tail = sw(t, -4, 4, 2.6)
        case .stretch:
            p.closed = true; p.eyesOpen = false; p.wide = true
            p.stretchX = sw(t, 1, 1.2, 1.5); p.stretchY = sw(t, 1, 0.84, 1.5); p.tail = sw(t, -5, 5, 3)
        case .yawn:
            p.eyeScale = 0.45; p.leftEar = -6; p.rightEar = 6
            let y = t.truncatingRemainder(dividingBy: 4.5) / 4.5
            p.yawnMouth = y < 0.55 ? 0 : y < 0.65 ? (y - 0.55) / 0.1 : y < 0.85 ? 1 : 1 - (y - 0.85) / 0.15
            p.tail = sw(t, -4, 4, 3.4)
        case .focus:
            p.tail = sw(t, -3, 3, 2.4); p.eyeScale = blink(every: 6)
        case .idle:
            p.tail = sw(t, -6, 6, 1.6); p.eyeScale = blink(every: 4)
        }
        return p
    }
}

/// Mây's head (ears, face, eyes), as in CatParts.Head on Windows.
private struct CatFace: View {
    let p: Pose
    var details = true
    /// points per unit of the 40 × 40 drawing (stroke widths are in drawing units, like on Windows)
    var k: CGFloat
    var body: some View {
        ZStack {
            Group {
                WPFPath(data: "M10.2,11.5 L10.8,2.2 L17.5,7.2 Z").fill(Fur.fur)
                WPFPath(data: "M11.8,9 L12.1,4.6 L15.3,7.2 Z").fill(Fur.pink)
            }
            .overlay(WPFPath(data: "M10.2,11.5 L10.8,2.2 L17.5,7.2 Z").stroke(Fur.line, lineWidth: 0.6 * k))
            .turn(p.leftEar, 14, 9)
            Group {
                WPFPath(data: "M29.8,11.5 L29.2,2.2 L22.5,7.2 Z").fill(Fur.fur)
                WPFPath(data: "M28.2,9 L27.9,4.6 L24.7,7.2 Z").fill(Fur.pink)
            }
            .overlay(WPFPath(data: "M29.8,11.5 L29.2,2.2 L22.5,7.2 Z").stroke(Fur.line, lineWidth: 0.6 * k))
            .turn(p.rightEar, 26, 9)

            Oval(cx: 20, cy: 15, rx: 11, ry: 9.3).fill(Fur.fur)
            Oval(cx: 20, cy: 15, rx: 11, ry: 9.3).stroke(Fur.line, lineWidth: 0.6 * k)
            if details {
                WPFPath(data: "M18.6,6.2 L18.9,9 M20,5.8 L20,9.2 M21.4,6.2 L21.1,9").stroke(Fur.line, style: StrokeStyle(lineWidth: 0.9 * k, lineCap: .round))
            }
            Oval(cx: 20, cy: 18.8, rx: 4.8, ry: 3.3).fill(Fur.cream)
            if details {
                Oval(cx: 12.8, cy: 18, rx: 1.8, ry: 1.1).fill(Fur.blush)
                Oval(cx: 27.2, cy: 18, rx: 1.8, ry: 1.1).fill(Fur.blush)
            }
            ZStack {
                Oval(cx: 15.6, cy: 14.4, rx: 1.6, ry: 2.1).fill(Fur.eye)
                Oval(cx: 24.4, cy: 14.4, rx: 1.6, ry: 2.1).fill(Fur.eye)
                if details {
                    Oval(cx: 16.1, cy: 13.6, rx: 0.5, ry: 0.5).fill(.white)
                    Oval(cx: 24.9, cy: 13.6, rx: 0.5, ry: 0.5).fill(.white)
                }
            }
            .scaleEffect(x: 1, y: p.eyeScale, anchor: UnitPoint(x: 0.5, y: 14.4 / 40))
            .show(p.eyesOpen)
            WPFPath(data: "M14,15 Q15.6,12.4 17.2,15 M22.8,15 Q24.4,12.4 26,15")
                .stroke(Fur.eye, style: StrokeStyle(lineWidth: 1.2 * k, lineCap: .round)).show(p.happy)
            WPFPath(data: "M14,14.6 Q15.6,16.2 17.2,14.6 M22.8,14.6 Q24.4,16.2 26,14.6")
                .stroke(Fur.eye, style: StrokeStyle(lineWidth: 1.1 * k, lineCap: .round)).show(p.closed)
            WPFPath(data: "M19,17.2 L21,17.2 L20,18.3 Z").fill(Fur.nose)
            if details {
                WPFPath(data: "M20,18.3 Q19,19.8 17.9,19.2 M20,18.3 Q21,19.8 22.1,19.2")
                    .stroke(Fur.mouth, style: StrokeStyle(lineWidth: 0.5 * k, lineCap: .round))
                Oval(cx: 20, cy: 20.2, rx: 1.5, ry: 1.9).fill(Theme.rgb(0x7A, 0x2F, 0x2F))
                    .scaleEffect(x: 1, y: p.yawnMouth, anchor: UnitPoint(x: 0.5, y: 18.6 / 40))
                    .show(p.yawnMouth > 0.01)
                WPFPath(data: "M30.2,8.5 Q29,11 30.2,12 Q31.4,11 30.2,8.5 Z").fill(Fur.tear)
                    .offset(y: p.sweatY).opacity(p.sweat ? p.sweatAlpha : 0)
            }
        }
    }
}

/// Mây sitting (the Windows MayCat): tail, body, paws, head, and what each mood adds —
/// dancing to music, reading a book in a Pomodoro, stretching on a break, sleeping, worrying…
struct MayCat: View {
    var mood: CatMood
    var size: CGFloat = 24
    /// a fixed moment (for pictures); normally the clock
    var at: TimeInterval? = nil

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mood == .still)) { ctx in
            let now = at ?? AnimClock.t(ctx.date)
            let p = Pose.at(now, mood)
            ZStack {
                ZStack {
                    WPFPath(data: "M29,35 C37,34 38,25 34.5,21.5")
                        .stroke(Fur.tail, style: StrokeStyle(lineWidth: 3.2 * size / 40, lineCap: .round))
                        .turn(p.tail, 29, 35)
                    ZStack {
                        WPFPath(data: "M9.5,38.5 C8,30 12,23.5 20,23.5 C28,23.5 32,30 30.5,38.5 Z").fill(Fur.fur)
                        WPFPath(data: "M9.5,38.5 C8,30 12,23.5 20,23.5 C28,23.5 32,30 30.5,38.5 Z").stroke(Fur.line, lineWidth: 0.6 * size / 40)
                        Oval(cx: 20, cy: 32.5, rx: 5.2, ry: 5.6).fill(Fur.cream)
                        ZStack {
                            Oval(cx: 15.5, cy: 38.3, rx: 3, ry: 1.8).fill(Fur.paw)
                            Oval(cx: 24.5, cy: 38.3, rx: 3, ry: 1.8).fill(Fur.paw)
                        }.show(!p.book && !p.wide)
                        ZStack {
                            Oval(cx: 7, cy: 38.4, rx: 3.4, ry: 1.7).fill(Fur.paw)
                            Oval(cx: 33, cy: 38.4, rx: 3.4, ry: 1.7).fill(Fur.paw)
                        }.show(p.wide)
                    }
                    .scaleEffect(x: p.stretchX, y: p.stretchY, anchor: UnitPoint(x: 0.5, y: 38 / 40))

                    CatFace(p: p, k: size / 40).turn(p.headTilt, 20, 22)

                    // a little open book held in both paws (Pomodoro study)
                    ZStack {
                        WPFPath(data: "M12.5,29.5 L20,31 L27.5,29.5 L27.5,37 L20,38.4 L12.5,37 Z").fill(.white)
                        WPFPath(data: "M20,31 L20,38.4 M14,31.6 L18.5,32.4 M14,33.3 L18.5,34.1 M21.5,32.4 L26,31.6 M21.5,34.1 L26,33.3")
                            .stroke(Theme.rgb(0xD0, 0xC9, 0xBE), lineWidth: 0.45 * size / 40)
                        WPFPath(data: "M13,36.6 L20,38 L20,39.2 L13,37.8 Z M27,36.6 L20,38 L20,39.2 L27,37.8 Z").fill(Theme.rgb(0x5A, 0x7B, 0xD8))
                        Oval(cx: 12.6, cy: 35, rx: 2.2, ry: 1.6).fill(Fur.paw)
                        Oval(cx: 27.4, cy: 35, rx: 2.2, ry: 1.6).fill(Fur.paw)
                    }.show(p.book)

                    // gold stars when excited
                    ForEach(0..<4, id: \.self) { i in
                        let s = [(-3.0, 4.0, 0.0), (37.0, 0.0, 0.35), (2.0, -6.0, 0.7), (40.0, 18.0, 1.05)][i]
                        let k = (now - s.2 + 14).truncatingRemainder(dividingBy: 1.4) / 1.4
                        Spark().fill(Theme.rgb(0xFF, 0xD6, 0x0A))
                            .frame(width: 5.2 * size / 40, height: 5.2 * size / 40)
                            .position(x: s.0 * size / 40, y: s.1 * size / 40)
                            .opacity(p.sparkles ? (k < 0.4 ? k / 0.4 : (1 - k) / 0.6) : 0)
                    }
                    WPFPath(data: "M26.4,17 Q25.4,19 26.4,19.8 Q27.4,19 26.4,17 Z").fill(Fur.tear).show(p.tear)
                }
                .frame(width: size, height: size)
                .scaleEffect(x: 1, y: p.breathe, anchor: .bottom)
                .rotationEffect(.degrees(p.sway), anchor: .bottom)
                .offset(y: p.hop * size / 40)

                Text("z").font(.system(size: 10 * size / 28, weight: .bold)).foregroundStyle(Theme.rgb(0xCC, 0xCC, 0xFF))
                    .offset(x: size * 0.42, y: -size * 0.45 + p.zzzY).opacity(p.zzz ? p.zzzAlpha : 0)
                Text("?").font(.system(size: 10 * size / 28, weight: .heavy)).foregroundStyle(.white)
                    .offset(x: size * 0.4, y: -size * 0.55 + p.questionY).show(p.question)
            }
            .frame(width: size, height: size)
        }
    }
}

/// The little head on the closed pill (Windows MayPeek): bobs to the music, swishes its ears,
/// blinks when idle. Lines are drawn thicker since it's tiny.
struct MayPeek: View {
    var mood: CatMood
    var size: CGFloat = 22
    var at: TimeInterval? = nil

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mood == .still)) { ctx in
            let t = at ?? AnimClock.t(ctx.date)
            let m: CatMood = mood == .excited ? .happy : (mood == .stretch || mood == .yawn) ? .sleep : mood
            let p = Pose.at(t, m == .dance || m == .happy || m == .sleep || m == .curious || m == .worried || m == .sad ? m : .idle)
            let bob: Double = {
                switch m {
                case .dance: return AnimClock.swing(t, 0, 1.2, 0.24)
                case .happy: return AnimClock.swing(t, 0, -1.5, 0.2)
                case .sad: return 1.5
                case .sleep: return 1
                case .curious: return -1
                default: return 0
                }
            }()
            CatFace(p: p, details: false, k: size / 40 * 1.5)
                .frame(width: size, height: size)
                .offset(y: bob * size / 24)
        }
    }
}

/// Mây seen from the side, walking: legs step in turn, tail swings (Windows: MayWalker, 40 × 30).
struct MayWalker: View {
    var facingRight: Bool
    var size: CGFloat = 18
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let t = AnimClock.t(ctx.date)
            let phase = Int(t / 0.15) % 2 == 0
            let a: Double = phase ? 14 : -14
            let k = size / 40
            ZStack(alignment: .topLeading) {
                WPFPath(data: "M33,14 C40,12 40,4 36,2").stroke(Fur.tail, style: StrokeStyle(lineWidth: 3 * k, lineCap: .round))
                    .rotationEffect(.degrees(AnimClock.swing(t, -10, 10, 0.3)), anchor: UnitPoint(x: 33 / 40, y: 14 / 40))
                ForEach(0..<4, id: \.self) { i in
                    let x: [CGFloat] = [12, 17, 25, 30]
                    RoundedRectangle(cornerRadius: 1.6 * k).fill(Fur.fur)
                        .overlay(RoundedRectangle(cornerRadius: 1.6 * k).stroke(Fur.line, lineWidth: 0.5 * k))
                        .frame(width: 3.2 * k, height: 8 * k)
                        .rotationEffect(.degrees(i % 2 == 0 ? a : -a), anchor: .top)
                        .offset(x: x[i] * k, y: 19 * k)
                }
                Oval(cx: 23, cy: 16, rx: 12, ry: 6.8).fill(Fur.fur)
                Oval(cx: 23, cy: 16, rx: 12, ry: 6.8).stroke(Fur.line, lineWidth: 0.5 * k)
                Oval(cx: 22, cy: 19, rx: 7, ry: 3).fill(Fur.cream)
                WPFPath(data: "M4.5,7 L5.5,0.5 L10,4.5 Z M9.5,5 L12.5,0.5 L14.5,6 Z").fill(Fur.fur)
                WPFPath(data: "M6,5.5 L6.5,2.5 L8.6,4.5 Z").fill(Fur.pink)
                Oval(cx: 10, cy: 11, rx: 7, ry: 7).fill(Fur.fur)
                Oval(cx: 10, cy: 11, rx: 7, ry: 7).stroke(Fur.line, lineWidth: 0.5 * k)
                Oval(cx: 6, cy: 13.5, rx: 3.6, ry: 2.6).fill(Fur.cream)
                Oval(cx: 8, cy: 10, rx: 1.2, ry: 1.6).fill(Fur.eye)
                WPFPath(data: "M3,12.6 L4.4,12.6 L3.7,13.5 Z").fill(Fur.nose)
            }
            .frame(width: size, height: size, alignment: .topLeading)
            .offset(y: phase ? -0.6 * k : 0)
            .scaleEffect(x: facingRight ? -1 : 1, y: 1)
            .frame(width: size, height: size * 0.75, alignment: .top)
        }
    }
}

/// Mây on her back, paws in the air, a little heart floating up (pointer close by in the panel).
struct CatBelly: View {
    var size: CGFloat = 24
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
            let p = AnimClock.t(ctx.date).truncatingRemainder(dividingBy: 1.4) / 1.4
            let k = size / 40
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    WPFPath(data: "M35,24 C42,24 42,16 38,14").stroke(Fur.tail, style: StrokeStyle(lineWidth: 3 * k, lineCap: .round))
                    Oval(cx: 22, cy: 22, rx: 13, ry: 7).fill(Fur.fur)
                    Oval(cx: 22, cy: 19.5, rx: 9, ry: 4.2).fill(Fur.cream)
                    ForEach(0..<4, id: \.self) { i in
                        let paws: [(CGFloat, CGFloat, Double)] = [(14, 8, -18), (19, 7, -6), (24, 7, 8), (29, 8.5, 20)]
                        RoundedRectangle(cornerRadius: 1.7 * k).fill(Fur.paw)
                            .frame(width: 3.4 * k, height: 9 * k)
                            .rotationEffect(.degrees(paws[i].2), anchor: UnitPoint(x: 0.5, y: 8 / 9))
                            .offset(x: paws[i].0 * k, y: paws[i].1 * k)
                    }
                    WPFPath(data: "M2,20 L1,12 L7,15.5 Z M9,15 L11.5,9.5 L13.5,16 Z").fill(Fur.fur)
                    Oval(cx: 8, cy: 21, rx: 7, ry: 7).fill(Fur.fur)
                    Oval(cx: 8, cy: 24, rx: 3.8, ry: 2.6).fill(Fur.cream)
                    WPFPath(data: "M3.6,20.5 Q5,19 6.4,20.5 M9.6,20.5 Q11,19 12.4,20.5").stroke(Fur.eye, style: StrokeStyle(lineWidth: 1 * k, lineCap: .round))
                    Oval(cx: 3.5, cy: 23.5, rx: 1.6, ry: 1).fill(Fur.blush)
                    Oval(cx: 12.5, cy: 23.5, rx: 1.6, ry: 1).fill(Fur.blush)
                }
                .offset(x: -1 * k, y: 8 * k)
                WPFPath(data: "M30,4 C30,2 32.5,1.5 33,3.5 C33.5,1.5 36,2 36,4 C36,6 33,8 33,8 C33,8 30,6 30,4 Z").fill(Color(hex: "#FF5C7A"))
                    .offset(y: (4 - 10 * p) * k).opacity(1 - p)
            }
            .frame(width: size, height: size, alignment: .topLeading)
        }
    }
}
