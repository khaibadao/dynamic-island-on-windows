import SwiftUI
import AppKit
import IslandCore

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
                    .zIndex(1)   // nothing a tab draws past its edge can cover the tab icons
                Group {
                    switch model.tab {
                    case .music: MusicTab()
                    case .focus: FocusTab()
                    case .notifications: NotificationsTab()
                    case .clipboard: ClipboardTab()
                    case .deadlines: DeadlinesTab()
                    case .schedule: ScheduleTab()
                    }
                }
                .fixedSize(horizontal: false, vertical: model.tab != .music)
                .background(GeometryReader { g in Color.clear.preference(key: ContentHeightKey.self, value: g.size.height) })
                .frame(maxWidth: .infinity, minHeight: IslandModel.minContentHeight, maxHeight: IslandModel.maxContentHeight, alignment: .topLeading)
                .transition(.opacity)
            }
            .padding(.top, 6)
        }
        .padding(.leading, 10).padding(.trailing, 14).padding(.bottom, 12)
        // Nhạc stretches to the space it's given, so coming back from a taller tab it kept that
        // height: back to its own size each time it's opened.
        .onChange(of: model.tab) { t in
            if t == .music { withAnimation(.easeOut(duration: 0.2)) { model.contentHeight = IslandModel.minContentHeight } }
        }
        .onPreferenceChange(ContentHeightKey.self) { h in
            let v = model.tab == .music ? IslandModel.minContentHeight : h
            if abs(v - model.contentHeight) > 0.5 { withAnimation(.easeOut(duration: 0.2)) { model.contentHeight = v } }
        }
        // A timetable file or picture dragged over the open panel goes to Lịch học
        .onDrop(of: [.fileURL, .image], isTargeted: Binding(get: { false }, set: { over in
            if over && model.tab != .schedule { model.tab = .schedule; model.scheduleImportRequest += 1 }
        })) { _ in false }
    }

    // ── Status row, left and right of the notch ──
    /// Each side of the notch gets an equal half; what's in it sits in the middle of its half,
    /// so the gap at the outer edge matches the gap at the notch (nothing runs under it).
    private var halfWidths: (CGFloat, CGFloat) {
        let w: CGFloat = model.expandedSize.width / 2
        let notch: CGFloat = model.hasNotch ? model.notchSize.width / 2 + 6 : 6
        return (w - 10 - notch, w - 14 - notch)
    }

    private var header: some View {
        let (lw, rw) = halfWidths
        return HStack(spacing: 0) {
            leftStatus.frame(width: lw, alignment: .center)
            Spacer(minLength: 0)
            rightButtons.frame(width: rw, alignment: .center)
        }
    }

    private var leftStatus: some View {
        HStack(spacing: 0) {
            Group {
                if model.bellyUp && !model.inCall { CatBelly(size: 26 * model.catGrowth) }
                else { MayCat(mood: model.catMood, size: 24 * model.catGrowth) }
            }
                .frame(width: 30, height: 30, alignment: .center)
                .contentShape(Rectangle())
                // pointer on her → she rolls over for a belly rub (only her own box: a wider
                // invisible hover area sat over the first tab icon and took its clicks)
                .onHover { over in if model.bellyUp != over { model.bellyUp = over } }
                .onTapGesture { model.bellyUp = false; model.moodFor(.happy, seconds: 2.5) }   // a pat on the head
                .padding(.trailing, 4)
                .help(model.catTooltip)
            Text(VN.time.string(from: model.now))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).monospacedDigit()
                .lineLimit(1).fixedSize()
            if let b = model.battery {
                HStack(spacing: 4) {
                    Image(systemName: b.charging ? "battery.100percent.bolt" : b.percent <= 20 ? "battery.25percent" : b.percent <= 60 ? "battery.50percent" : "battery.75percent")
                        .font(.system(size: 13)).foregroundStyle(b.percent <= 20 && !b.charging ? Theme.danger : Color.white.opacity(0.8))
                    Text("\(b.percent)%").font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.8)).monospacedDigit()
                        .lineLimit(1).fixedSize()   // never broken into "1 / 0…"
                }
                .fixedSize()
                .padding(.leading, 9)
            }
            if let h = model.headsets.first {
                HStack(spacing: 4) {
                    Image(systemName: h.name.lowercased().contains("airpods") ? "airpodspro" : "headphones").font(.system(size: 12))
                    Text(model.headsets.count == 1 ? "\(h.percent)%" : "\(h.percent)% +\(model.headsets.count - 1)").font(.system(size: 12)).monospacedDigit()
                        .lineLimit(1).fixedSize()
                }
                .fixedSize()
                .foregroundStyle(Color.white.opacity(0.8))
                .padding(.leading, 9)
                .help(model.headsets.map { "\($0.name): \($0.percent)%" }.joined(separator: "\n"))
            }
        }
    }

    private var rightButtons: some View {
            HStack(spacing: 2) {
                quick(model.pinned ? "pin.fill" : "pin", on: model.pinned, tint: Theme.timer,
                      help: model.pinned ? "Đang giữ im · bấm để thả" : "Giữ im Dynamic: bảng không tự đóng khi chuột rời đi") { model.pinned.toggle() }
                quick("headphones", help: "Chuyển loa / tai nghe (đang: \(AudioDevices.currentName))") { model.nextOutput() }
                quick(model.micMuted ? "mic.slash.fill" : "mic.fill", on: model.micMuted, tint: Theme.danger,
                      help: model.micMuted ? "Micro đang tắt · bấm để bật" : "Micro đang bật · bấm để tắt") { model.toggleMic() }
                quick(model.doNotDisturb ? "moon.fill" : "moon", on: model.doNotDisturb, tint: Color(hex: "#8E7CFF"),
                      help: model.doNotDisturb ? "Không làm phiền: BẬT · tai thỏ không tự thả tin xuống" : "Không làm phiền: tắt") { model.toggleDnd() }
                quick("camera.viewfinder", help: "Chụp một vùng màn hình (vào Copy)") {
                    model.expanded = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { SystemInfo.screenshot() }
                }
                quick("lock.fill", help: "Khoá máy") { model.expanded = false; SystemInfo.lock() }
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
            ForEach(IslandTab.visible) { tab in
                SideTabButton(tab: tab, on: model.tab == tab) {
                    withAnimation(.easeOut(duration: 0.18)) { model.tab = tab }
                }
            }
        }
        .padding(.horizontal, 2).padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0x14 / 255.0)))
    }
}

