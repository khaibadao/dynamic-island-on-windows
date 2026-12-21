import AppKit
import SwiftUI
import Combine
import IslandCore

enum IslandTab: String, CaseIterable, Identifiable {
    case music, focus, notifications, clipboard, deadlines, schedule
    var id: String { rawValue }
    /// In the side bar (Thông báo only while banners are read, as on Windows' order).
    static var visible: [IslandTab] {
        Store.shared.s.mirrorBanners ? allCases : allCases.filter { $0 != .notifications }
    }
    var title: String {
        switch self {
        case .music: return "Nhạc"
        case .focus: return "Trồng cây"
        case .notifications: return "Thông báo"
        case .clipboard: return "Copy"
        case .deadlines: return "Hạn chót"
        case .schedule: return "Lịch học"
        }
    }
    var symbol: String {
        switch self {
        case .music: return "music.note"
        case .focus: return "leaf.fill"
        case .notifications: return "bell.fill"
        case .clipboard: return "doc.on.clipboard"
        case .deadlines: return "calendar.badge.clock"
        case .schedule: return "calendar"
        }
    }
    var tint: Color {
        switch self {
        case .music: return Theme.music
        case .focus: return Theme.focus
        case .notifications: return Theme.notifications
        case .clipboard: return Theme.clipboard
        case .deadlines: return Theme.deadlines
        case .schedule: return Theme.schedule
        }
    }
}

/// A short message the island shows by itself for a few seconds.
struct IslandAlert: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let subtitle: String
    let symbol: String
    var tint: Color = .white
    /// Opening the panel while it shows goes to this tab (Windows: a click on it).
    var tab: IslandTab?
    /// A tree as the picture (Trồng cây messages).
    var tree: TreeKind?
    var treeDead = false
    /// Another app's notification (read off macOS's banner): its app and icon.
    var app: String?
    var appIcon: NSImage?
    /// Stays until you look (open the panel) and plays a sound: a class starting, under an hour
    /// to a deadline, an exam today.
    var urgent = false
}

/// What grows out of the closed pill for a moment (Windows: VolumeView / HeadsetView).
enum PillPop: Equatable {
    case volume(Float, Bool)
    case headset(name: String, percent: Int, parts: Int, low: Bool)
    case charging(percent: Int, charging: Bool)
}

/// A quick countdown typed into Hạn chót ("15p nấu mì").
struct QuickTimerState: Equatable {
    let minutes: Int
    let label: String
    let end: Date
}

/// Everything the island shows, in one place.
final class IslandModel: ObservableObject {
    @Published var expanded = false
    @Published var tab: IslandTab = .music
    @Published var pinned = false
    @Published var typing = false
    @Published var alert: IslandAlert?
    @Published var notchSize = CGSize(width: 200, height: 32)
    @Published var hasNotch = true
    @Published var now = Date()
    @Published var battery: (percent: Int, charging: Bool)? = SystemInfo.battery()
    @Published var volume = 50
    @Published var micMuted = false

    let music = MusicService()
    let clipboard = ClipboardService()
    let focus = FocusService()
    let deadlines = DeadlineService()
    let schedule = ScheduleService()
    /// Other apps' banners, read with Accessibility and shown here instead (Windows' island).
    let notifications = NotificationMirror()
    /// The small floating card while a tree grows.
    var focusWidget: FocusWidget?
    @Published var quickTimer: QuickTimerState?
    @Published var pop: PillPop?
    @Published var headsets: [DeviceWatcher.Headset] = []
    let devices = DeviceWatcher()
    private var popTimer: Timer?
    /// Trồng cây's view: plant | pick | stats | deep.
    @Published var focusView = "plant"
    /// ⌃⌥N: Hạn chót opens with the cursor in the box.
    @Published var quickNoteRequest = 0
    /// A file dragged over the panel: Lịch học opens its import view.
    @Published var scheduleImportRequest = 0
    /// The open tab's own height (measured), so the panel fits it like on Windows.
    @Published var contentHeight: CGFloat = IslandModel.minContentHeight
    // ── Mây in the open panel ──
    /// The pointer is close to Mây in the open panel: she rolls over for a belly rub.
    @Published var bellyUp = false
    /// A video call (camera on): Mây sits still, lighter effects.
    @Published var inCall = false
    /// Something from Copy is being dragged out of the panel (it stays open until the drop).
    var draggingOut = false
    /// The pointer is over a row that scrolls sideways itself (no tab swipe there).
    var sidewaysScrollHere = false
    /// Time left on the tree / break a second ago (for "còn 5 phút").
    var lastLeft: TimeInterval = 0

