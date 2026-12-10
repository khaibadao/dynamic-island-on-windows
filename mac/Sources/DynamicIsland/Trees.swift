import SwiftUI

/// The kinds of tree you can plant, their names and unlock goals (Windows: TreeKind / TreeCatalog).
enum TreeKind: String, CaseIterable, Codable {
    case Oak, Pine, Cherry, Cactus, Orange, Bamboo, Maple, Willow, Wisteria, Firefly, Crystal, Bonsai

    var name: String {
        switch self {
        case .Oak: return "Sồi xanh"; case .Pine: return "Thông tuyết"; case .Cherry: return "Anh đào"
        case .Cactus: return "Xương rồng nở hoa"; case .Orange: return "Cam vàng"; case .Bamboo: return "Trúc xanh"
        case .Maple: return "Phong đỏ"; case .Willow: return "Liễu rủ"; case .Wisteria: return "Tử đằng"
        case .Firefly: return "Cây đom đóm"; case .Crystal: return "Cây pha lê"; case .Bonsai: return "Bonsai cổ thụ"
        }
    }
    /// Hours of finished focus needed to use it.
    var unlockHours: Int {
        switch self {
        case .Oak, .Pine, .Cherry: return 0
        case .Cactus: return 4; case .Orange: return 10; case .Bamboo: return 20; case .Maple: return 30
        case .Willow: return 50; case .Wisteria: return 80; case .Firefly: return 120; case .Crystal: return 180; case .Bonsai: return 240
        }
    }
    static func parse(_ s: String?) -> TreeKind { allCases.first { $0.rawValue.lowercased() == s?.lowercased() } ?? .Oak }
}

// ═══════════════ A small drawing model, so the Windows trees can be copied as they are ═══════════════

/// How a shape is painted, mapped to the shape's own bounds like WPF brushes.
enum Paint {
    case solid(String)
    case linear([(Double, String)], vertical: Bool)       // top→bottom or left→right
    case radial([(Double, String)], origin: UnitPoint = .center, radius: Double = 0.5)
    case glow([(Double, Color)])                         // radial with alpha stops
}

/// One drawn part of a tree (in the tree's 100 × 110 space), or a group that moves together.
indirect enum Part {
    case shape(Path, fill: Paint?, stroke: Paint? = nil, width: CGFloat = 0, opacity: Double = 1, dash: [CGFloat]? = nil)
    case group([Part])
    /// Rocks gently around (cx, cy): ±angle over `seconds` there and back.
    case sway([Part], cx: CGFloat, cy: CGFloat, angle: Double, seconds: Double, delay: Double)
    /// Opacity going between a and b (fireflies, twinkles).
    case blink(Part, from: Double, to: Double, half: Double, delay: Double, still: Double)
    /// A petal / leaf / snowflake drifting down and spinning (5 s loop).
    case falling(Path, colour: String, x: CGFloat, y: CGFloat, dx: CGFloat, delay: Double)
}

/// .NET's System.Random(seed) (the classic subtractive generator), so falling petals start where they do on Windows.
struct DotNetRandom {
    private var seeds = [Int](repeating: 0, count: 56)
    private var inext = 0, inextp = 21
    init(_ seed: Int) {
        let MBIG = Int(Int32.max), MSEED = 161803398
        var mj = MSEED - abs(seed), mk = 1
        seeds[55] = mj
        for i in 1..<55 {
            let ii = (21 * i) % 55
            seeds[ii] = mk
            mk = mj - mk
            if mk < 0 { mk += MBIG }
            mj = seeds[ii]
        }
        for _ in 1..<5 {
            for i in 1..<56 {
                seeds[i] -= seeds[1 + (i + 30) % 55]
                if seeds[i] < 0 { seeds[i] += MBIG }
            }
        }
    }
    mutating func nextDouble() -> Double {
        let MBIG = Int(Int32.max)
        var a = inext + 1; if a >= 56 { a = 1 }
        var b = inextp + 1; if b >= 56 { b = 1 }
        var r = seeds[a] - seeds[b]
        if r == MBIG { r -= 1 }
        if r < 0 { r += MBIG }
        seeds[a] = r; inext = a; inextp = b
        return Double(r) * (1.0 / Double(MBIG))
    }
}

/// The Windows trees' own little seeded sequence (Park–Miller).
struct Seeded {
    private var s: Int64
    init(_ seed: Int64) { s = seed }
    mutating func next() -> Double { s = (s * 16807) % 2147483647; return Double(s) / 2147483647.0 }
}