/// A tab icon in the side bar. Pointer on it (Windows: a faint white rounded block behind a
/// tab that isn't open): the block fades in, the icon brightens and grows a little, the hand
/// cursor shows, and its name appears after a moment.
struct SideTabButton: View {
    let tab: IslandTab
    let on: Bool
    let action: () -> Void
    /// Pictures: drawn as if the pointer were on it.
    var previewHover = false
    @State private var hovering = false
    private var hover: Bool { hovering || previewHover }

    var body: some View {
        Image(systemName: tab.symbol)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tab.tint.opacity(on || hover ? 1 : 0.63))
            .opacity(on || hover ? 1 : 0.8)
            .scaleEffect(hover && !on ? 1.12 : 1)
            .frame(width: 32, height: 24)
            // the tab's own colour (pink for Nhạc, green for Trồng cây…), lighter than the open tab's,
            // with a soft glow of the same colour
            .background(RoundedRectangle(cornerRadius: 12)
                .fill(on ? tab.tint.opacity(0.2) : tab.tint.opacity(hover ? 0.17 : 0))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(tab.tint.opacity(hover && !on ? 0.3 : 0), lineWidth: 1)))
            .shadow(color: tab.tint.opacity(hover && !on && !Theme.noGPU ? 0.45 : 0), radius: 6)
            .contentShape(Rectangle())
            .onHover { h in
                withAnimation(.easeOut(duration: 0.15)) { hovering = h }
                if h { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
            .onDisappear { if hovering { NSCursor.pop(); hovering = false } }
            .tap(action)
            .help(tab.title)
    }
}

// ── Nhạc ── (Windows: 96 pt cover with shadow · title 16 · artist · app · wavy bar · controls · volume)
struct MusicTab: View {
    @EnvironmentObject var model: IslandModel

