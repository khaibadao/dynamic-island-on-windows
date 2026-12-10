import SwiftUI
import AppKit
import IslandCore

/// Trồng cây, as on Windows: the big tree, the picked tree, Tự do | Pomodoro, the time, the
/// ruler (or the Pomodoro rhythms), Deep focus, Trồng cây / Bỏ cuộc; "Chọn cây" (12 kinds, locked
/// by hours); "Thống kê" (day / week / month / year, bars and a patch of land with every tree).
struct FocusTab: View {
    @EnvironmentObject var model: IslandModel
    @ObservedObject var store = Store.shared
    @State private var period = "week"
    @State private var confirmGiveUp = false
    @State private var deepText = ""
    @FocusState private var deepFocused: Bool

    private var f: FocusService { model.focus }
    private var selectedKind: TreeKind {
        let k = TreeKind.parse(store.s.lastTreeKind)
        return f.isUnlocked(k) ? k : .Oak
    }
    private var selectedMinutes: Int { min(FocusService.maxMinutes, max(FocusService.minMinutes, store.s.lastFocusMinutes)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SegTrack {
                    ForEach([("plant", "Trồng cây"), ("pick", "Chọn cây"), ("stats", "Thống kê")], id: \.0) { key, label in
                        Seg(label: label, on: model.focusView == key) { withAnimation(.easeOut(duration: 0.2)) { model.focusView = key } }
                    }
                }
                Spacer()
                let streak = f.streak()
                if streak > 0 {
                    let planted = f.today().contains(where: \.success)
                    Text("🔥 \(streak) ngày liên tiếp").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Color(hex: "#FFB340"))
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: "#26FF9F0A")))
                        .opacity(planted ? 1 : 0.6)
                        .help(planted ? "Hôm nay đã trồng cây, chuỗi được giữ!" : "Trồng một cây hôm nay để giữ chuỗi")
                }
            }
            .padding(.bottom, 8)
            switch model.focusView {
            case "pick": species
            case "stats": stats
            case "deep": deepList
            default: plant
            }
        }
    }

    // ── 1 · Plant ──
    private var plant: some View {
        let running = f.running, onBreak = f.onBreak, idle = !running && !onBreak
        let pomo = f.pomoMode, plan = f.selectedPlan, custom = pomo && plan.key == "custom"
        let kind = running ? f.currentKind : selectedKind
        return HStack(alignment: .center, spacing: 0) {
            ZStack {
                Ellipse().fill(EllipticalGradient(stops: [.init(color: Color(hex: "#40BEFFD2"), location: 0),
                                                          .init(color: Color(hex: "#1A3C8C5A"), location: 0.7),
                                                          .init(color: .clear, location: 1)],
                                                  center: UnitPoint(x: 0.5, y: 0.4), startRadiusFraction: 0, endRadiusFraction: 1.1))
                TreeView(kind: kind, growth: idle || onBreak ? 1 : f.progress, size: 110).padding(.bottom, 6)
            }
            .frame(width: 140, height: 140)
            .frame(width: 150)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    HStack(spacing: 6) {
                        TreeView(kind: kind, animated: false, size: 25)
                        Text(idle ? "\(kind.name) · đổi cây ›" : kind.name).font(.system(size: 12)).foregroundStyle(.white)
                    }
                    .padding(.leading, 4).padding(.trailing, 10).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.w(0x1A)))
                    .opacity(idle ? 1 : 0.6)
                    .tap { if idle { withAnimation { model.focusView = "pick" } } }
                    Spacer()
                    SegTrack {
                        ForEach([("free", "Tự do"), ("pomodoro", "Pomodoro")], id: \.0) { key, label in
                            Seg(label: label, on: store.s.focusMode == key, padH: 9, padV: 3) { f.setMode(key) }.opacity(idle ? 1 : 0.5)
                        }
                    }
                }
                Text(bigTime(idle: idle, pomo: pomo, plan: plan)).font(.system(size: 34, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    .padding(.top, 4)
                Text(subLine(idle: idle, pomo: pomo, plan: plan)).font(.system(size: 12)).foregroundStyle(Color.w(0xAA)).lineLimit(1)
                    .padding(.bottom, 6)

                if idle && pomo { pomoPlans.padding(.bottom, 8) }
                if idle && (!pomo || custom) {
                    TimeRuler(minutes: Binding(get: { custom ? store.s.pomoCustomStudy : selectedMinutes },
                                               set: { m in Store.shared.change { s in if custom { s.pomoCustomStudy = m } else { s.lastFocusMinutes = m } } }))
                        .padding(.bottom, 8)
                }
                if idle && custom { customRow.padding(.bottom, 8) }
                if !idle {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.w(0x33))
                            Capsule().fill(Theme.focus).frame(width: g.size.width * (onBreak ? breakFill : f.progress))
                        }
                    }
                    .frame(height: 4).padding(.top, 4).padding(.bottom, 12)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Deep focus").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white)
                        let list = store.s.deepFocusList
                        Text(f.deepEnabled ? "Nhắc khi mở \(list.prefix(3).joined(separator: ", "))\(list.count > 3 ? "…" : "") · sửa ›" : "Đang tắt · sửa danh sách ›")
                            .font(.system(size: 11)).foregroundStyle(Color.w(0xAA)).lineLimit(1)
                            .tap { withAnimation { model.focusView = "deep" } }
                    }
                    Spacer()
                    SmallSwitch(on: f.deepEnabled, tint: Theme.focus) { f.setDeep(!f.deepEnabled) }
                }
                .padding(.bottom, 8)
                HStack(spacing: 8) {
                    if idle {
                        ActionButton(title: pomo ? "Bắt đầu Pomodoro" : "Trồng cây", background: .white, foreground: Color(hex: "#10301F")) { plantTapped() }
                    }
                    if running {
                        ActionButton(title: confirmGiveUp ? "Bấm lần nữa để bỏ cuộc" : "Bỏ cuộc", background: Color(hex: "#33FF5A52"), foreground: Color(hex: "#FF8A84")) {
                            giveUpTapped()
                        }
                    }
                    if onBreak {
                        ActionButton(title: f.longBreakNow ? "Xong nghỉ" : "Học tiếp luôn", background: .white, foreground: Color(hex: "#10301F")) { f.skipBreak() }
                        ActionButton(title: "Dừng Pomodoro", background: Color.w(0x26)) { f.stopPomodoro() }
                    }
                }
                if let d = f.distraction, running {
                    Text("👀 \(d) đang mở. Quay lại học nhé! Cây vẫn đang chờ bạn.").font(.system(size: 11.5)).foregroundStyle(Color(hex: "#FFD08A"))
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                }
            }
            .padding(.leading, 12)
        }
    }

    private var breakFill: Double { f.breakMinutes > 0 ? min(1, max(0, 1 - f.breakRemaining / 60 / Double(f.breakMinutes))) : 1 }

    private func clock(_ minutes: Int) -> String { minutes >= 60 ? "\(minutes / 60):\(String(format: "%02d", minutes % 60)):00" : String(format: "%02d:00", minutes) }
    private func duration(_ m: Int) -> String { m >= 60 ? "\(m / 60) giờ" + (m % 60 > 0 ? " \(m % 60) phút" : "") : "\(m) phút" }

    private func bigTime(idle: Bool, pomo: Bool, plan: PomoPlan) -> String {
        if f.onBreak { let r = Int(f.breakRemaining); return String(format: "%02d:%02d", r / 60, r % 60) }
        if f.running { return QuickTimer.format(f.remaining.rounded(.up)) }
        return pomo ? clock(plan.study) : clock(selectedMinutes)
    }

    private func subLine(idle: Bool, pomo: Bool, plan: PomoPlan) -> String {
        if f.onBreak {
            return f.longBreakNow ? "Nghỉ dài \(f.breakMinutes) phút · xong cả \(FocusService.rounds) phiên!"
                                  : "Nghỉ \(f.breakMinutes) phút · xong phiên \(f.round)/\(FocusService.rounds) · đứng dậy vươn vai nhé"
        }
        if f.running {
            let done = Int((Double(f.minutes * 60) - f.remaining) / 60)
            return (f.studying ? "Phiên \(f.round)/\(FocusService.rounds) · " : "") + "\(f.currentKind.name) · đã học \(done) / \(f.minutes) phút"
        }
        return pomo ? "Học \(plan.study) · nghỉ \(plan.rest) · \(FocusService.rounds) phiên, nghỉ dài \(plan.longBreak) phút cuối"
                    : "\(duration(selectedMinutes)) · kéo thước để đổi"
    }

    /// The rhythm chips: Ngắn 25·5, Vừa 45·10, Sâu 50·10, Dài 90·20, Tự chỉnh.
    private var pomoPlans: some View {
        FlowLayout(spacing: 5) {
            ForEach(FocusService.plans + [PomoPlan(key: "custom", name: "Tự chỉnh", study: 0, rest: 0, hint: "")], id: \.key) { plan in
                let on = plan.key == store.s.pomoPlan
                VStack(spacing: 0) {
                    Text(plan.name).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white)
                    Text(plan.key == "custom" ? "\(store.s.pomoCustomStudy) · \(store.s.pomoCustomBreak)" : "\(plan.study) · \(plan.rest)")
                        .font(.system(size: 10.5)).foregroundStyle(Color.w(0xAA))
                }
                .padding(.horizontal, 9).padding(.top, 3).padding(.bottom, 4)
                .background(RoundedRectangle(cornerRadius: 9).fill(on ? Theme.focus.opacity(0x40 / 255.0) : Color.w(0x1A)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? Theme.focus : .clear, lineWidth: 1))
                .tap { Store.shared.change { $0.pomoPlan = plan.key } }
                .help(plan.key == "custom" ? "Tự đặt số phút học và nghỉ" : "Học \(plan.study) phút, nghỉ \(plan.rest) phút · hợp với \(plan.hint)")
            }
        }
    }

    /// Own rhythm: the ruler sets the study minutes, this row the rest.
    private var customRow: some View {
        HStack(spacing: 0) {
            Text("Nghỉ").font(.system(size: 12)).foregroundStyle(Color.w(0xCC)).padding(.trailing, 8)
            stepButton("−") { Store.shared.change { $0.pomoCustomBreak = max(1, $0.pomoCustomBreak - 1) } }
            Text("\(store.s.pomoCustomBreak) phút").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                .frame(minWidth: 44).padding(.horizontal, 6)
            stepButton("+") { Store.shared.change { $0.pomoCustomBreak = min(60, $0.pomoCustomBreak + 1) } }
            Text("· kéo thước để đổi phút học").font(.system(size: 11)).foregroundStyle(Color.w(0x88)).padding(.leading, 8)
        }
    }

    private func stepButton(_ label: String, _ action: @escaping () -> Void) -> some View {
        Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 24, height: 24).background(Circle().fill(Color.w(0x1A))).tap(action)
    }

    private func plantTapped() {
        if f.pomoMode {
            Store.shared.change { $0.lastTreeKind = selectedKind.rawValue }
            f.startPomodoro(f.selectedPlan, kind: selectedKind)
            return
        }
        f.start(minutes: selectedMinutes, kind: selectedKind)
    }

    private func giveUpTapped() {
        if !confirmGiveUp {
            confirmGiveUp = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { confirmGiveUp = false }
            return
        }
        confirmGiveUp = false
        f.giveUp()
    }

    // ── 2 · Pick a tree: 12 kinds, unlocked by hours of focus ──
    private var species: some View {
        let hours = f.focusedHours
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 6), spacing: 0) {
            ForEach(TreeKind.allCases, id: \.self) { kind in
                let unlocked = hours >= Double(kind.unlockHours), selected = kind == selectedKind
                let left = Self.hoursLeft(Double(kind.unlockHours) - hours)
                VStack(spacing: 0) {
                    TreeView(kind: kind, animated: unlocked, size: 56).opacity(unlocked ? 1 : 0.3)
                    Text(kind.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white).multilineTextAlignment(.center)
                        .lineLimit(2).padding(.top, 2)
                    Text(unlocked ? (selected ? "Đang chọn" : "Đã mở") : "🔒 còn \(left)").font(.system(size: 10))
                        .foregroundStyle(selected ? Theme.focus : Color.w(0x99))
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 2).padding(.top, 4).padding(.bottom, 6)
                .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Theme.focus.opacity(0x26 / 255.0) : Color.w(0x16)))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Theme.focus : .clear, lineWidth: 1.5))
                .padding(3)
                .tap {
                    guard f.isUnlocked(kind), !f.running else { return }
                    Store.shared.change { $0.lastTreeKind = kind.rawValue }
                    withAnimation { model.focusView = "plant" }
                }
                .help(unlocked ? kind.name : "\(kind.name) · mở khoá khi đủ \(kind.unlockHours) giờ tập trung (còn \(left))")
            }
        }
    }

    /// "3 giờ 20 phút", "45 phút".
    static func hoursLeft(_ hours: Double) -> String {
        let t = max(0, hours) * 60
        var h = Int(t / 60), m = Int((t - Double(h) * 60).rounded(.up))
        if m == 60 { h += 1; m = 0 }
        return h == 0 ? "\(max(1, m)) phút" : m == 0 ? "\(h) giờ" : "\(h) giờ \(m) phút"
    }

    // ── 3 · Stats ──
    private var stats: some View {
        let cal = Days.calendar, today = Days.startOfDay(model.now)
        var from = today, buckets = 7, unit = "phút / ngày"
        var labels: [Int: String] = [:]
        var bucket: (Date) -> Int = { _ in 0 }
        var to = today
        switch period {
        case "day":
            buckets = 24; unit = "phút / giờ"; labels = [0: "0h", 6: "6h", 12: "12h", 18: "18h"]
            bucket = { cal.component(.hour, from: $0) }; to = Days.add(1, to: from)
        case "month":
            from = cal.date(from: cal.dateComponents([.year, .month], from: today))!
            buckets = cal.range(of: .day, in: .month, for: today)!.count; unit = "phút / ngày"
            labels = [0: "1", 9: "10", 19: "20", buckets - 1: "\(buckets)"]
            bucket = { cal.component(.day, from: $0) - 1 }; to = cal.date(byAdding: .month, value: 1, to: from)!
        case "year":
            from = cal.date(from: cal.dateComponents([.year], from: today))!
            buckets = 12; unit = "phút / tháng"; labels = Dictionary(uniqueKeysWithValues: (0..<12).map { ($0, "T\($0 + 1)") })
            bucket = { cal.component(.month, from: $0) - 1 }; to = cal.date(byAdding: .year, value: 1, to: from)!
        default:
            from = Days.add(-(Days.iso(today) - 1), to: today)
            labels = [0: "T2", 1: "T3", 2: "T4", 3: "T5", 4: "T6", 5: "T7", 6: "CN"]
            let monday = from
            bucket = { Days.between(monday, $0) }; to = Days.add(7, to: from)
        }
        let sessions = f.between(from, to)
        var values = [Int](repeating: 0, count: buckets)
        for s in sessions where s.success { let i = bucket(s.start); if i >= 0 && i < buckets { values[i] += s.minutes } }
        let total = values.reduce(0, +), alive = sessions.filter(\.success).count, dead = sessions.count - alive
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                SegTrack {
                    ForEach([("day", "Ngày"), ("week", "Tuần"), ("month", "Tháng"), ("year", "Năm")], id: \.0) { key, label in
                        Seg(label: label, on: period == key) { period = key }
                    }
                }
                Spacer()
                Text("\(total / 60) giờ \(total % 60) phút · 🌳 \(alive)" + (dead > 0 ? " · 🥀 \(dead)" : ""))
                    .font(.system(size: 12)).foregroundStyle(Color.w(0xCC))
            }
            .padding(.bottom, 8)
            HStack(alignment: .top, spacing: 10) {
                Land(sessions: sessions).frame(height: 150).frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 0) {
                    Text(unit).font(.system(size: 10)).foregroundStyle(Color.w(0x88))
                    MinuteBars(values: values, labels: labels).frame(height: 130)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // ── 4 · Deep focus list ──
    private var deepList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Khi đang trồng cây mà mở app hoặc trang có tên dưới đây, tai thỏ sẽ nhắc bạn quay lại. Không chặn gì cả.")
                .font(.system(size: 12)).foregroundStyle(Color.w(0xCC)).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
            FlowLayout(spacing: 6) {
                ForEach(store.s.deepFocusList, id: \.self) { item in
                    HStack(spacing: 8) {
                        Text(item).font(.system(size: 12)).foregroundStyle(.white)
                        Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(Color.w(0xAA))
                            .tap { f.removeDistraction(item) }.help("Bỏ khỏi danh sách")
                    }
                    .padding(.leading, 10).padding(.trailing, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.w(0x24)))
                }
            }
            .padding(.bottom, 8)
            InputBox(placeholder: "Thêm app hoặc trang (vd: Shopee) rồi nhấn Enter", text: $deepText, focus: $deepFocused,
                     onSubmit: { f.addDistraction(deepText); deepText = "" }, onEscape: { deepText = "" })
        }
    }
}