/// WPF path data with relative commands too (m l c q z), for the tree drawings.
enum PathData {
    static func parse(_ d: String) -> Path {
        var tokens: [String] = []
        var cur = ""
        func push() { if !cur.isEmpty { tokens.append(cur); cur = "" } }
        for ch in d {
            if "MLCQZmlcqz".contains(ch) { push(); tokens.append(String(ch)) }
            else if ch == "," || ch == " " { push() }
            else if ch == "-" { push(); cur = "-" }
            else if ch == ".", cur.contains(".") { push(); cur = "." }
            else { cur.append(ch) }
        }
        push()
        var p = Path()
        var i = 0, cmd = "M"
        var pt = CGPoint.zero, start = CGPoint.zero
        func num() -> CGFloat { defer { i += 1 }; return CGFloat(Double(tokens[i]) ?? 0) }
        func point(_ rel: Bool) -> CGPoint { let x = num(), y = num(); return rel ? CGPoint(x: pt.x + x, y: pt.y + y) : CGPoint(x: x, y: y) }
        while i < tokens.count {
            if Double(tokens[i]) == nil {
                cmd = tokens[i]; i += 1
                if cmd == "Z" || cmd == "z" { p.closeSubpath(); pt = start; continue }
            }
            let rel = cmd == cmd.lowercased()
            switch cmd.uppercased() {
            case "M": pt = point(rel); start = pt; p.move(to: pt); cmd = rel ? "l" : "L"
            case "L": pt = point(rel); p.addLine(to: pt)
            case "C": let base = pt; let c1 = point(rel); pt = base; let c2 = point(rel); pt = base; let e = point(rel)
                      p.addCurve(to: e, control1: c1, control2: c2); pt = e
            case "Q": let base = pt; let c = point(rel); pt = base; let e = point(rel); p.addQuadCurve(to: e, control: c); pt = e
            default: i += 1
            }
        }
        return p
    }
}

/// Builds one tree, as on Windows (TreeShape.Draw), into parts.
struct TreeArt {
    let kind: TreeKind
    let animated: Bool
    private var rng = DotNetRandom(7)
    init(kind: TreeKind, animated: Bool) { self.kind = kind; self.animated = animated }

