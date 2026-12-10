import SwiftUI

/// Open: the Windows panel, measured from its XAML — 620 wide, padding 10·10·14·12, a 44 pt
/// column on the left (Mây on top, the tab icons under her), the status row beside the notch,
/// the tab below with its own height.
struct ExpandedView: View {
    @EnvironmentObject var model: IslandModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.frame(height: model.headerHeight)
            HStack(alignment: .top, spacing: 0) {
                sidebar.frame(width: 44, alignment: .leading).padding(.top, 2)
                Group {
                    switch model.tab {
                    case .music: MusicTab()
                    case .focus: FocusTab()
                    case .clipboard: ClipboardTab()
                    case .deadlines: DeadlinesTab()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: IslandModel.contentHeight, maxHeight: IslandModel.contentHeight, alignment: .topLeading)
                .transition(.opacity)
            }
            .padding(.top, 6)
        }
        .padding(.leading, 10).padding(.trailing, 14).padding(.bottom, 12)
    }

    // ── Status row, left and right of the notch ──
    private var header: some View {
        HStack(spacing: 0) {
            MayCat(mood: model.catMood, size: 24)
                .frame(width: 44, alignment: .center)
                .padding(.trailing, 2)
                .help(model.catMood.caption)
            Text(VN.time.string(from: model.now))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).monospacedDigit()
            if let b = model.battery {
                HStack(spacing: 5) {
                    Image(systemName: b.charging ? "battery.100percent.bolt" : b.percent <= 20 ? "battery.25percent" : b.percent <= 60 ? "battery.50percent" : "battery.75percent")
                        .font(.system(size: 13)).foregroundStyle(b.percent <= 20 && !b.charging ? Theme.danger : Color.white.opacity(0.8))
                    Text("\(b.percent)%").font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.8)).monospacedDigit()
                }
                .padding(.leading, 12)
            }
            Spacer(minLength: model.hasNotch ? model.notchSize.width + 16 : 12)
            HStack(spacing: 2) {
                quick(model.pinned ? "pin.fill" : "pin", on: model.pinned, tint: Theme.timer,
                      help: model.pinned ? "Đang giữ im · bấm để thả" : "Giữ im Dynamic: bảng không tự đóng khi chuột rời đi") { model.pinned.toggle() }
                quick(model.micMuted ? "mic.slash.fill" : "mic.fill", on: model.micMuted, tint: Theme.danger,
                      help: model.micMuted ? "Micro đang tắt · bấm để bật" : "Micro đang bật · bấm để tắt") { model.toggleMic() }
                quick("camera.viewfinder", help: "Chụp một vùng màn hình (vào Copy)") { model.expanded = false; SystemInfo.screenshot() }
                quick("lock.fill", help: "Tắt màn hình (khoá máy)") { SystemInfo.lock() }
            }
        }
    }

    private func quick(_ symbol: String, on: Bool = false, tint: Color = .white, help: String, action: @escaping () -> Void) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(on ? tint : Color.white.opacity(0.8))
            .frame(width: 28, height: 26)
            .background(Capsule().fill(on ? tint.opacity(0.22) : .clear))
            .tap(action)
            .help(help)
    }

    // ── Tab icons: each in its colour, the open one bright on a tint of it ──
    private var sidebar: some View {
        VStack(spacing: 1) {
            ForEach(IslandTab.allCases) { tab in
                let on = model.tab == tab
                Image(systemName: tab.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tab.tint.opacity(on ? 1 : 0.63))
                    .opacity(on ? 1 : 0.8)
                    .frame(width: 32, height: 26)
                    .background(RoundedRectangle(cornerRadius: 12).fill(on ? tab.tint.opacity(0.2) : .clear))
                    .tap { withAnimation(.easeOut(duration: 0.18)) { model.tab = tab } }
                    .help(tab.title)
            }
        }
        .padding(.horizontal, 2).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0x14 / 255.0)))
    }
}

// ── Nhạc ── (Windows: 96 pt cover with shadow · title 16 · artist · app · wavy bar · controls · volume)
struct MusicTab: View {
    @EnvironmentObject var model: IslandModel

