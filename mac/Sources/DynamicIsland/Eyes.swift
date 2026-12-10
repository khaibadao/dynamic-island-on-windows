import SwiftUI

/// A pair of eyes on the notch (one on each side of it), with expressions — blink, look around,
/// happy, wink, surprised, love, sleepy, angry, sad, suspicious, dizzy — or following the pointer.
/// White rounded blocks cut into shapes by black lids, like the Cozmo robot. Port of the Windows
/// NotchEyes, keyframes number for number.
struct EyeState: Equatable {
    var lx = 0.0, ly = 0.0, sx = 1.0, sy = 1.0, top = 0.0, bot = 0.0, tilt = 0.0
    var happy = false, heart = false, hs = 1.0, cross = false
}

private func closed(_ sx: Double = 1.12) -> EyeState { EyeState(sx: sx, sy: 0.85, top: 1) }
private let N = EyeState()
private let Arc = EyeState(bot: 0.58, happy: true)
private func with(_ e: EyeState, _ f: (inout EyeState) -> Void) -> EyeState { var c = e; f(&c); return c }

enum EyeEase { case inOut, out, back, linear }

struct EyeKey {
    let t: Double; let l: EyeState; var r: EyeState? = nil; var e: EyeEase = .inOut; var rot = 0.0; var ly = 0.0
}

struct EyeExpression {
    let name: String
    let keys: [EyeKey]
    var bob = false, zzz = false, sweat = false, tremble = false
}