    static func F(_ v: Double) -> String { String(format: "%.2f", v) }
    static func P(_ d: String, _ fill: Paint?, _ stroke: Paint? = nil, _ w: CGFloat = 0, opacity: Double = 1) -> Part {
        .shape(PathData.parse(d), fill: fill, stroke: stroke, width: w, opacity: opacity)
    }
    static func E(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ fill: Paint, _ opacity: Double = 1) -> Part {
        .shape(Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)), fill: fill, opacity: opacity)
    }
    static func Rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ fill: Paint) -> Part {
        .shape(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), fill: fill)
    }
    static func hex(_ s: String) -> Paint { .solid(s) }
    static func linear(_ c: String...) -> Paint { .linear(c.enumerated().map { (Double($0.offset) / Double(c.count - 1), $0.element) }, vertical: true) }
    static func across(_ c: String...) -> Paint { .linear(c.enumerated().map { (Double($0.offset) / Double(c.count - 1), $0.element) }, vertical: false) }
    static func lit(_ stops: (Double, String)...) -> Paint { .radial(stops.map { ($0.0, $0.1) }, origin: UnitPoint(x: 0.3, y: 0.28), radius: 0.75) }

    func sway(_ parts: [Part], cx: CGFloat = 50, cy: CGFloat = 100, angle: Double = 1.6, seconds: Double = 4.5, delay: Double = 0) -> Part {
        .sway(parts, cx: cx, cy: cy, angle: angle, seconds: seconds, delay: delay)
    }

    static func soil() -> Part { .group([E(50, 101, 30, 5.5, hex("#4A3322")), E(50, 99.5, 27, 4, hex("#5C8A3A"))]) }

    static func groundShadow(_ w: Double) -> Part {
        E(50, 100, w, 5, .glow([(0, Color.black.opacity(0x73 / 255.0)), (1, Color.black.opacity(0))]))
    }

    func sprout() -> Part {
        let green = Self.linear("#9BE27A", "#3E9A48")
        return sway([Self.P("M50,100 C50,94 50,90 50,86", nil, Self.hex("#5E8A3A"), 2.4),
                     Self.P("M50,88 C44,86 40,82 41,78 C46,78 50,82 50,88 Z", green),
                     Self.P("M50,86 C56,84 60,79 59,75 C54,75 50,79 50,86 Z", green)], angle: 4, seconds: 3)
    }

    static func withered() -> Part {
        let wood = hex("#6A5442")
        return .group([P("M47,100 C48,86 47,74 48,62 L52,62 C53,74 52,86 53,100 Z", wood),
                       P("M50,70 C44,64 38,62 34,56 M50,66 C56,60 62,58 66,52 M49,62 C47,54 44,50 42,44 M51,62 C53,54 56,50 58,44", nil, wood, 2.2),
                       E(36, 56, 3.5, 2.2, hex("#8A6B4E")), E(64, 54, 3, 2, hex("#7A5E44")), E(57, 44, 2.6, 1.8, hex("#8A6B4E"))])
    }

    static let wood = ("#3B2416", "#6B4428", "#8E6340")

    static func trunk(_ dark: String, _ mid: String, _ light: String, x: Double = 50, top: Double = 52, bottom: Double = 100,
                      w: Double = 9, lean: Double = 0, branches: Int = 2, seed: Int64 = 3) -> Part {
        var r = Seeded(seed)
        let tx = x + lean
        var parts: [Part] = []
        let hw: Double = w / 2, qw: Double = w / 4, fw: Double = w / 5
        var d: String = "M\(F(x - hw)),\(F(bottom)) C\(F(x - hw)),\(F(bottom - 18)) \(F(tx - qw)),\(F(top + 14)) \(F(tx - fw)),\(F(top)) "
        d += "L\(F(tx + fw)),\(F(top)) C\(F(tx + qw)),\(F(top + 14)) \(F(x + hw)),\(F(bottom - 18)) \(F(x + hw)),\(F(bottom)) "
        let w9: Double = w * 0.9, w11: Double = w * 1.1
        d += "Q\(F(x + w9)),\(F(bottom + 1.5)) \(F(x + w11)),\(F(bottom + 1)) L\(F(x - w11)),\(F(bottom + 1)) Q\(F(x - w9)),\(F(bottom + 1.5)) \(F(x - hw)),\(F(bottom)) Z"
        parts.append(P(d, across(dark, mid, light)))
        for i in 0..<branches {
            let side: Double = i % 2 == 1 ? 1 : -1
            let y = top + 8 + Double(i) * 6 + r.next() * 4, len = 9 + r.next() * 6
            parts.append(P("M\(F(tx + side * 1.5)),\(F(y + 3)) Q\(F(tx + side * len * 0.5)),\(F(y - 2)) \(F(tx + side * len)),\(F(y - 7 - r.next() * 4))",
                           nil, hex(mid), CGFloat(2.4 - Double(i) * 0.4)))
        }
        parts.append(P("M\(F(x - 1.5)),\(F(bottom - 4)) q1,-10 0,-20 M\(F(x + 1.8)),\(F(bottom - 6)) q-1,-8 .5,-16", nil, hex(dark), 0.6, opacity: 0.55))
        return .group(parts)
    }

    struct Pal { let light, base, dark, deep: String }

    /// A crown: shade, mid and light tones of many small clumps, plus a few leaf flecks.
    static func crown(_ cx: Double, _ cy: Double, _ w: Double, _ h: Double, _ pal: Pal, n: Int = 9, seed: Int64 = 1,
                      flecks: Bool = true, fleckColor: String? = nil) -> [Part] {
        var r = Seeded(seed)
        let count = Int((Double(n) * 2.2).rounded())
        var clumps: [(x: Double, y: Double, r: Double)] = []
        for _ in 0..<count {
            let a = r.next() * .pi * 2, d = pow(r.next(), 0.6)
            let x = cx + cos(a) * d * w * 0.44, y = cy + sin(a) * d * h * 0.4
            clumps.append((x, y, (w + h) / 4 * (0.27 + (1 - d) * 0.16 + r.next() * 0.08)))
        }
        clumps = clumps.enumerated().sorted { $0.element.y != $1.element.y ? $0.element.y < $1.element.y : $0.offset < $1.offset }.map(\.element)
        var shade = Path(), mid = Path(), light = Path()
        func circle(_ x: Double, _ y: Double, _ rr: Double) -> CGRect { CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2) }
        for c in clumps {
            shade.addEllipse(in: circle(c.x + c.r * 0.28, c.y + c.r * 0.34, c.r))
            mid.addEllipse(in: circle(c.x, c.y, c.r * 0.9))
            if (cx - c.x) * 0.6 + (cy - c.y) > -h * 0.05 { light.addEllipse(in: circle(c.x - c.r * 0.28, c.y - c.r * 0.3, c.r * 0.52)) }
        }
        var parts: [Part] = [E(cx + w * 0.04, cy + h * 0.14, w * 0.44, h * 0.36, hex(pal.deep)),
                             .shape(shade, fill: hex(pal.dark)), .shape(mid, fill: hex(pal.base)), .shape(light, fill: hex(pal.light), opacity: 0.85)]
        if flecks {
            var pale = Path(), dark = Path()
            for _ in 0..<16 {
                let c = clumps[Int(r.next() * Double(clumps.count))]
                let x = c.x + (r.next() - 0.6) * c.r, y = c.y + (r.next() - 0.7) * c.r
                let angle = (-40 + r.next() * 80) * .pi / 180
                let leaf = Path(ellipseIn: CGRect(x: x + 1.3 - 1.3, y: y - 0.55, width: 2.6, height: 1.1))
                    .applying(CGAffineTransform(translationX: x, y: y).rotated(by: angle).translatedBy(x: -x, y: -y))
                if r.next() > 0.4 { pale.addPath(leaf) } else { dark.addPath(leaf) }
                _ = r.next()
            }
            parts.append(.shape(pale, fill: hex(fleckColor ?? pal.light), opacity: 0.75))
            parts.append(.shape(dark, fill: hex(pal.dark), opacity: 0.7))
        }
        return parts
    }

    func twinkle(_ x: Double, _ y: Double, _ size: Double, _ seconds: Double, _ delay: Double) -> Part {
        let a = size, b = size * 0.25, F = Self.F
        let star = Self.P("M\(F(x)),\(F(y - a)) L\(F(x + b)),\(F(y - b)) L\(F(x + a)),\(F(y)) L\(F(x + b)),\(F(y + b)) L\(F(x)),\(F(y + a)) L\(F(x - b)),\(F(y + b)) L\(F(x - a)),\(F(y)) L\(F(x - b)),\(F(y - b)) Z", Self.hex("#F2FDFF"))
        return .blink(star, from: 0, to: 1, half: seconds / 2, delay: delay, still: 0.8)
    }

    mutating func falling(_ color: String, leaf: Bool, _ count: Int, _ x0: Double, _ x1: Double, _ y: Double, _ size: Double) -> [Part] {
        guard animated else { return [] }
        var out: [Part] = []
        for i in 0..<count {
            let x = x0 + rng.nextDouble() * (x1 - x0), dx = rng.nextDouble() * 16 - 8, delay = Double(i) * 5.0 / Double(count)
            let rx = leaf ? size : size * 0.7, ry = leaf ? size * 0.6 : size * 0.7
            out.append(.falling(Path(ellipseIn: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2)), colour: color,
                                x: CGFloat(x), y: CGFloat(y), dx: CGFloat(dx), delay: delay))
        }
        return out
    }

    /// Everything for a fully grown tree of this kind.
    mutating func draw() -> [Part] {
        typealias T = TreeArt
        func P(_ d: String, _ fill: Paint?, _ stroke: Paint? = nil, _ w: CGFloat = 0, opacity: Double = 1) -> Part { T.P(d, fill, stroke, w, opacity: opacity) }
        func E(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ fill: Paint, _ o: Double = 1) -> Part { T.E(cx, cy, rx, ry, fill, o) }
        func hex(_ s: String) -> Paint { .solid(s) }
        func F(_ v: Double) -> String { T.F(v) }
        var plant: [Part] = []
        switch kind {
        case .Oak:
            plant.append(T.groundShadow(32))
            plant.append(T.trunk(T.wood.0, T.wood.1, T.wood.2, top: 56, w: 11, branches: 3, seed: 5))
            plant.append(sway(T.crown(50, 42, 66, 50, Pal(light: "#8CCB5E", base: "#4E9A3F", dark: "#2F6A31", deep: "#1D4423"), n: 11, seed: 7), seconds: 5))

        case .Pine:
            var r = Seeded(5)
            plant.append(T.groundShadow(20))
            plant.append(T.trunk(T.wood.0, T.wood.1, T.wood.2, top: 86, w: 6, branches: 0, seed: 2))
            var tree: [Part] = []
            let tiers: [(Double, Double, Double)] = [(11, 34, 9), (22, 50, 14), (34, 64, 18), (47, 77, 21), (60, 89, 23)]
            for i in stride(from: tiers.count - 1, through: 0, by: -1) {
                let (top, bottom, hw) = tiers[i]
                let teeth = 4 + i
                var hem: [(Double, Double)] = []
                for k in 0...teeth {
                    let hx: Double = 50 - hw + 2 * hw * Double(k) / Double(teeth)
                    let notch: Double = k % 2 == 1 ? -3.2 : 0
                    let jitter: Double = (r.next() - 0.5) * 0.8
                    hem.append((hx, bottom + notch + jitter))
                }
                func outline(_ pts: [(Double, Double)]) -> String {
                    var s: String = "M50,\(F(top)) "
                    for p in pts { s += "L\(F(p.0)),\(F(p.1)) " }
                    return s + "Z"
                }
                let left = hem.filter { $0.0 <= 50.01 } + [(50, bottom - 3)]
                tree.append(P(outline(hem), hex("#1A5F6B")))
                tree.append(P(outline(left), hex(i < 2 ? "#4FB0B9" : "#2A8592")))
                var k = 2
                while k < teeth {
                    let (x, y) = hem[k], (px, py) = hem[k - 1], (nx, ny) = hem[k + 1]
                    let f = 0.55
                    tree.append(P("M\(F(x)),\(F(y)) L\(F(x + (px - x) * f)),\(F(y + (py - y) * f)) L\(F(x + (nx - x) * f)),\(F(y + (ny - y) * f)) Z",
                                  hex("#DDF6F9"), opacity: x < 50 ? 0.8 : 0.4))
                    k += 2
                }
                if i > 1 { tree.append(E(50 + (r.next() - 0.3) * hw, bottom - 6, 1, 1.5, hex("#8A5A2E"))) }
            }
            tree.append(P("M50,8 L53,17 L47,17 Z", hex("#9FE3EA")))
            tree.append(twinkle(50, 7, 2.2, 2.4, 0))
            tree.append(twinkle(42, 42, 2.2, 3.1, 1))
            tree.append(twinkle(58, 60, 2.2, 2.8, 2))
            plant.append(sway(tree, angle: 1, seconds: 6.5))

        case .Cherry:
            plant.append(T.groundShadow(30))
            plant.append(T.trunk("#2E1B18", "#5A3A33", "#7A5248", top: 54, w: 9, lean: 4, branches: 3, seed: 9))
            plant.append(sway(T.crown(50, 40, 68, 46, Pal(light: "#FFD6E5", base: "#F4A3C0", dark: "#D27499", deep: "#8E4463"), n: 12, seed: 11, fleckColor: "#FFFFFF"), angle: 1.5, seconds: 5.5))
            plant += falling("#FFC2D8", leaf: true, 6, 22, 78, 50, 1.6)

        case .Cactus:
            let body = T.across("#2F6B3A", "#4E9A4C", "#6DB65A", "#2F6B3A")
            plant.append(E(50, 99, 26, 5, hex("#C8A26A")))
            plant.append(E(50, 98, 20, 3.4, hex("#DDBB82")))
            plant.append(T.groundShadow(18))
            plant.append(P("M44,98 L44,40 Q44,30 50,30 Q56,30 56,40 L56,98 Z", body))
            plant.append(P("M44,66 L37,66 Q32,66 32,60 L32,48 Q32,44 35.5,44 Q39,44 39,48 L39,59 L44,59 Z", body))
            plant.append(P("M56,74 L63,74 Q68,74 68,68 L68,54 Q68,50 64.5,50 Q61,50 61,54 L61,67 L56,67 Z", body))
            plant.append(P("M47.5,96 L47.5,36 M50,96 L50,31 M52.5,96 L52.5,36 M35.5,46 L35.5,64 M64.5,52 L64.5,72", nil, hex("#255A2E"), 0.7, opacity: 0.6))
            var r = Seeded(8)
            var spines = Path()
            for _ in 0..<26 { let x = 44.6 + r.next() * 10.8, y = 36 + r.next() * 58; spines.addEllipse(in: CGRect(x: x - 0.45, y: y - 0.45, width: 0.9, height: 0.9)) }
            plant.append(.shape(spines, fill: hex("#F3F0D8"), opacity: 0.85))
            var flower: [Part] = []
            for i in 0..<6 {
                let petal = Path(ellipseIn: CGRect(x: 47.4, y: 19.5, width: 5.2, height: 10))
                    .applying(CGAffineTransform(translationX: 50, y: 29).rotated(by: Double(i) * 60 * .pi / 180).translatedBy(x: -50, y: -29))
                flower.append(.shape(petal, fill: hex(i % 2 == 1 ? "#FF6FA0" : "#FF8FB6")))
            }
            flower.append(E(50, 29, 2.4, 2.4, hex("#FFD45C")))
            plant.append(sway(flower, cx: 50, cy: 31, angle: 4, seconds: 3.5))

        case .Orange:
            var crown = T.crown(50, 42, 64, 50, Pal(light: "#5FAE4E", base: "#2F7F3A", dark: "#1D5A2B", deep: "#11381B"), n: 11, seed: 21)
            var r = Seeded(13)
            let fruit = T.lit((0, "#FFE29A"), (0.35, "#FFA51F"), (1, "#D9650A"))
            for _ in 0..<8 {
                let x = 30 + r.next() * 40, y = 26 + r.next() * 34, R = 2.8 + r.next() * 0.9
                crown.append(E(x, y, R, R, fruit))
                crown.append(P("M\(F(x)),\(F(y - R)) l.8,-1.2", nil, hex("#2F6B2A"), 0.7))
            }
            plant.append(T.groundShadow(30))
            plant.append(T.trunk(T.wood.0, T.wood.1, T.wood.2, top: 58, w: 9, branches: 2, seed: 17))
            plant.append(sway(crown, angle: 1.4, seconds: 5.2))

        case .Bamboo:
            plant.append(T.groundShadow(22))
            let stalks: [(Double, Double, Double)] = [(40, 14, 4), (50, 6, 4.6), (59, 18, 3.8), (33, 30, 3.2), (66, 28, 3.2)]
            for (i, s) in stalks.enumerated() {
                let (x, top, w) = s
                var stalk: [Part] = [T.Rect(x - w / 2, top, w, 100 - top, w / 2, T.across("#3E7A2E", "#7CB342", "#A4CF5E", "#4C8A33"))]
                var y = top + 10
                while y < 98 { stalk.append(T.Rect(x - w / 2 - 0.4, y, w + 0.8, 1.3, 0.6, hex("#2F5E22"))); y += 11 }
                var lr = Seeded(Int64(30 + i))
                for _ in 0..<4 {
                    let ly = top + 4 + lr.next() * 30, side: Double = lr.next() > 0.5 ? 1 : -1, len = 9 + lr.next() * 6
                    stalk.append(P("M\(F(x)),\(F(ly)) q\(F(side * len * 0.6)),-3 \(F(side * len)),2 q\(F(-side * len * 0.5)),1.5 \(F(-side * len)),-2 Z",
                                   hex(lr.next() > 0.5 ? "#5FA83C" : "#8CC152")))
                }
                plant.append(sway(stalk, cx: CGFloat(x), cy: 100, angle: 1 + Double(i) * 0.3, seconds: 4 + Double(i) * 0.7))
            }

        case .Maple:
            plant.append(T.groundShadow(30))
            plant.append(T.trunk(T.wood.0, T.wood.1, T.wood.2, top: 56, w: 9, branches: 3, seed: 23))
            plant.append(sway(T.crown(50, 40, 68, 48, Pal(light: "#F8A05A", base: "#DD5630", dark: "#A3331E", deep: "#651C13"), n: 12, seed: 31, fleckColor: "#FFD08A"), angle: 1.5, seconds: 5))
            plant += falling("#F2793A", leaf: true, 5, 24, 76, 50, 2)

        case .Willow:
            var crown = T.crown(50, 34, 60, 30, Pal(light: "#C7E58A", base: "#8DBF4E", dark: "#5C8E34", deep: "#3B6223"), n: 9, seed: 41)
            var r = Seeded(19)
            for i in 0..<18 {
                let x = 24 + Double(i) * 3 + r.next() * 2, y0 = 30 + r.next() * 10, len = 30 + r.next() * 26
                let d = "M\(F(x)),\(F(y0)) q\(F(-2 + r.next() * 4)),\(F(len * 0.5)) \(F(-1 + r.next() * 2)),\(F(len))"
                let colour = r.next() > 0.5 ? "#7DB043" : "#A3CC62"
                let width = 1.3 + r.next()
                crown.append(.shape(PathData.parse(d), fill: nil, stroke: hex(colour), width: CGFloat(width), dash: [2.4, 1.2]))
            }
            plant.append(T.groundShadow(32))
            plant.append(T.trunk(T.wood.0, T.wood.1, T.wood.2, top: 52, w: 9, lean: -2, branches: 2, seed: 29))
            plant.append(sway(crown, cx: 50, cy: 50, angle: 2.4, seconds: 6))

        case .Wisteria:
            var crown = T.crown(50, 34, 64, 34, Pal(light: "#A5D78A", base: "#5F9E4E", dark: "#3C6E35", deep: "#264A24"), n: 9, seed: 51, flecks: false)
            var r = Seeded(27)
            let bloom = Paint.linear([(0, "#C9B6FF"), (0.6, "#9B7BEA"), (1, "#6E4DC4")], vertical: true)
            for i in 0..<9 {
                let x = 24 + Double(i) * 6.4 + r.next() * 2, y = 38 + r.next() * 6, len = 14 + r.next() * 12
                crown.append(P("M\(F(x - 3.4)),\(F(y)) Q\(F(x - 3)),\(F(y + len * 0.6)) \(F(x)),\(F(y + len)) Q\(F(x + 3)),\(F(y + len * 0.6)) \(F(x + 3.4)),\(F(y)) Z", bloom))
                for k in 1..<5 { crown.append(E(x + (k % 2 == 1 ? -1 : 1), y + Double(k) * len / 5.5, 1, 1, hex("#E5DAFF"), 0.55)) }
            }
            plant.append(T.groundShadow(30))
            plant.append(T.trunk("#3A2A22", "#5E463A", "#7C6050", top: 50, w: 9, lean: 3, branches: 3, seed: 33))
            plant.append(sway(crown, angle: 1.8, seconds: 6))

        case .Firefly:
            plant.append(T.groundShadow(30))
            plant.append(T.trunk("#1E1A18", "#3A322C", "#544A40", top: 58, w: 9, branches: 2, seed: 41))
            plant.append(sway(T.crown(50, 42, 64, 50, Pal(light: "#3F8F7A", base: "#1F5E54", dark: "#143F3A", deep: "#0B2826"), n: 11, seed: 61, fleckColor: "#6CC1A6"), angle: 1.2, seconds: 6))
            var r = Seeded(37)
            let glow = Paint.glow([(0, Color(hex: "#FFF6A8")), (0.35, Color(hex: "#BFFFE65A")), (1, Color(hex: "#00FFDC50"))])
            for _ in 0..<12 {
                let x = 22 + r.next() * 56, y = 18 + r.next() * 60, d = 1.6 + r.next() * 2
                let delay = r.next() * d
                plant.append(.blink(E(x, y, 2.6, 2.6, glow), from: 0.15, to: 1, half: d / 2, delay: delay, still: 1))
            }

        case .Crystal:
            plant.append(T.groundShadow(22))
            plant.append(E(50, 97, 24, 4, hex("#3A4A6A")))
            let shards: [(Double, Double, Double, Double)] = [(50, 20, 9, 76), (38, 46, 7, 52), (62, 40, 7, 58), (30, 66, 5, 32), (70, 62, 5, 36), (45, 58, 4.5, 40), (56, 62, 4.5, 36)]
            let ice = T.across("#E4F6FF", "#9FDCFF", "#5BA8F0", "#3B6FD0")
            for (x, top, w, h) in shards {
                let bottom = top + h
                plant.append(P("M\(F(x)),\(F(top)) L\(F(x + w)),\(F(top + w * 1.4)) L\(F(x + w * 0.8)),\(F(bottom)) L\(F(x - w * 0.8)),\(F(bottom)) L\(F(x - w)),\(F(top + w * 1.4)) Z", ice, opacity: 0.95))
                plant.append(P("M\(F(x)),\(F(top)) L\(F(x - w)),\(F(top + w * 1.4)) L\(F(x - w * 0.8)),\(F(bottom)) L\(F(x - w * 0.2)),\(F(bottom)) Z", hex("#FFFFFF"), opacity: 0.22))
                plant.append(P("M\(F(x)),\(F(top)) L\(F(x + w * 0.25)),\(F(bottom))", nil, hex("#FFFFFF"), 0.5, opacity: 0.5))
            }
            plant.append(twinkle(50, 33, 3, 2.6, 0))
            plant.append(twinkle(64, 52, 2.2, 3.1, 1.2))

        case .Bonsai:
            plant.append(P("M24,86 L76,86 L71,99 L29,99 Z", T.across("#5A3424", "#8A5236", "#4A2A1C")))
            plant.append(T.Rect(21, 83, 58, 4, 2, hex("#9A5E3E")))
            plant.append(T.groundShadow(28))
            plant.append(P("M44,84 C42,74 54,70 50,60 C47,52 36,52 36,44 L41,44 C42,50 52,50 55,57 C59,66 50,74 54,84 Z", T.across("#2E1E16", "#5C4030", "#7A5A44")))
            plant.append(P("M50,60 C58,56 64,52 68,44", nil, hex("#5C4030"), 3))
            let pal = Pal(light: "#8FD06A", base: "#3E8A3A", dark: "#255E28", deep: "#163E1A")
            let pads = T.crown(37, 38, 34, 16, pal, n: 7, seed: 71) + T.crown(68, 40, 28, 13, pal, n: 6, seed: 73) + T.crown(54, 24, 26, 13, pal, n: 6, seed: 75)
            plant.append(sway(pads, cx: 50, cy: 84, angle: 1, seconds: 6.5))
        }
        return plant
    }
}