    var body: some View {
        if let t = model.music.track {
            HStack(alignment: .center, spacing: 16) {
                Artwork(image: model.music.artwork, size: 96, radius: 18)
                    .softShadow(0.45, radius: 9, y: 5)
                VStack(alignment: .leading, spacing: 0) {
                    Text(t.title).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        .frame(height: 22, alignment: .leading)
                    (Text(t.artist.isEmpty ? "" : t.artist).foregroundColor(Color.white.opacity(0.8))
                     + Text(t.artist.isEmpty ? t.appName : " · \(t.appName)").foregroundColor(Color.white.opacity(0.53)))
                        .font(.system(size: 12.5)).lineLimit(1).padding(.top, 1)
                    HStack(spacing: 0) {
                        Text(clock(t.position)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.white.opacity(0.73))
                            .frame(width: 34, alignment: .leading)
                        WavySeekBar(progress: t.duration > 0 ? t.position / t.duration : 0, playing: t.playing)
                            .overlay(GeometryReader { g in
                                Color.clear.contentShape(Rectangle())
                                    .gesture(DragGesture(minimumDistance: 0).onEnded { v in
                                        model.music.seek(to: Double(v.location.x / max(1, g.size.width)))
                                    })
                            })
                            .help("Bấm để tua")
                            .padding(.leading, 2).padding(.trailing, 6)
                        Text(clock(t.duration)).font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.white.opacity(0.73))
                            .frame(width: 34, alignment: .trailing)
                    }
                    .padding(.top, 6)
                    HStack(spacing: 0) {
                        control("backward.fill", help: "Bài trước") { model.music.previous() }
                        Image(systemName: t.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.rgb(0x14, 0x20, 0x2A))
                            .frame(width: 38, height: 38).background(Circle().fill(.white))
                            .tap { model.music.playPause() }
                            .help("Phát / Tạm dừng")
                            .padding(.horizontal, 4)
                        control("forward.fill", help: "Bài tiếp") { model.music.next() }
                        Spacer(minLength: 8)
                        HStack(spacing: 6) {
                            Image(systemName: model.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.73))
                                .tap { model.setVolume(model.volume == 0 ? 50 : 0) }
                            ThinSlider(value: Binding(get: { Double(model.volume) / 100 }, set: { model.setVolume(Int(($0 * 100).rounded())) }))
                            Text("\(model.volume)").font(.system(size: 11)).monospacedDigit().foregroundStyle(Color.white.opacity(0.73))
                                .frame(width: 24, alignment: .trailing)
                        }
                        .frame(width: 118)
                    }
                    .padding(.top, 2).padding(.leading, -6)
                }
            }
            .padding(.leading, 6).padding(.trailing, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            EmptyNote(symbol: "music.note", title: "Chưa có nhạc",
                      text: "Phát nhạc ở bất kỳ đâu (Edge, Chrome, Safari, YouTube, Spotify, Apple Music…) là bài hát hiện ở đây.")
        }
    }

    private func control(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.white.opacity(0.87))
            .frame(width: 38, height: 34).tap(action).help(help)
    }
}

struct EmptyNote: View {
    let symbol: String, title: String, text: String
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(Theme.faint)
            Text(title).font(Theme.font(13, .semibold)).foregroundStyle(.white.opacity(0.85))
            Text(text).font(Theme.font(11.5)).foregroundStyle(Theme.dim).multilineTextAlignment(.center).frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// ── Trồng cây ── (the full Windows version — tree drawings, garden, stats — comes next)
struct FocusTab: View {
    @EnvironmentObject var model: IslandModel
    private var f: FocusService { model.focus }

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle().fill(RadialGradient(colors: [Theme.focus.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 70))
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 6)
                Circle().trim(from: 0, to: CGFloat(f.running ? f.progress : 0))
                    .stroke(f.resting ? Theme.timer : Theme.focus, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Tree(growth: f.running && !f.resting ? f.progress : 1).frame(width: 58, height: 58)
            }
            .frame(width: 118, height: 118)

            VStack(alignment: .leading, spacing: 8) {
                if f.running {
                    Text(clock(f.remaining)).font(Theme.digits(34, .bold)).foregroundStyle(.white)
                    Text(f.resting ? "Nghỉ ngơi · xong phiên \(f.round)/\(FocusService.rounds)"
                                   : (f.pomodoro ? "Phiên \(f.round)/\(FocusService.rounds) · đang trồng cây" : "Đang trồng cây · đừng bỏ cuộc nhé"))
                        .font(Theme.font(12)).foregroundStyle(Theme.dim)
                    HStack {
                        if f.resting { PillButton(title: "Học tiếp luôn") { f.skipRest() } }
                        PillButton(title: f.resting ? "Dừng" : "Bỏ cuộc", fill: Theme.danger.opacity(0.22), ink: Theme.rgb(0xFF, 0x8A, 0x84)) { f.stop() }
                    }
                } else {
                    Segments(items: [(false, "Tự do"), (true, "Pomodoro")],
                             selection: Binding(get: { f.pomodoro }, set: { f.pomodoro = $0 }))
                    if f.pomodoro {
                        HStack(spacing: 6) {
                            ForEach(FocusService.plans) { p in
                                VStack(spacing: 0) {
                                    Text(p.name).font(Theme.font(11.5, .semibold))
                                    Text("\(p.study)·\(p.rest)").font(Theme.digits(10, .medium)).opacity(0.7)
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 9).fill(f.plan == p ? Theme.focus.opacity(0.35) : Color.white.opacity(0.08)))
                                .overlay(RoundedRectangle(cornerRadius: 9).stroke(f.plan == p ? Theme.focus : .clear, lineWidth: 1))
                                .tap { f.plan = p }
                            }
                        }
                    } else {
                        Text("\(f.minutes) phút").font(Theme.digits(28, .bold)).foregroundStyle(.white)
                        ThinSlider(value: Binding(get: { Double(f.minutes - 5) / 175 }, set: { f.minutes = 5 + Int(($0 * 175 / 5).rounded()) * 5 }),
                                   tint: Theme.focus).frame(width: 240)
                    }
                    PillButton(title: f.pomodoro ? "Bắt đầu Pomodoro" : "Trồng cây", ink: Theme.rgb(0x10, 0x30, 0x1F)) { f.start() }
                    Text("Đã trồng \(f.trees) cây · \(f.totalMinutes / 60) giờ \(f.totalMinutes % 60) phút tập trung")
                        .font(Theme.font(11)).foregroundStyle(Theme.faint)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }
}

/// A small tree that grows with the timer (to be replaced by the Windows tree drawings).
struct Tree: View {
    var growth: Double
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let k = CGFloat(max(0.15, growth))
            ZStack(alignment: .bottom) {
                Capsule().fill(Theme.rgb(0x6B, 0x45, 0x2A)).frame(width: w * 0.08, height: h * 0.45 * k)
                Circle().fill(Theme.rgb(0x2F, 0x8F, 0x46)).frame(width: w * 0.62 * k, height: w * 0.62 * k).offset(y: -h * 0.38 * k)
                Circle().fill(Theme.rgb(0x52, 0xC0, 0x66)).frame(width: w * 0.4 * k, height: w * 0.4 * k).offset(x: -w * 0.08 * k, y: -h * 0.48 * k)
            }
            .frame(width: w, height: h, alignment: .bottom)
        }
    }
}