/// A ruler you drag sideways to pick a duration (5 min – 3 h, steps of 5), like a tape measure
/// under a fixed marker; the scroll wheel works too. Port of the Windows TimeRuler.
struct TimeRuler: View {
    @Binding var minutes: Int
    var min = FocusService.minMinutes, max = FocusService.maxMinutes
    @State private var offset: Double?
    @State private var dragFrom: Double = 0
    private let step: CGFloat = 10     // px per 5 minutes

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let o = offset ?? Double(minutes)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10).fill(Color.w(0x1C))
                Canvasless(w: w, h: h, offset: o, min: min, max: max, step: step)
                RoundedRectangle(cornerRadius: 1.5).fill(.white).frame(width: 3, height: h - 8).offset(x: w / 2 - 1.5, y: 4)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if offset == nil { dragFrom = Double(minutes); offset = dragFrom }
                    let o = Swift.min(Double(max), Swift.max(Double(min), dragFrom - Double(v.translation.width / step) * 5))
                    offset = o
                    let m = Swift.min(max, Swift.max(min, Int((o / 5).rounded()) * 5))
                    if m != minutes { minutes = m }
                }
                .onEnded { _ in withAnimation(.easeOut(duration: 0.2)) { offset = nil } })
            .onScroll { dy in
                let m = Swift.min(max, Swift.max(min, minutes + (dy > 0 ? 5 : -5)))
                if m != minutes { minutes = m }
            }
        }
        .frame(height: 34)
        .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
    }
}