enum EyeBook {
    static let idle = ["blink", "look", "happy", "wink", "surprise", "suspicious", "angry"]
    static let all: [String: EyeExpression] = {
        var d: [String: EyeExpression] = [:]
        d["blink"] = EyeExpression(name: "Chớp mắt", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.7, l: EyeState(lx: -2.5)), EyeKey(t: 1.3, l: EyeState(lx: -2.5)),
            EyeKey(t: 1.38, l: with(closed()) { $0.lx = -2 }, e: .linear), EyeKey(t: 1.5, l: EyeState(lx: -1.5), e: .out),
            EyeKey(t: 2.3, l: EyeState(lx: 2.5)), EyeKey(t: 3.1, l: EyeState(lx: 2.5)),
            EyeKey(t: 3.18, l: with(closed()) { $0.lx = 2 }, e: .linear), EyeKey(t: 3.3, l: EyeState(lx: 2)),
            EyeKey(t: 3.42, l: with(closed()) { $0.lx = 2 }, e: .linear),
            EyeKey(t: 3.56, l: EyeState(lx: 2), e: .out), EyeKey(t: 4.4, l: N), EyeKey(t: 5.5, l: N)])
        d["look"] = EyeExpression(name: "Liếc trái, liếc phải", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.55, l: EyeState(lx: -4.5, ly: 0.4, sx: 0.88), e: .back), EyeKey(t: 1.6, l: EyeState(lx: -4.5, ly: 0.4, sx: 0.88)),
            EyeKey(t: 1.72, l: EyeState(lx: -1, sy: 0.85, top: 1), e: .linear), EyeKey(t: 1.95, l: EyeState(lx: 4.5, ly: 0.4, sx: 0.88), e: .back),
            EyeKey(t: 3.0, l: EyeState(lx: 4.5, ly: 0.4, sx: 0.88)), EyeKey(t: 3.5, l: EyeState(lx: 2.5, ly: -1.8, sy: 0.95)),
            EyeKey(t: 4.3, l: EyeState(lx: 2.5, ly: -1.8, sy: 0.95)), EyeKey(t: 4.9, l: N), EyeKey(t: 5.5, l: N)])
        d["happy"] = EyeExpression(name: "Vui", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.12, l: EyeState(sx: 1.1, sy: 0.8), e: .out), EyeKey(t: 0.45, l: with(Arc) { $0.ly = -1 }, e: .back),
            EyeKey(t: 2.4, l: with(Arc) { $0.ly = -1 }), EyeKey(t: 2.6, l: with(Arc) { $0.bot = 0.7; $0.ly = -1.5 }),
            EyeKey(t: 2.9, l: with(Arc) { $0.ly = -1 }, e: .back), EyeKey(t: 4.6, l: with(Arc) { $0.ly = -1 }), EyeKey(t: 5.1, l: N), EyeKey(t: 5.5, l: N)], bob: true)
        let arc62 = with(Arc) { $0.bot = 0.62; $0.sx = 1.08 }
        d["wink"] = EyeExpression(name: "Nháy mắt", keys: [
            EyeKey(t: 0, l: N, r: N), EyeKey(t: 0.5, l: EyeState(top: 0.12), r: EyeState(top: 0.12)),
            EyeKey(t: 0.75, l: EyeState(sy: 1.05, top: 0.18), r: EyeState(sx: 1.1, sy: 0.75), e: .out, rot: -7, ly: -0.5),
            EyeKey(t: 0.95, l: EyeState(sy: 1.05, top: 0.18), r: arc62, e: .back, rot: -8, ly: -0.5),
            EyeKey(t: 2.1, l: EyeState(sy: 1.05, top: 0.18), r: arc62, rot: -8, ly: -0.5),
            EyeKey(t: 2.4, l: N, r: N, e: .back),
            EyeKey(t: 3.3, l: N, r: N), EyeKey(t: 3.45, l: N, r: with(Arc) { $0.bot = 0.62 }, e: .out, rot: -4),
            EyeKey(t: 3.9, l: N, r: with(Arc) { $0.bot = 0.62 }, rot: -4), EyeKey(t: 4.15, l: N, r: N, e: .back), EyeKey(t: 5.5, l: N, r: N)])
        d["surprise"] = EyeExpression(name: "Ngạc nhiên", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.18, l: EyeState(ly: 1, sx: 1.15, sy: 0.7), e: .out),
            EyeKey(t: 0.5, l: EyeState(ly: -1.2, sx: 1.32, sy: 1.4), e: .back),
            EyeKey(t: 1.8, l: EyeState(ly: -1.2, sx: 1.3, sy: 1.38)),
            EyeKey(t: 1.88, l: EyeState(ly: -1, sx: 1.35, sy: 0.15, top: 1), e: .linear), EyeKey(t: 2.0, l: EyeState(ly: -1.2, sx: 1.3, sy: 1.38), e: .out),
            EyeKey(t: 2.3, l: EyeState(lx: -1.5, ly: -1.2, sx: 1.3, sy: 1.38)), EyeKey(t: 2.7, l: EyeState(lx: 1.5, ly: -1.2, sx: 1.3, sy: 1.38)),
            EyeKey(t: 3.2, l: EyeState(ly: -1, sx: 1.25, sy: 1.3)), EyeKey(t: 4.6, l: EyeState(sx: 1.05, sy: 1.05)), EyeKey(t: 5.5, l: N)], tremble: true)
        func h(_ s: Double) -> EyeState { EyeState(heart: true, hs: s) }
        d["love"] = EyeExpression(name: "Mắt trái tim", keys: [
            EyeKey(t: 0, l: h(0.2)), EyeKey(t: 0.4, l: h(1.1), e: .back), EyeKey(t: 0.8, l: h(0.9)), EyeKey(t: 1.0, l: h(1.15), e: .out),
            EyeKey(t: 1.4, l: h(0.9)), EyeKey(t: 1.6, l: h(1.15), e: .out), EyeKey(t: 2.2, l: h(0.9)), EyeKey(t: 2.4, l: h(1.15), e: .out),
            EyeKey(t: 3.0, l: h(0.9)), EyeKey(t: 3.2, l: h(1.15), e: .out), EyeKey(t: 4.6, l: h(1)), EyeKey(t: 5.2, l: h(0.2)), EyeKey(t: 5.5, l: N)], bob: true)
        d["sleepy"] = EyeExpression(name: "Buồn ngủ", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.8, l: EyeState(ly: 1, top: 0.55)), EyeKey(t: 1.6, l: EyeState(ly: 1.5, top: 0.72)),
            EyeKey(t: 2.3, l: EyeState(ly: 2, sx: 1.08, top: 1)), EyeKey(t: 3.2, l: EyeState(ly: 2.2, sx: 1.08, top: 1)),
            EyeKey(t: 3.35, l: EyeState(ly: -0.5, sy: 1.1, top: 0.1), e: .out),
            EyeKey(t: 3.9, l: EyeState(ly: 0.5, top: 0.35)), EyeKey(t: 4.8, l: EyeState(ly: 1.5, top: 0.75)), EyeKey(t: 5.5, l: N)], zzz: true)
        d["angry"] = EyeExpression(name: "Hờn dỗi", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.4, l: EyeState(sy: 0.92, top: 0.4, tilt: 20), e: .back),
            EyeKey(t: 1.4, l: EyeState(sy: 0.92, top: 0.4, tilt: 20)), EyeKey(t: 1.5, l: EyeState(lx: -0.8, sy: 0.92, top: 0.42, tilt: 22), e: .linear),
            EyeKey(t: 1.6, l: EyeState(lx: 0.8, sy: 0.92, top: 0.42, tilt: 22), e: .linear), EyeKey(t: 1.7, l: EyeState(lx: -0.8, sy: 0.92, top: 0.42, tilt: 22), e: .linear),
            EyeKey(t: 1.8, l: EyeState(sy: 0.92, top: 0.42, tilt: 22), e: .linear),
            EyeKey(t: 2.6, l: EyeState(lx: -3, sy: 0.92, top: 0.4, tilt: 20)), EyeKey(t: 4.0, l: EyeState(lx: -3, sy: 0.92, top: 0.4, tilt: 20)),
            EyeKey(t: 4.9, l: N), EyeKey(t: 5.5, l: N)])
        d["sad"] = EyeExpression(name: "Buồn", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.7, l: EyeState(ly: 1.2, sy: 0.92, top: 0.34, tilt: -18)),
            EyeKey(t: 2.0, l: EyeState(lx: -1, ly: 1.8, sy: 0.9, top: 0.36, tilt: -18)),
            EyeKey(t: 2.4, l: EyeState(ly: 2, sy: 0.9, top: 1, tilt: -18)), EyeKey(t: 2.9, l: EyeState(ly: 1.8, sy: 0.9, top: 0.36, tilt: -18)),
            EyeKey(t: 4.5, l: EyeState(lx: 1, ly: 1.5, sy: 0.92, top: 0.34, tilt: -18)), EyeKey(t: 5.2, l: N), EyeKey(t: 5.5, l: N)])
        d["suspicious"] = EyeExpression(name: "Nghi ngờ", keys: [
            EyeKey(t: 0, l: N, r: N), EyeKey(t: 0.5, l: EyeState(lx: 3, top: 0.5, bot: 0.15), r: EyeState(lx: 3, top: 0.12), e: .back),
            EyeKey(t: 1.6, l: EyeState(lx: 3, top: 0.5, bot: 0.15), r: EyeState(lx: 3, top: 0.12)),
            EyeKey(t: 2.6, l: EyeState(lx: -3, top: 0.5, bot: 0.15), r: EyeState(lx: -3, top: 0.12)),
            EyeKey(t: 3.6, l: EyeState(lx: -3, top: 0.5, bot: 0.15), r: EyeState(lx: -3, top: 0.12)),
            EyeKey(t: 4.2, l: EyeState(lx: 3.5, top: 0.5, bot: 0.15), r: EyeState(lx: 3.5, top: 0.12), e: .out),
            EyeKey(t: 4.9, l: N, r: N), EyeKey(t: 5.5, l: N, r: N)])
        let x = EyeState(cross: true)
        d["dizzy"] = EyeExpression(name: "Chóng mặt", keys: [
            EyeKey(t: 0, l: N), EyeKey(t: 0.3, l: x, e: .out, rot: 8), EyeKey(t: 1.2, l: x, rot: -8),
            EyeKey(t: 2.1, l: x, rot: 8), EyeKey(t: 3.0, l: x, rot: -8), EyeKey(t: 3.9, l: x, rot: 6),
            EyeKey(t: 4.7, l: x, rot: 0), EyeKey(t: 5.1, l: N), EyeKey(t: 5.5, l: N)], sweat: true)
        return d
    }()

    static func apply(_ e: EyeEase, _ t: Double) -> Double {
        switch e {
        case .linear: return t
        case .out: return 1 - (1 - t) * (1 - t)
        case .back: return 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2)
        case .inOut: return t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
        }
    }
    static func lerp(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
    static func mix(_ a: EyeState, _ b: EyeState, _ k: Double) -> EyeState {
        EyeState(lx: lerp(a.lx, b.lx, k), ly: lerp(a.ly, b.ly, k), sx: lerp(a.sx, b.sx, k), sy: lerp(a.sy, b.sy, k),
                 top: lerp(a.top, b.top, k), bot: lerp(a.bot, b.bot, k), tilt: lerp(a.tilt, b.tilt, k),
                 happy: a.happy || b.happy, heart: k < 0.5 ? a.heart : b.heart, hs: lerp(a.hs, b.hs, k), cross: k < 0.5 ? a.cross : b.cross)
    }

    /// Left eye, right eye, head tilt and lift at time t of an expression.
    static func sample(_ ex: EyeExpression, _ t: Double) -> (EyeState, EyeState, Double, Double) {
        let keys = ex.keys
        var i = 0
        while i < keys.count - 2 && t > keys[i + 1].t { i += 1 }
        let a = keys[i], b = keys[min(i + 1, keys.count - 1)]
        let span = max(1e-6, b.t - a.t)
        let k = apply(b.e, min(1, max(0, (t - a.t) / span)))
        return (mix(a.l, b.l, k), mix(a.r ?? a.l, b.r ?? b.l, k), lerp(a.rot, b.rot, k), lerp(a.ly, b.ly, k))
    }
}