// ── Copy ──
struct ClipboardTab: View {
    @EnvironmentObject var model: IslandModel
    @State private var copied: UUID?

    var body: some View {
        if model.clipboard.items.isEmpty {
            EmptyNote(symbol: "doc.on.clipboard", title: "Chưa copy gì", text: "Những gì bạn copy (chữ và ảnh) sẽ hiện ở đây. Bấm vào một mục để copy lại, kéo để thả ra chỗ khác.")
        } else {
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 5) {
                    ForEach(model.clipboard.items) { item in row(item) }
                }
            }
        }
    }

    private func row(_ item: ClipItem) -> some View {
        HStack(spacing: 10) {
            if let d = item.image, let img = NSImage(data: d) {
                Image(nsImage: img).resizable().scaledToFill().frame(width: 46, height: 32).clipShape(RoundedRectangle(cornerRadius: 6))
                Text("Ảnh").font(Theme.font(12)).foregroundStyle(Theme.dim)
            } else {
                Text(item.text ?? "").font(Theme.font(12)).foregroundStyle(.white).lineLimit(2)
            }
            Spacer()
            if copied == item.id { Text("Đã chép").font(Theme.font(10.5, .semibold)).foregroundStyle(Theme.focus) }
            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.faint)
                .padding(4).contentShape(Rectangle()).tap { model.clipboard.remove(item) }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(copied == item.id ? 0.14 : 0.07)))
        .contentShape(Rectangle())
        .tap {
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

// ── Hạn chót ── (the Windows Lịch học / exams / notes come in step 4)
struct DeadlinesTab: View {
    @EnvironmentObject var model: IslandModel
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.deadlines)
                TextField("Nộp báo cáo PRO 15/12 17h · Thi PE mai 7h30 · Enter để thêm", text: $text)
                    .textFieldStyle(.plain).font(Theme.font(12)).foregroundStyle(.white)
                    .focused($focused)
                    .onChange(of: focused) { model.typing = $0 }
                    .onSubmit {
                        problem = model.deadlines.add(text)
                        if problem == nil { text = "" }
                    }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.08)))
            if let problem { Text(problem).font(Theme.font(11)).foregroundStyle(Theme.timer) }

            if model.deadlines.items.isEmpty {
                EmptyNote(symbol: "calendar.badge.clock", title: "Chưa có hạn chót", text: "Gõ ở ô trên. Tai thỏ sẽ nhắc trước 1 ngày, 1 giờ và lúc đến hạn.")
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 5) { ForEach(model.deadlines.items) { d in row(d) } }
                }
            }
        }
    }

    private func row(_ d: Deadline) -> some View {
        let left = d.due.timeIntervalSince(model.now)
        let colour: Color = left < 3_600 ? Theme.danger : left < 86_400 ? Theme.timer : (d.isExam ? Theme.clipboard : Theme.deadlines)
        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(colour).frame(width: 4, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(d.title).font(Theme.font(12.5, .semibold)).foregroundStyle(.white).lineLimit(1).strikethrough(left < 0)
                Text(VN.day.string(from: d.due))
                    .font(Theme.font(10.5)).foregroundStyle(Theme.dim)
            }
            Spacer()
            Text(DeadlineService.left(d.due, now: model.now))
                .font(Theme.font(11, .semibold)).foregroundStyle(colour)
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(Capsule().fill(colour.opacity(0.18)))
            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.faint)
                .padding(4).contentShape(Rectangle()).tap { model.deadlines.remove(d) }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.07)))
    }
}