/// The ruler's ticks (fading towards both ends; a longer one every 30 minutes).
private struct Canvasless: View {
    let w: CGFloat, h: CGFloat, offset: Double, min: Int, max: Int, step: CGFloat

    @ViewBuilder private func tick(_ m: Int) -> some View {
        let x: CGFloat = w / 2 + CGFloat((Double(m) - offset) / 5) * step
        if x >= -2 && x <= w + 2 {
            let big: Bool = m % 30 == 0
            let height: CGFloat = big ? 14 : 7
            let width: CGFloat = big ? 2 : 1.6
            let edge: Double = Double(Swift.min(x, w - x) / 40)
            Rectangle().fill(Color.white.opacity(big ? 0xC0 / 255.0 : 0x60 / 255.0))
                .frame(width: width, height: height)
                .offset(x: x - width / 2, y: h - 6 - height)
                .opacity(Swift.min(1, Swift.max(0, edge)))
        }
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(stride(from: min, through: max, by: 5)), id: \.self) { m in tick(m) }
        }
        .frame(width: w, height: h, alignment: .topLeading)
    }
}

/// Bar chart of minutes (green bars, faint empty ones), with labels under some.
private struct MinuteBars: View {
    let values: [Int]
    let labels: [Int: String]
    var body: some View {
        let mx = Double(Swift.max(30, values.max() ?? 0)), thin = values.count > 12
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(0..<values.count, id: \.self) { i in
                VStack(spacing: 4) {
                    Spacer(minLength: 0)
                    TopRounded(top: thin ? 1.5 : 4, bottom: 1)
                        .fill(values[i] > 0 ? Theme.focus : Color.w(0x26))
                        .frame(height: values[i] > 0 ? Swift.max(3, 100 * Double(values[i]) / mx) : 2)
                        .padding(.horizontal, thin ? 0.6 : 3)
                        .help("\(values[i]) phút")
                    Text(labels[i] ?? " ").font(.system(size: 9.5)).foregroundStyle(Color.w(0x99)).fixedSize()
                        .frame(width: 1)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// An isometric patch of grass with one tree per session (withered ones for giving up). Windows: BuildLand.
private struct Land: View {
    let sessions: [FocusSession]
    struct Placed { let y: Double; let x: Double; let size: Double; let s: FocusSession }

    /// Trees on spread-out tiles (same order as Windows: by (i × 7919) mod 97).
    static func spots(n: Int, count: Int) -> [Int] {
        let keyed: [(Int, Int)] = (0..<(n * n)).map { i in ((i * 7919) % 97, i) }
        let sorted: [(Int, Int)] = keyed.sorted { a, b in a.0 != b.0 ? a.0 < b.0 : a.1 < b.1 }
        return Array(sorted.prefix(Swift.min(count, n * n)).map { $0.1 })
    }
    /// Newest first if there are too many to show; drawn back to front.
    static func place(spots: [Int], n: Int, tw: Double, th: Double, ox: Double, oy: Double, sessions: [FocusSession]) -> [Placed] {
        var out: [Placed] = []
        for (i, spot) in spots.enumerated() {
            let r: Int = spot / n, c: Int = spot % n
            let x: Double = ox + Double(c - r) * tw / 2
            let y: Double = oy + Double(c + r) * th / 2 + th / 2
            out.append(Placed(y: y, x: x, size: tw * 0.95, s: sessions[sessions.count - 1 - i]))
        }
        return out.sorted { $0.y < $1.y }
    }
    var body: some View {
        let count = sessions.count
        let n = Swift.min(12, Swift.max(4, Int((Double(Swift.max(1, count)) * 1.6).squareRoot().rounded(.up))))
        let tw = 200.0 / Double(n), th = tw / 2, ox = 100.0, oy = 30.0
        let height = oy + Double(n) * th + 14
        let spots: [Int] = Land.spots(n: n, count: count)
        let placed: [Placed] = Land.place(spots: spots, n: n, tw: tw, th: th, ox: ox, oy: oy, sessions: sessions)
        return ZStack(alignment: .topLeading) {
            Drawn { _ in
                var p = Path()
                let left = CGPoint(x: ox - Double(n) * tw / 2, y: oy + Double(n) * th / 2), bottom = CGPoint(x: ox, y: oy + Double(n) * th)
                p.addLines([left, bottom, CGPoint(x: bottom.x, y: bottom.y + 10), CGPoint(x: left.x, y: left.y + 10)]); p.closeSubpath()
                return p
            }.fill(Theme.rgb(0x4A, 0x31, 0x22))
            Drawn { _ in
                var p = Path()
                let bottom = CGPoint(x: ox, y: oy + Double(n) * th), right = CGPoint(x: ox + Double(n) * tw / 2, y: oy + Double(n) * th / 2)
                p.addLines([bottom, right, CGPoint(x: right.x, y: right.y + 10), CGPoint(x: bottom.x, y: bottom.y + 10)]); p.closeSubpath()
                return p
            }.fill(Theme.rgb(0x36, 0x24, 0x19))
            ForEach(0..<2, id: \.self) { tone in
                Drawn { _ in
                    var p = Path()
                    for r in 0..<n { for c in 0..<n where (r + c) % 2 == tone {
                        let x = ox + Double(c - r) * tw / 2, y = oy + Double(c + r) * th / 2
                        p.addLines([CGPoint(x: x, y: y), CGPoint(x: x + tw / 2, y: y + th / 2), CGPoint(x: x, y: y + th), CGPoint(x: x - tw / 2, y: y + th / 2)])
                        p.closeSubpath()
                    } }
                    return p
                }.fill(tone == 0 ? Theme.rgb(0x2F, 0x5A, 0x34) : Theme.rgb(0x35, 0x63, 0x39))
            }
            ForEach(0..<placed.count, id: \.self) { i in
                let t = placed[i]
                TreeView(kind: t.s.treeKind, dead: !t.s.success, animated: false, size: t.size)
                    .offset(x: t.x - t.size / 2, y: t.y - t.size * 1.02)
            }
            if count == 0 {
                Text("Chưa có cây nào").font(.system(size: 11)).foregroundStyle(Color.w(0xCC)).offset(x: 62, y: oy + Double(n) * th / 2 - 8)
            }
        }
        .frame(width: 200, height: height, alignment: .topLeading)
        .scaleEffect(min(150 / height, 1.4), anchor: .center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Scroll-wheel steps on a view (the ruler).
extension View {
    func onScroll(_ action: @escaping (CGFloat) -> Void) -> some View { background(ScrollCatcher(action: action)) }
}
private struct ScrollCatcher: NSViewRepresentable {
    let action: (CGFloat) -> Void
    func makeNSView(context: Context) -> NSView { let v = WheelView(); v.action = action; return v }
    func updateNSView(_ v: NSView, context: Context) { (v as? WheelView)?.action = action }
    final class WheelView: NSView {
        var action: ((CGFloat) -> Void)?
        private var acc: CGFloat = 0
        override func scrollWheel(with e: NSEvent) {
            acc += e.scrollingDeltaY + e.scrollingDeltaX
            if abs(acc) >= 6 { action?(acc); acc = 0 }
        }
    }
}

/// A bar with rounder top corners than bottom ones (Windows: CornerRadius(4,4,1,1)).
struct TopRounded: Shape {
    var top: CGFloat, bottom: CGFloat
    func path(in r: CGRect) -> Path {
        let t = min(top, r.width / 2, r.height / 2), b = min(bottom, r.width / 2, r.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY - b))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + t))
        p.addQuadCurve(to: CGPoint(x: r.minX + t, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - t, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + t), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.maxX - b, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - b), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