/// Draws parts at time t (in the 100 × 110 tree space).
struct PartView: View {
    let part: Part
    let t: TimeInterval
    let animated: Bool

    var body: some View {
        switch part {
        case let .shape(path, fill, stroke, width, opacity, dash):
            ShapePart(path: path, fill: fill, stroke: stroke, width: width, dash: dash).opacity(opacity)
        case let .group(parts):
            ZStack(alignment: .topLeading) { ForEach(0..<parts.count, id: \.self) { i in AnyView(PartView(part: parts[i], t: t, animated: animated)) } }
                .frame(width: 100, height: 110, alignment: .topLeading)
        case let .sway(parts, cx, cy, angle, seconds, delay):
            let a: Double = animated ? AnimClock.swing(t, -angle, angle, seconds / 2, delay: delay) : 0
            ZStack(alignment: .topLeading) { ForEach(0..<parts.count, id: \.self) { i in AnyView(PartView(part: parts[i], t: t, animated: animated)) } }
                .frame(width: 100, height: 110, alignment: .topLeading)
                .rotationEffect(.degrees(a), anchor: UnitPoint(x: cx / 100, y: cy / 110))
        case let .blink(inner, from, to, half, delay, still):
            let o: Double = animated ? AnimClock.swing(t, from, to, half, delay: delay) : still
            AnyView(PartView(part: inner, t: t, animated: animated)).opacity(o)
        case let .falling(path, colour, x, y, dx, delay):
            let k: Double = ((t + delay).truncatingRemainder(dividingBy: 5)) / 5
            let fade: Double = k < 0.1 ? k / 0.1 : 1 - (k - 0.1) / 0.9
            let angle: CGFloat = CGFloat(220 * k * Double.pi / 180)
            let spun: Path = path.applying(CGAffineTransform(translationX: x, y: y).rotated(by: angle).translatedBy(x: -x, y: -y))
            ShapePart(path: spun, fill: .solid(colour), stroke: nil, width: 0, dash: nil)
                .offset(x: dx * CGFloat(k), y: 70 * CGFloat(k))
                .opacity(fade)
        }
    }
}