    private var clock: Timer?
    private var bag = Set<AnyCancellable>()
    private var alertTimer: Timer?

    /// Closed: the notch, a little wider when there's something to show beside it.
    var collapsedWidth: CGFloat {
        if pop != nil { return notchSize.width + popExtra }
        // a paused song alone leaves the notch bare
        let busy: Bool = music.track?.playing == true || focus.running || focus.onBreak || quickTimer != nil
        return notchSize.width + (busy ? busyExtra : 0)
    }

    /// The message hangs under the pill as its own bubble (it drops out of the notch as a dot,
    /// then spreads to both sides).
    var alertBubbleWidth: CGFloat { max(380, collapsedWidth + 40) }
    static let alertBubbleHeight: CGFloat = 62
    /// The dot it starts as and folds back into.
    static let alertDot: CGFloat = 34

    /// The pill grows so each side of the notch fits what it shows (nothing slips under the
    /// notch): left the leaf / stopwatch / music note, right the time and the sound bars.
    /// Just wide enough: each side of the notch fits what it shows (leaf + time, or note + bars).
    private var busyExtra: CGFloat {
        let onTree: Bool = focus.running || focus.onBreak
        let counting: Bool = onTree || quickTimer != nil
        let bars: Bool = music.track?.playing == true
        var right: CGFloat = 0
        if counting {
            let left: TimeInterval = quickTimer?.end.timeIntervalSince(now) ?? 0
            right = !onTree && left >= 3600 ? 58 : 42
        } else if bars {
            right = 24
        }
        let left: CGFloat = counting || bars ? 18 : 0
        let side: CGFloat = max(left, right, 26)
        return side * 2 + 2 * 12
    }

    private var popExtra: CGFloat {
        switch pop {
        case .volume: return 230
        case .headset: return 330
        case .charging: return 230
        case nil: return 0
        }
    }

    /// Lyrics open: the panel widens and splits, player left, lyrics right (Windows: 920 wide).
    var lyricsShown: Bool { Store.shared.s.lyricsOpen && tab == .music && music.track != nil }

    /// The status row shares the notch's band at the top of the screen.
    var headerHeight: CGFloat { max(30, notchSize.height) }

    /// The closed pill is the notch's (= the menu bar's) height, plus a 3 pt strip under the
    /// notch for the progress line when there is one.
    var pillHeight: CGFloat { hasProgress && pop == nil && alert == nil ? notchSize.height + 3 : notchSize.height }

    /// Something with a progress line is showing (a tree, a break, the quick timer, a song).
    var hasProgress: Bool {
        focus.running || focus.onBreak || quickTimer != nil || (music.track?.playing == true && (music.track?.duration ?? 0) > 0)
    }
    /// Tall enough for the side bar (6 tabs × 24 + gaps + 2 on top ≈ 157) with room under it, so
    /// the last icon never sits on the panel's bottom edge.
    static let minContentHeight: CGFloat = 164
    static let maxContentHeight: CGFloat = 330
    /// Windows: 620 wide; height = padding 10 + status row + 6 + content + 12. On a Mac the
    /// status row is the notch band, so the top padding is part of it.
    var expandedSize: CGSize {
        let content: CGFloat = min(Self.maxContentHeight, max(Self.minContentHeight, contentHeight))
        let h: CGFloat = headerHeight + 6 + content + 12
        // 660: room for the clock, battery % and headset % left of the notch on one line each
        return CGSize(width: lyricsShown ? 920 : 660, height: h)
    }