/// What the eyes are doing right now (the model drives it; the view draws it).
final class EyesState: ObservableObject {
    @Published var expression: String?
    @Published var started = Date()
    @Published var following = false
    @Published var look = CGPoint.zero          // −1…1 where the pointer is
    @Published var drowsy = false
    @Published var squint = false
    var visible: Bool { expression != nil || following }

    /// Idle faces give way to following the pointer; reactions play to the end.
    var interruptible = false

    func play(_ name: String, interruptible: Bool = false) {
        guard EyeBook.all[name] != nil else { return }
        self.interruptible = interruptible
        following = false
        expression = name
        started = Date()
        let id = started
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.5) { [weak self] in
            if self?.started == id { self?.expression = nil }
        }
    }
    func stop() { expression = nil; following = false }
}

/// One eye (drawn in a 24 pt tall face, scaled), as on Windows: rounded white block, black lids.
struct EyeView: View {
    let e: EyeState
    let left: Bool
    let height: CGFloat

    var body: some View {
        let k = height / 24
        let baseW = height * 0.42, baseH = height * 0.56
        ZStack {
            if e.heart {
                HeartShape().fill(Color(hex: "#FF5C7A")).frame(width: baseH * 0.075 * e.hs * 22, height: baseH * 0.075 * e.hs * 16)
            } else if e.cross {
                CrossShape().stroke(Color(hex: "#F2F2F2"), style: StrokeStyle(lineWidth: baseW * 0.26, lineCap: .round))
                    .frame(width: baseW * 0.84, height: baseW * 0.84)
            } else {
                let w = baseW * e.sx, h = baseH * e.sy
                ZStack {
                    RoundedRectangle(cornerRadius: min(baseW * 0.36, h / 2)).fill(Color(hex: "#F2F2F2")).frame(width: w, height: h)
                    if e.top > 0 {
                        Rectangle().fill(.black).frame(width: w * 3, height: h * 2)
                            .offset(y: -h / 2 + h * min(1, e.top) - h)
                            .rotationEffect(.degrees(e.tilt * (left ? 1 : -1)), anchor: UnitPoint(x: 0.5, y: 1))
                    }
                    if e.bot > 0 {
                        if e.happy {
                            Ellipse().fill(.black).frame(width: w * 1.6, height: h * 1.24).offset(y: h / 2 + h * 0.45 - h * e.bot)
                        } else {
                            Rectangle().fill(.black).frame(width: w * 3, height: h * 2).offset(y: h / 2 - h * e.bot + h)
                        }
                    }
                }
                .frame(width: w + 2, height: h + 2)
                .clipped()
            }
        }
        .offset(x: e.lx * k, y: e.ly * k)
        .frame(width: height * 0.9, height: height)
    }
}

