import SwiftUI

/// Open: tabs down the left, the tab's content on the right.
struct ExpandedView: View {
    @EnvironmentObject var model: IslandModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 6) {
                ForEach(IslandTab.allCases) { tab in
                    Button { withAnimation(.easeOut(duration: 0.18)) { model.tab = tab } } label: {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(model.tab == tab ? tab.tint : Color.white.opacity(0.55))
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 10).fill(model.tab == tab ? tab.tint.opacity(0.18) : Color.clear))
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
                Spacer()
                Button { model.pinned.toggle() } label: {
                    Image(systemName: model.pinned ? "pin.fill" : "pin")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(model.pinned ? Color.orange : Color.white.opacity(0.5))
                        .frame(width: 34, height: 28)
                }
                .buttonStyle(.plain)
                .help(model.pinned ? "Đang giữ im · bấm để thả" : "Giữ im Dynamic: bảng không tự đóng")
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.06)))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(model.tab.title).font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                    Spacer()
                    Text(model.now, format: .dateTime.hour().minute()).font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.6))
                }
                Group {
                    switch model.tab {
                    case .music: MusicTab()
                    case .focus: FocusTab()
                    case .clipboard: ClipboardTab()
                    case .deadlines: DeadlinesTab()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }
}

// ── Nhạc ──
struct MusicTab: View {
    @EnvironmentObject var model: IslandModel

    var body: some View {
        if let t = model.music.track {
            HStack(spacing: 14) {
                Artwork(url: t.artworkURL, size: 104)
                VStack(alignment: .leading, spacing: 6) {
                    Text(t.title).font(.system(size: 16, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                    Text(t.artist).font(.system(size: 13)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                    if t.duration > 0 {
                        ProgressView(value: min(t.position, t.duration), total: t.duration).tint(.white)
                        HStack {
                            Text(clock(t.position)); Spacer(); Text(clock(t.duration))
                        }
                        .font(.system(size: 10.5).monospacedDigit()).foregroundStyle(.white.opacity(0.5))
                    }
                    HStack(spacing: 26) {
                        control("backward.fill") { model.music.previous() }
                        control(t.playing ? "pause.fill" : "play.fill", size: 22) { model.music.playPause() }
                        control("forward.fill") { model.music.next() }
                    }
                    .frame(maxWidth: .infinity)
                    Text("từ \(t.app == "Music" ? "Apple Music" : t.app)").font(.system(size: 10)).foregroundStyle(.white.opacity(0.35))
                }
            }
        } else {
            empty("music.note", "Chưa có nhạc", "Mở Spotify hoặc Apple Music và phát một bài. Lần đầu macOS sẽ hỏi cho phép điều khiển, bấm OK nhé.")
        }
    }

    private func control(_ symbol: String, size: CGFloat = 16, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: size, weight: .bold)).foregroundStyle(.white) }
            .buttonStyle(.plain)
    }
}

func empty(_ symbol: String, _ title: String, _ text: String) -> some View {
    VStack(spacing: 6) {
        Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(.white.opacity(0.35))
        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
        Text(text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5)).multilineTextAlignment(.center).frame(maxWidth: 380)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
}