    /// What Mây is doing, picked like on Windows: worried about a deadline within the hour,
    /// stretching on a Pomodoro break, reading during a round, sitting by the tree, dancing
    /// to music, asleep when the Mac has been left alone, yawning late at night.
    @Published var moodOverride: CatMood?
    var catMood: CatMood {
        if let m = moodOverride { return m }
        let hour = Calendar.current.component(.hour, from: now)
        let idle = (CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)) > 600   // 10 minutes, as on Windows
        let pressing = deadlines.pressing
        if pressing && !idle { return .worried }
        if focus.onBreak { return .stretch }
        if focus.running { return focus.studying ? .study : .focus }
        if inCall { return .still }
        if music.track?.playing == true { return .dance }
        if idle { return .sleep }
        if hour >= 23 || hour < 4 { return .yawn }
        return .idle
    }

    /// Sound and microphone are read when the panel opens (asking costs a few milliseconds).
    func refreshSound() {
        DispatchQueue.global(qos: .userInitiated).async {
            let v = SystemInfo.volume(), m = SystemInfo.micMuted()
            DispatchQueue.main.async { self.volume = v; self.micMuted = m }
        }
    }

    func setVolume(_ v: Int) {
        volume = v
        DispatchQueue.global(qos: .userInitiated).async { SystemInfo.setVolume(v) }
    }

    func toggleMic() {
        DispatchQueue.global(qos: .userInitiated).async {
            let m = SystemInfo.toggleMic()
            DispatchQueue.main.async { self.micMuted = m }
        }
    }

    func start() {
        music.start()
        clipboard.start()
        notifications.onNew = { [weak self] n, icon in
            guard let self, !self.expanded else { return }
            self.show(IslandAlert(title: n.title, subtitle: n.body.isEmpty ? n.app : n.body, symbol: "bell.fill",
                                  tint: Theme.notifications, tab: .notifications, app: n.app, appIcon: icon))
        }
        notifications.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        notifications.start()
        focus.onFinished = { [weak self] session in
            guard let self else { return }
            let after = self.focus.focusedHours, before = after - Double(session.minutes) / 60
            let unlocked = session.success && TreeKind.allCases.contains { Double($0.unlockHours) > before && Double($0.unlockHours) <= after }
            self.moodFor(unlocked ? .excited : session.success ? .happy : .sad, seconds: unlocked ? 10 : session.success ? 8 : 10)
            if session.success { NSSound(named: "Glass")?.play() }
            // In Pomodoro the "rest now" message says the tree grew; one message, not two
            if session.success && self.focus.onBreak { return }
            let grown = self.focus.today().filter(\.success).count
            self.alert(title: session.success ? "\(session.treeKind.name) đã lớn!" : "Cây đã chết",
                       subtitle: session.success ? "Bạn đã tập trung \(session.minutes) phút · Hôm nay đã trồng \(grown) cây"
                                                 : "Bạn đã bỏ cuộc giữa chừng. Lần sau cố lên nhé!",
                       symbol: "leaf.fill", tint: Theme.focus, tab: .focus, tree: session.treeKind, treeDead: !session.success)
        }
        focus.onBreakStarted = { [weak self] round, minutes, last in
            guard let self else { return }
            self.alert(title: last ? "Xong cả \(FocusService.rounds) phiên! Nghỉ dài \(minutes) phút" : "Nghỉ \(minutes) phút nhé",
                       subtitle: last ? "Giỏi lắm! Đi lại, uống nước, cho mắt nghỉ một chút"
                                      : "Xong phiên \(round)/\(FocusService.rounds) · \(self.focus.currentKind.name) đã lớn · đứng dậy vươn vai",
                       symbol: "cup.and.saucer.fill", tint: Theme.focus, tab: .focus, tree: TreeKind.parse(Store.shared.s.pomoKind))
        }
        focus.onRoundStarted = { [weak self] round in
            self?.alert(title: "Vào phiên \(round)/\(FocusService.rounds)", subtitle: "\(Store.shared.s.pomoStudy) phút · một cây mới đang lớn",
                        symbol: "leaf.fill", tint: Theme.focus, tab: .focus)
        }
        focus.onCycleDone = { [weak self] in
            NSSound(named: "Glass")?.play()
            self?.moodFor(.excited, seconds: 10)
            let s = Store.shared.s
            self?.alert(title: "Hoàn thành một vòng Pomodoro 🎉",
                        subtitle: "\(FocusService.rounds) phiên · \(FocusService.rounds * s.pomoStudy) phút học · \(FocusService.rounds) cây mới trong vườn",
                        symbol: "star.fill", tint: Color(hex: "#FFD60A"), tab: .focus)
        }
        focus.onDistracted = { [weak self] name in self?.focusWidget?.nudge(name) }
        let violet = Theme.deadlines, teal = Theme.schedule
        deadlines.onRemind = { [weak self] d, kind in
            let left: String = DeadlineText.left(d.due, now: Date())
            let title: String = kind == "due" ? "Đến hạn: \(d.title)" : "\(d.title) · \(left)"
            let soon: Bool = kind == "due" || kind == "15m" || kind == "1h"
            let red = Color(hex: "#FF5C5C"), orange = Color(hex: "#FF9F0A")
            let tint: Color = soon ? red : kind == "6h" ? orange : violet
            let when: String = "\(DeadlineText.hhmm(d.due)) · \(String(format: "%02d/%02d", Days.day(d.due), Days.month(d.due)))"
            self?.alert(title: title, subtitle: when + (soon ? " · làm ngay nhé" : " · mở để xem"),
                        symbol: soon ? "exclamationmark.triangle.fill" : "calendar.badge.exclamationmark", tint: tint, tab: .deadlines,
                        bypassDnd: Store.shared.s.deadlinesBypassDnd, urgent: soon)
        }
        deadlines.onSummary = { [weak self] next in
            let now = Date()
            self?.alert(title: next.count == 1 ? "Sắp tới: \(next[0].title)" : "\(next.count) hạn chót sắp tới",
                        subtitle: next.map { "\($0.title) (\(DeadlineText.left($0.due, now: now)))" }.joined(separator: "  ·  "),
                        symbol: "calendar.badge.clock", tint: violet, tab: .deadlines, bypassDnd: Store.shared.s.deadlinesBypassDnd)
        }
        deadlines.onExamNotice = { [weak self] exams in
            let now = Date(), days = Days.between(now, exams[0].due)
            let colour = days <= 0 ? Color(hex: "#FF5C5C") : days <= 3 ? Color(hex: "#FF9F0A") : Color(hex: "#4DA3FF")
            let body = exams.count == 1
                ? (days == 0 ? "Hôm nay lúc \(DeadlineText.hhmm(exams[0].due)) · thi tốt nhé!"
                             : "\(String(format: "%02d/%02d", Days.day(exams[0].due), Days.month(exams[0].due))) · \(DeadlineText.hhmm(exams[0].due)) · ôn dần là kịp")
                : exams.map { "\($0.title) (\(DeadlineText.daysLeft($0.due, now: now)))" }.joined(separator: "  ·  ")
            self?.alert(title: exams.count == 1 ? "\(exams[0].title) · \(DeadlineText.daysLeft(exams[0].due, now: now))" : "\(exams.count) kỳ thi sắp tới",
                        subtitle: body, symbol: "graduationcap.fill", tint: colour, tab: .deadlines, bypassDnd: true, urgent: days <= 0)
        }
        schedule.deadlines = deadlines
        schedule.onUpcoming = { [weak self] c, start in
            let mins = Int((start.timeIntervalSinceNow / 60).rounded())
            let room: String = c.room.map { " · phòng \($0)" } ?? ""
            let starting: Bool = mins <= 0
            self?.alert(title: starting ? "Vào học: \(c.subject)" : "\(c.subject) · còn \(mins) phút",
                        subtitle: "\(Timetable.hm(c.start)) – \(Timetable.hm(c.end))" + room,
                        symbol: starting ? "bell.fill" : "calendar", tint: teal, tab: .schedule, urgent: starting)
        }
        schedule.onToday = { [weak self] list in
            let first = list[0]
            let more: String = list.count > 1 ? " · rồi \(list[1].subject) lúc \(Timetable.hm(list[1].start))" : ""
            self?.alert(title: "Hôm nay bạn có \(list.count) buổi học", subtitle: "\(Timetable.hm(first.start)) \(first.subject)" + more,
                        symbol: "sun.max.fill", tint: teal, tab: .schedule)
        }
        schedule.onTomorrow = { [weak self] list in
            self?.alert(title: "Mai bạn có \(list.count) buổi học",
                        subtitle: "Tiết đầu \(Timetable.hm(list[0].start)) · \(list[0].subject)" + (list[0].room.map { " · \($0)" } ?? "") + " · nhớ đặt báo thức",
                        symbol: "calendar", tint: teal, tab: .schedule)
        }
        deadlines.start()
        schedule.start()
        AudioDevices.watch { [weak self] v, m in self?.volumeChanged(v, m) }
        devices.onHeadsets = { [weak self] list in self?.headsets = list }
        devices.onConnected = { [weak self] h, low in self?.showPop(.headset(name: h.name, percent: h.percent, parts: h.parts, low: low), seconds: 4) }
        devices.onPlugged = { [weak self] p, c in
            self?.battery = SystemInfo.battery()
            self?.showPop(.charging(percent: p, charging: c), seconds: 2.5)
        }
        devices.onLow = { [weak self] p, left in
            self?.alert(title: "Pin yếu", subtitle: "Còn \(p)%\(left) · hãy cắm sạc", symbol: "battery.25percent", tint: Color(hex: "#FF453A"), bypassDnd: true)
        }
        devices.start()
        HotKey.register(keyCode: 45 /* N */, control: true, option: true) { [weak self] in self?.openQuickNote() }
        // Listen to the real sound only while a song plays (not in pictures)
        if !Store.inMemory {
            music.$track.map { $0?.playing == true }.removeDuplicates().receive(on: DispatchQueue.main)
                .sink { AudioLevels.shared.setPlaying($0) }.store(in: &bag)
        }
        // No message when the song changes: it only changes quietly in the pill and the panel
        // (a browser tab's title changing — a new Messenger message — looked like a new song).
        // Children publish their own changes; pass them on so the views refresh
        Publishers.MergeMany(music.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                             clipboard.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                             focus.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                             deadlines.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                             schedule.objectWillChange.map { _ in () }.eraseToAnyPublisher())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &bag)
        $expanded.removeDuplicates().filter { $0 }.sink { [weak self] _ in self?.refreshSound() }.store(in: &bag)
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.now = Date()
            if Int(self.now.timeIntervalSince1970) % 30 == 0 { self.battery = SystemInfo.battery() }
            self.focus.tick()
            self.fiveMinutesLeft()
            self.quickTimerTick()
            if Int(self.now.timeIntervalSince1970) % 60 == 0 { self.weeklySummary() }
        }
    }

    /// A message on the island. Shown 8 s (was 4.5 s, easy to miss); urgent ones stay until
    /// you open the panel (10 minutes at most), ring once and get through Không làm phiền.
    /// Any of them waits while the pointer is on it and goes with a two-finger swipe right.
    func alert(title: String, subtitle: String, symbol: String, tint: Color = .white, tab: IslandTab? = nil, bypassDnd: Bool = false,
               tree: TreeKind? = nil, treeDead: Bool = false, urgent: Bool = false) {
        if Store.shared.s.doNotDisturb && !bypassDnd && !urgent { return }
        DispatchQueue.main.async {
            self.show(IslandAlert(title: title, subtitle: subtitle, symbol: symbol, tint: tint, tab: tab, tree: tree, treeDead: treeDead, urgent: urgent))
        }
    }

    /// Drops out of the notch as a dot, then spreads to both sides. Shown 2 s like on Windows
    /// (urgent ones stay); the pointer on it keeps it, leaving gives it 0.6 s more.
    func show(_ a: IslandAlert) {
        let fresh: Bool = alert == nil
        alertDrag = 0
        if fresh { alertOpen = false }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { alert = a }
        let id = a.id
        DispatchQueue.main.asyncAfter(deadline: .now() + (fresh ? 0.2 : 0)) { [weak self] in
            guard let self, self.alert?.id == id else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.74)) { self.alertOpen = true }
        }
        if a.urgent { NSSound(named: "Ping")?.play() }
        alertLeft = a.urgent ? 600 : 2.6
        if !alertHeld { startAlertTimer() }
    }

    /// Back into a dot, then up into the notch.
    func foldAlert() {
        guard let id = alert?.id else { return }
        alertTimer?.invalidate()
        withAnimation(.easeIn(duration: 0.18)) { alertOpen = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) { [weak self] in
            guard let self, self.alert?.id == id else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { self.alert = nil }
            self.alertDrag = 0
        }
    }

    /// A click on the message: another app's notification opens that app (Windows: opens the
    /// page it came from); the island's own open the panel on their tab.
    func tapAlert() {
        guard let a = alert else { return }
        if let app = a.app {
            foldAlert()
            notifications.open(app: app)
        } else {
            expanded = true
        }
    }

    /// Looked at: opening the panel puts the message away (after taking you to its tab).
    func dismissAlert() {
        alertTimer?.invalidate()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { alert = nil }
    }

    // ── Hover to hold, swipe right to put away ──

    /// How far the message has been pushed to the right by two fingers (0 = in place).
    @Published var alertDrag: CGFloat = 0
    /// false: still (or again) the dot; true: spread out with the message showing.
    @Published var alertOpen = true
    /// The pointer is over the message: it stays and doesn't count down.
    private(set) var alertHeld = false
    /// Seconds still to show when the pointer leaves.
    private var alertLeft: TimeInterval = 8
    private var alertEnds = Date()
    /// Past this the message goes when the fingers lift.
    static let swipeAwayAt: CGFloat = 120

    private func startAlertTimer() {
        alertTimer?.invalidate()
        alertEnds = Date().addingTimeInterval(alertLeft)
        alertTimer = Timer.scheduledTimer(withTimeInterval: alertLeft, repeats: false) { [weak self] _ in
            self?.foldAlert()
        }
    }

    /// Pointer over the message (true) or gone from it (false). Leaving gives it 0.6 s more (Windows).
    func holdAlert(_ on: Bool) {
        if on == alertHeld { return }
        alertHeld = on
        guard alert != nil else { return }
        if on {
            alertTimer?.invalidate()
            alertLeft = max(0, alertEnds.timeIntervalSinceNow)
        } else {
            alertLeft = alert?.urgent == true ? max(alertLeft, 2) : 0.6
            startAlertTimer()
        }
    }

    /// Fingers moving on the trackpad over the message: it follows them to the right only.
    func dragAlert(by dx: CGFloat) {
        guard alert != nil else { return }
        let was = alertDrag
        alertDrag = max(0, alertDrag + dx)
        // a light tick on the trackpad when it's far enough to go
        if (was < Self.swipeAwayAt) != (alertDrag < Self.swipeAwayAt) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// Fingers lifted: far enough (or flicked) → it flies off to the right, else it springs back.
    func endAlertDrag(flick: Bool) {
        guard alert != nil else { return }
        if alertDrag >= Self.swipeAwayAt || (flick && alertDrag > 24) {
            swipeAlertAway()
        } else {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.62)) { alertDrag = 0 }
        }
    }

    /// Off to the right and fading, then the pill draws back in to the notch.
    func swipeAlertAway() {
        guard let gone = alert?.id, alertDrag < 400 else { return }   // already on its way
        alertTimer?.invalidate()
        withAnimation(.easeIn(duration: 0.2)) { alertDrag = 420 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            guard let self, self.alert?.id == gone else { return }
            self.foldAlert()
        }
    }

    /// "Còn 5 phút" while a tree grows and before a break ends.
    private func fiveMinutesLeft() {
        let f = focus
        let left: TimeInterval = f.running ? f.remaining : f.onBreak ? f.breakRemaining : 0
        defer { lastLeft = left }
        guard left > 0, lastLeft > 300, left <= 300 else { return }
        if f.running {
            alert(title: "Còn 5 phút · \(f.currentKind.name) sắp lớn", subtitle: "Cố thêm chút nữa, đừng bỏ cuộc nhé",
                  symbol: "leaf.fill", tint: Theme.focus, tab: .focus, tree: f.currentKind)
        } else {
            alert(title: "Còn 5 phút nghỉ", subtitle: "Chuẩn bị quay lại học nhé", symbol: "cup.and.saucer.fill", tint: Theme.timer, tab: .focus)
        }
    }

    // ── Quick timer ("15p nấu mì") ──
    func startQuickTimer(minutes: Int, label: String) {
        quickTimer = QuickTimerState(minutes: minutes, label: label, end: Date().addingTimeInterval(TimeInterval(minutes * 60)))
    }
    func cancelQuickTimer() { quickTimer = nil }

    private func quickTimerTick() {
        guard let t = quickTimer, t.end <= Date() else { return }
        quickTimer = nil
        NSSound(named: "Glass")?.play()
        moodFor(.excited, seconds: 6)
        alert(title: "Hết giờ ⏰", subtitle: "\(t.label) · \(t.minutes) phút đã xong", symbol: "timer", tint: Theme.timer, tab: .deadlines, bypassDnd: true)
    }

    /// Mây shows a feeling for a while (Windows: CatReact).
    func moodFor(_ mood: CatMood, seconds: Double) {
        moodOverride = mood
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.moodOverride == mood { self?.moodOverride = nil }
        }
    }

    /// ⌃⌥N anywhere.
    func openQuickNote() {
        tab = .deadlines
        expanded = true
        NSApp.activate(ignoringOtherApps: true)
        quickNoteRequest += 1
    }

    /// Sunday from 19:00, once: hours of focus, trees, streak and the best day of the week.
    func weeklySummary() {
        let now = Date(), cal = Days.calendar
        guard cal.component(.weekday, from: now) == 1, cal.component(.hour, from: now) >= 19 else { return }
        if let d = Store.shared.s.weeklySummaryDay, Days.startOfDay(d) == Days.startOfDay(now) { return }
        Store.shared.change { $0.weeklySummaryDay = Days.startOfDay(now) }
        let monday = Days.add(-6, to: Days.startOfDay(now))
        let days = focus.lastDays(7)
        let minutes = days.reduce(0) { $0 + $1.minutes }, trees = days.reduce(0) { $0 + $1.trees }
        let best = days.max { $0.minutes < $1.minutes }!
        let names = ["Chủ nhật", "Thứ 2", "Thứ 3", "Thứ 4", "Thứ 5", "Thứ 6", "Thứ 7"]
        let classes = Store.shared.s.schedule.filter { $0.date == nil || ($0.date! >= monday && $0.date! <= Days.startOfDay(now)) }.count
        var parts: [String] = []
        if minutes > 0 { parts.append((minutes >= 60 ? "\(minutes / 60) giờ \(String(format: "%02d", minutes % 60)) phút" : "\(minutes) phút") + " tập trung") }
        if trees > 0 { parts.append("\(trees) cây") }
        let streak = focus.streak()
        if streak >= 2 { parts.append("chuỗi \(streak) ngày") }
        if best.minutes > 0 { parts.append("chăm nhất: \(names[cal.component(.weekday, from: best.day) - 1])") }
        if classes > 0 { parts.append("\(classes) buổi học") }
        alert(title: minutes > 0 ? "Tuần này của bạn" : "Tuần này chưa trồng cây nào",
              subtitle: parts.isEmpty ? "Tuần sau thử một vòng Pomodoro nhé, Mây chờ đó!" : parts.joined(separator: " · "),
              symbol: "chart.bar.fill", tint: Theme.focus, tab: .focus)
    }

    // ── Things that grow out of the pill ──
    private var lastVolume: (Float, Bool)?
    private func volumeChanged(_ v: Float, _ m: Bool) {
        defer { lastVolume = (v, m) }
        guard let last = lastVolume, abs(last.0 - v) > 0.001 || last.1 != m else { return }
        volume = Int((v * 100).rounded())
        if expanded { return }
        showPop(.volume(v, m), seconds: 1.6)
    }

    func showPop(_ p: PillPop, seconds: Double) {
        if expanded { return }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { pop = p }
        popTimer?.invalidate()
        popTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            withAnimation(.easeIn(duration: 0.22)) { self?.pop = nil }
        }
    }

    // ── Quick buttons ──
    var doNotDisturb: Bool { Store.shared.s.doNotDisturb }
    func toggleDnd() { Store.shared.change { $0.doNotDisturb.toggle() } }

    /// One click: the next speakers / headphones.
    func nextOutput() {
        DispatchQueue.global(qos: .userInitiated).async {
            let list = AudioDevices.outputs()
            let name = list.count >= 2 ? AudioDevices.next() : nil
            let next = list.first { $0.name == name }
            DispatchQueue.main.async {
                if list.count < 2 {
                    self.alert(title: "Chỉ có một loa", subtitle: "Cắm tai nghe hoặc kết nối Bluetooth rồi bấm lại nhé", symbol: "speaker.wave.2.fill", bypassDnd: true)
                } else if let name {
                    let low = name.lowercased()
                    let phones = next?.isBluetooth == true || low.contains("airpods") || low.contains("headphone") || low.contains("tai nghe")
                    self.alert(title: phones ? "Đã chuyển sang tai nghe" : "Đã chuyển sang loa", subtitle: name,
                               symbol: phones ? "headphones" : "hifispeaker.fill", bypassDnd: true)
                }
                self.objectWillChange.send()
            }
        }
    }
}