    var body: some View {
        if let t = model.music.track {
            HStack(spacing: 0) {
                player(t).frame(width: model.lyricsShown ? 560 : nil)
                if model.lyricsShown { LyricsPane().frame(width: 300).padding(.leading, 4).padding(.trailing, 8).padding(.vertical, 8) }
            }
        } else {
            VStack(spacing: 0) {
                Image(systemName: "music.note").font(.system(size: 24)).foregroundStyle(Color.w(0x88))
                    .frame(width: 56, height: 56).background(RoundedRectangle(cornerRadius: 16).fill(Color.w(0x1A))).padding(.top, 8)
                Text("Chưa có nhạc đang phát").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Color.w(0xCC)).padding(.top, 10).padding(.bottom, 2)
                Text("Mở Spotify, YouTube hay app nhạc bất kỳ, bài hát sẽ hiện ở đây").font(.system(size: 11.5)).foregroundStyle(Color.w(0x88)).padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private func player(_ t: Track) -> some View {
            HStack(alignment: .center, spacing: 16) {
                Artwork(image: model.music.artwork, size: 96, radius: 18)
                    .softShadow(0.45, radius: 9, y: 5)
                VStack(alignment: .leading, spacing: 0) {
                    Marquee(text: t.title, font: .systemFont(ofSize: 16, weight: .semibold)).frame(height: 22)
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
                        Image(systemName: "quote.bubble").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Store.shared.s.lyricsOpen ? Color.white : Color.w(0xBB))
                            .frame(width: 34, height: 30)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Store.shared.s.lyricsOpen ? Color.w(0x30) : .clear))
                            .tap { withAnimation(.easeOut(duration: 0.26)) { Store.shared.change { $0.lyricsOpen.toggle() } } }
                            .help("Lời bài hát")
                            .padding(.leading, 4)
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

struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Long song names scroll from right to left (40 px a second, after 1.5 s), like on Windows.
struct Marquee: View {
    let text: String
    let font: NSFont
    var body: some View {
        GeometryReader { g in
            let full = (text as NSString).size(withAttributes: [.font: font]).width
            if full <= g.size.width {
                Text(text).font(Font(font)).foregroundStyle(.white).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                let gap = "          "
                let cycle = ((text + gap) as NSString).size(withAttributes: [.font: font]).width
                TimelineView(.animation(minimumInterval: 1 / 30)) { ctx in
                    let t = max(0, AnimClock.t(ctx.date) - MarqueeClock.start(text))
                    let x = t < 1.5 ? 0 : -((t - 1.5) * 40).truncatingRemainder(dividingBy: Double(cycle))
                    Text(text + gap + text).font(Font(font)).foregroundStyle(.white).fixedSize().offset(x: CGFloat(x))
                }
                .frame(width: g.size.width, alignment: .leading)
                .clipped()
            }
        }
        // The scrolling title is drawn wider than its box and slides left over the cover and the
        // tab icons; .clipped() hides that but doesn't stop it catching clicks, which is why the
        // tab icons couldn't be clicked on Nhạc. The title takes no clicks at all.
        .allowsHitTesting(false)
    }
}

/// When each title started showing (so a new song starts from the beginning).
enum MarqueeClock {
    private static var started: [String: TimeInterval] = [:]
    static func start(_ text: String) -> TimeInterval {
        if let s = started[text] { return s }
        let now = AnimClock.t(Date())
        if started.count > 20 { started.removeAll() }
        started[text] = now
        return now
    }
}

/// Synced lyrics next to the player, like Spotify: the line being sung bright and kept in the
/// middle, the rest dim; click a line to jump there. Plain lyrics are shown as text.
struct LyricsPane: View {
    @EnvironmentObject var model: IslandModel
    @State private var lyrics: Lyrics? = LyricsPane.preset
    @State private var key = LyricsPane.preset == nil ? "" : LyricsPane.presetKey
    /// Pictures: sample lines instead of a lookup.
    static var preset: Lyrics?
    static var presetKey = ""

    var body: some View {
        let t = model.music.track
        let k = "\(t?.title ?? "")|\(t?.artist ?? "")"
        ZStack {
            if let l = lyrics, !l.lines.isEmpty {
                let pos = (t?.position ?? 0) + 0.25
                let idx = l.synced ? (l.lines.lastIndex { $0.time <= pos } ?? -1) : -1
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            if !l.synced {
                                Text("Lời không chạy theo nhạc").font(.system(size: 11)).foregroundStyle(Color.w(0x88)).padding(.bottom, 6)
                            }
                            ForEach(Array(l.lines.enumerated()), id: \.offset) { i, line in
                                Text(line.text.isEmpty ? " " : line.text)
                                    .font(.system(size: l.synced ? 15 : 13.5, weight: l.synced ? .semibold : .regular))
                                    .foregroundStyle(l.synced ? (i == idx ? Color.white : Color.w(0x55)) : Color.w(0xDD))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.vertical, l.synced ? 5 : 2)
                                    .id(i)
                                    .tap { if l.synced { model.music.seek(toSeconds: line.time) } }
                                    .animation(.easeOut(duration: 0.25), value: idx)
                            }
                        }
                        .padding(.horizontal, 6).padding(.vertical, 44)
                    }
                    .onChange(of: idx) { i in withAnimation(.easeOut(duration: 0.5)) { proxy.scrollTo(max(0, i), anchor: .center) } }
                    // opened mid-song: start at the line being sung
                    .onAppear { proxy.scrollTo(max(0, idx), anchor: .center) }
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                             .init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            } else {
                Text(lyrics == nil ? "Đang tìm lời bài hát…" : "Không tìm thấy lời bài hát")
                    .font(.system(size: 13)).foregroundStyle(Color.w(0x99)).multilineTextAlignment(.center)
            }
        }
        .frame(height: 112)
        .task(id: k) {
            guard let t, k != key else { return }
            key = k
            lyrics = nil
            let found = await LyricsService.find(title: t.title, artist: t.artist, duration: t.duration)
            if key == k { lyrics = found }
        }
    }
}