/// One shape placed at its own bounds, so gradients map to the shape like WPF brushes do.
struct ShapePart: View {
    let path: Path
    let fill: Paint?
    let stroke: Paint?
    let width: CGFloat
    let dash: [CGFloat]?

    var body: some View {
        let pad = width / 2 + 0.5
        let b = path.boundingRect.insetBy(dx: -pad, dy: -pad)
        let local = path.applying(CGAffineTransform(translationX: -b.minX, y: -b.minY))
        let fillBox = path.boundingRect.offsetBy(dx: -b.minX, dy: -b.minY)
        ZStack(alignment: .topLeading) {
            if let fill { Drawn { _ in local }.fill(Self.style(fill, box: fillBox, frame: b.size)) }
            if let stroke {
                Drawn { _ in local }.stroke(Self.style(stroke, box: fillBox, frame: b.size),
                                            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash ?? []))
            }
        }
        .frame(width: max(0.1, b.width), height: max(0.1, b.height), alignment: .topLeading)
        .offset(x: b.minX, y: b.minY)
        .frame(width: 100, height: 110, alignment: .topLeading)
    }

    /// A paint over the shape's bounds (box), inside a view of `frame` size.
    static func style(_ p: Paint, box: CGRect, frame: CGSize) -> AnyShapeStyle {
        func u(_ x: CGFloat, _ y: CGFloat) -> UnitPoint { UnitPoint(x: x / max(frame.width, 0.1), y: y / max(frame.height, 0.1)) }
        switch p {
        case .solid(let h): return AnyShapeStyle(Color(hex: h))
        case let .linear(stops, vertical):
            let g = Gradient(stops: stops.map { .init(color: Color(hex: $0.1), location: $0.0) })
            return vertical ? AnyShapeStyle(LinearGradient(gradient: g, startPoint: u(box.midX, box.minY), endPoint: u(box.midX, box.maxY)))
                            : AnyShapeStyle(LinearGradient(gradient: g, startPoint: u(box.minX, box.midY), endPoint: u(box.maxX, box.midY)))
        case let .radial(stops, origin, radius):
            let g = Gradient(stops: stops.map { .init(color: Color(hex: $0.1), location: $0.0) })
            return AnyShapeStyle(EllipticalGradient(gradient: g, center: u(box.minX + box.width * origin.x, box.minY + box.height * origin.y),
                                                    startRadiusFraction: 0, endRadiusFraction: radius * 2 * max(box.width, box.height) / max(frame.width, frame.height)))
        case .glow(let stops):
            let g = Gradient(stops: stops.map { .init(color: $0.1, location: $0.0) })
            return AnyShapeStyle(EllipticalGradient(gradient: g, center: u(box.midX, box.midY), startRadiusFraction: 0, endRadiusFraction: 1))
        }
    }
}