// ── Trồng cây ──
struct FocusTab: View {
    @EnvironmentObject var model: IslandModel
    private var f: FocusService { model.focus }

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 8)
                Circle().trim(from: 0, to: CGFloat(f.running ? f.progress : 0))
                    .stroke(f.resting ? Color.orange : Color.green, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Tree(growth: f.running && !f.resting ? f.progress : 1)
                    .frame(width: 60, height: 60)
            }
            .frame(width: 118, height: 118)

            VStack(alignment: .leading, spacing: 8) {
                if f.running {
                    Text(clock(f.remaining)).font(.system(size: 30, weight: .bold).monospacedDigit()).foregroundStyle(.white)
                    Text(f.resting ? "Nghỉ ngơi · phiên \(f.round)/\(FocusService.rounds) xong"
                                   : (f.pomodoro ? "Phiên \(f.round)/\(FocusService.rounds) · đang trồng cây" : "Đang trồng cây · đừng bỏ cuộc nhé"))
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                    HStack {
                        if f.resting { pill("Học tiếp luôn", .white, .black) { f.skipRest() } }
                        pill(f.resting ? "Dừng" : "Bỏ cuộc", Color.red.opacity(0.25), Color(red: 1, green: 0.55, blue: 0.5)) { f.stop() }
                    }
                } else {
                    Picker("", selection: Binding(get: { f.pomodoro }, set: { f.pomodoro = $0 })) {
                        Text("Tự do").tag(false)
                        Text("Pomodoro").tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 200)

                    if f.pomodoro {
                        HStack(spacing: 6) {
                            ForEach(FocusService.plans) { p in
                                Button { f.plan = p } label: {
                                    VStack(spacing: 0) {
                                        Text(p.name).font(.system(size: 11.5, weight: .semibold))
                                        Text("\(p.study)·\(p.rest)").font(.system(size: 10)).opacity(0.7)
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 9).padding(.vertical, 4)
                                    .background(RoundedRectangle(cornerRadius: 9).fill(f.plan == p ? Color.green.opacity(0.35) : Color.white.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        HStack {
                            Slider(value: Binding(get: { Double(f.minutes) }, set: { f.minutes = Int($0 / 5) * 5 }), in: 5...180)
                                .frame(width: 200).tint(.green)
                            Text("\(f.minutes) phút").font(.system(size: 12, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
                        }
                    }
                    pill(f.pomodoro ? "Bắt đầu Pomodoro" : "Trồng cây", .white, Color(red: 0.06, green: 0.19, blue: 0.12)) { f.start() }
                    Text("Đã trồng \(f.trees) cây · \(f.totalMinutes / 60) giờ \(f.totalMinutes % 60) phút tập trung")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                }
            }
            Spacer(minLength: 0)
        }
    }
}

func pill(_ title: String, _ bg: Color, _ fg: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .background(Capsule().fill(bg))
    }
    .buttonStyle(.plain)
}

/// A small tree that grows with the timer.
struct Tree: View {
    var growth: Double
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let k = CGFloat(max(0.15, growth))
            ZStack(alignment: .bottom) {
                Capsule().fill(Color(red: 0.45, green: 0.3, blue: 0.18))
                    .frame(width: w * 0.08, height: h * 0.45 * k)
                Circle().fill(Color(red: 0.2, green: 0.62, blue: 0.3))
                    .frame(width: w * 0.62 * k, height: w * 0.62 * k)
                    .offset(y: -h * 0.38 * k)
                Circle().fill(Color(red: 0.32, green: 0.75, blue: 0.4))
                    .frame(width: w * 0.4 * k, height: w * 0.4 * k)
                    .offset(x: -w * 0.08 * k, y: -h * 0.48 * k)
            }
            .frame(width: w, height: h, alignment: .bottom)
            .animation(.easeOut(duration: 0.6), value: growth)
        }
    }
}

// ── Copy ──
struct ClipboardTab: View {
    @EnvironmentObject var model: IslandModel
    @State private var copied: UUID?

    var body: some View {
        if model.clipboard.items.isEmpty {
            empty("doc.on.clipboard", "Chưa copy gì", "Những gì bạn copy (chữ và ảnh) sẽ hiện ở đây. Bấm vào một mục để copy lại.")
        } else {
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(model.clipboard.items) { item in row(item) }
                }
            }
        }
    }

    private func row(_ item: ClipItem) -> some View {
        HStack(spacing: 10) {
            if let d = item.image, let img = NSImage(data: d) {
                Image(nsImage: img).resizable().scaledToFill().frame(width: 44, height: 30).clipShape(RoundedRectangle(cornerRadius: 5))
                Text("Ảnh").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
            } else {
                Text(item.text ?? "").font(.system(size: 12)).foregroundStyle(.white).lineLimit(2)
            }
            Spacer()
            if copied == item.id {
                Text("Đã chép").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.green)
            }
            Button { model.clipboard.remove(item) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.4))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(copied == item.id ? 0.14 : 0.06)))
        .contentShape(Rectangle())
        .onTapGesture {
            model.clipboard.copy(item)
            copied = model.clipboard.items.first?.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = nil }
        }
        .onDrag {
            if let t = item.text { return NSItemProvider(object: t as NSString) }
            if let d = item.image, let img = NSImage(data: d) { return NSItemProvider(object: img) }
            return NSItemProvider()
        }
    }
}

// ── Hạn chót ──
struct DeadlinesTab: View {
    @EnvironmentObject var model: IslandModel
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Nộp báo cáo PRO 15/12 17h · Thi PE mai 7h30 · Enter để thêm", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.08)))
                .focused($focused)
                .onChange(of: focused) { model.typing = $0 }
                .onSubmit {
                    problem = model.deadlines.add(text)
                    if problem == nil { text = "" }
                }
            if let problem { Text(problem).font(.system(size: 11)).foregroundStyle(.orange) }

            if model.deadlines.items.isEmpty {
                empty("calendar.badge.clock", "Chưa có hạn chót", "Gõ ở ô trên. Tai thỏ sẽ nhắc trước 1 ngày, 1 giờ và lúc đến hạn.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(model.deadlines.items) { d in row(d) }
                    }
                }
            }
        }
    }

    private func row(_ d: Deadline) -> some View {
        let left = d.due.timeIntervalSince(model.now)
        let colour: Color = left < 3_600 ? .red : left < 86_400 ? .orange : (d.isExam ? .blue : .purple)
        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(colour).frame(width: 4, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(d.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    .strikethrough(left < 0)
                Text(d.due, format: .dateTime.weekday(.abbreviated).day().month(.twoDigits).hour().minute())
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            Text(DeadlineService.left(d.due, now: model.now))
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(colour)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().fill(colour.opacity(0.18)))
            Button { model.deadlines.remove(d) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.4))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.06)))
    }
}