struct HeartShape: Shape {
    func path(in r: CGRect) -> Path {
        // M0,6 C-11,-1 -7,-10 0,-4 C7,-10 11,-1 0,6 Z  (in an 22 × 16 box centred on 0,−2)
        let sx = r.width / 22, sy = r.height / 16, ox = r.midX, oy = r.midY + 2 * sy
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + x * sx, y: oy + y * sy) }
        var path = Path()
        path.move(to: p(0, 6))
        path.addCurve(to: p(0, -4), control1: p(-11, -1), control2: p(-7, -10))
        path.addCurve(to: p(0, 6), control1: p(7, -10), control2: p(11, -1))
        path.closeSubpath()
        return path
    }
}

struct CrossShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        return p
    }
}

/// The eyes on both sides of the notch: the left one on the left wing, the right one on the right.
struct NotchEyesView: View {
    @ObservedObject var eyes: EyesState
    let height: CGFloat
    let left: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !eyes.visible)) { ctx in
            let now = ctx.date
            let (l, r, rot, ly) = state(now)
            let e = left ? l : r
            let k = height / 24
            ZStack {
                EyeView(e: e, left: left, height: height)
                if let name = eyes.expression, let ex = EyeBook.all[name] {
                    let el = now.timeIntervalSince(eyes.started)
                    if ex.zzz && !left && el > 1.6 && el < 3.3 {
                        let p = ((el - 1.6) / 0.85).truncatingRemainder(dividingBy: 1)
                        Text("z").font(.system(size: height * 0.3, weight: .semibold)).foregroundStyle(Color(hex: "#CFD8FF"))
                            .offset(x: height * 0.45, y: -height * 0.35 - p * height * 0.2).opacity(1 - p)
                    }
                    if ex.sweat && !left {
                        Text("💧").font(.system(size: height * 0.28)).offset(x: height * 0.45, y: -height * 0.32)
                    }
                }
            }
            .rotationEffect(.degrees(rot))
            .offset(y: ly * k)
            .opacity(eyes.visible ? 1 : 0)
        }
        .animation(.easeOut(duration: 0.3), value: eyes.visible)
    }

    private func state(_ now: Date) -> (EyeState, EyeState, Double, Double) {
        let breathe = 1 + sin(now.timeIntervalSinceReferenceDate * 2.1) * 0.025
        if let name = eyes.expression, let ex = EyeBook.all[name] {
            let el = now.timeIntervalSince(eyes.started)
            var (l, r, rot, ly) = EyeBook.sample(ex, el)
            if ex.bob { ly += sin(el * .pi * 3.2) * 24 * 0.035 }
            if ex.tremble && el > 0.5 && el < 1.8 { l.lx += sin(el * 90) * 0.25; r.lx += sin(el * 90) * 0.25 }
            l.sy *= breathe; r.sy *= breathe
            return (l, r, rot, ly)
        }
        // Following the pointer: shift and squeeze a little towards it, blink now and then
        let t = now.timeIntervalSinceReferenceDate
        let since = t.truncatingRemainder(dividingBy: 4.3)
        let blink: Double = since < 0.07 ? since / 0.07 : since < 0.2 ? 1 - (since - 0.07) / 0.13 : 0
        let f = EyeState(lx: eyes.look.x * 4.5, ly: eyes.look.y * 2, sx: (1 - abs(eyes.look.x) * 0.1) * (1 + blink * 0.1),
                         sy: (1 - blink * 0.12) * breathe, top: max(eyes.drowsy ? 0.58 : 0, blink), bot: eyes.squint ? 0.58 : 0, happy: eyes.squint)
        return (f, f, 0, 0)
    }
}