/// A tree of one kind, growing from a sprout (growth 0…1) or withered (dead), gently alive
/// (swaying, falling petals, twinkles, fireflies). Port of the Windows TreeShape; 100 × 110.
struct TreeView: View {
    var kind: TreeKind
    var growth: Double = 1
    var dead = false
    var animated = true
    var size: CGFloat = 100      // width; height is 1.1 × size
    var at: TimeInterval? = nil

    var body: some View {
        let stage = dead ? 2 : growth < 0.18 ? 0 : 1
        let s = dead ? 1 : stage == 0 ? 1 : 0.35 + 0.65 * min(1, max(0, growth))
        let parts = TreeCache.parts(kind, stage: stage, animated: animated)
        Group {
            if animated && at == nil {
                TimelineView(.animation(minimumInterval: 1 / 24)) { ctx in canvas(parts, t: AnimClock.t(ctx.date), scale: s) }
            } else {
                canvas(parts, t: at ?? 0, scale: s)
            }
        }
        .frame(width: size, height: size * 1.1)
    }

    private func canvas(_ parts: [Part], t: TimeInterval, scale s: Double) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<parts.count, id: \.self) { PartView(part: parts[$0], t: t, animated: animated) }
        }
        .frame(width: 100, height: 110, alignment: .topLeading)
        .scaleEffect(s, anchor: UnitPoint(x: 0.5, y: 100.0 / 110))
        .scaleEffect(size / 100, anchor: .topLeading)
        .frame(width: size, height: size * 1.1, alignment: .topLeading)
    }
}

/// Trees are built once per kind / stage and kept (building one means hundreds of shapes).
enum TreeCache {
    private static var cache: [String: [Part]] = [:]
    static func parts(_ kind: TreeKind, stage: Int, animated: Bool) -> [Part] {
        let key = "\(kind.rawValue)|\(stage)|\(animated)"
        if let p = cache[key] { return p }
        var art = TreeArt(kind: kind, animated: animated)
        let parts: [Part]
        switch stage {
        case 0: parts = [TreeArt.soil(), art.sprout()]
        case 2: parts = [TreeArt.soil(), TreeArt.withered()]
        default: parts = art.draw()
        }
        cache[key] = parts
        return parts
    }
}
