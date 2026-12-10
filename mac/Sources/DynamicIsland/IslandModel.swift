import AppKit
import SwiftUI
import Combine
import IslandCore

enum IslandTab: String, CaseIterable, Identifiable {
    case music, focus, clipboard, deadlines, schedule
    var id: String { rawValue }
    var title: String {
        switch self {
        case .music: return "Nhạc"
        case .focus: return "Trồng cây"
        case .clipboard: return "Copy"
        case .deadlines: return "Hạn chót"
        case .schedule: return "Lịch học"
        }
    }
    var symbol: String {
        switch self {
        case .music: return "music.note"
        case .focus: return "leaf.fill"
        case .clipboard: return "doc.on.clipboard"
        case .deadlines: return "calendar.badge.clock"
        case .schedule: return "calendar"
        }
    }
    var tint: Color {
        switch self {
        case .music: return Theme.music
        case .focus: return Theme.focus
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
    @Published var quickTimer: QuickTimerState?
    /// ⌃⌥N: Hạn chót opens with the cursor in the box.
    @Published var quickNoteRequest = 0
    /// A file dragged over the panel: Lịch học opens its import view.
    @Published var scheduleImportRequest = 0
    /// The open tab's own height (measured), so the panel fits it like on Windows.
    @Published var contentHeight: CGFloat = IslandModel.minContentHeight

    private var clock: Timer?
    private var bag = Set<AnyCancellable>()
    private var alertTimer: Timer?

    /// Closed: the notch, a little wider when there's something to show beside it.
    var collapsedWidth: CGFloat {
        notchSize.width + (alert != nil ? 280 : (music.track != nil || focus.running) ? 124 : 0)
    }

    /// The status row shares the notch's band at the top of the screen.
    var headerHeight: CGFloat { max(30, notchSize.height) }
    /// The Windows panel's content MinHeight (128) plus the music row's margins.
    static let minContentHeight: CGFloat = 132
    static let maxContentHeight: CGFloat = 330
    /// Windows: 620 wide; height = padding 10 + status row + 6 + content + 12. On a Mac the
    /// status row is the notch band, so the top padding is part of it.
    var expandedSize: CGSize { CGSize(width: 620, height: headerHeight + 6 + min(Self.maxContentHeight, max(Self.minContentHeight, contentHeight)) + 12) }

    /// What Mây is doing, picked like on Windows: worried about a deadline within the hour,
    /// stretching on a Pomodoro break, reading during a round, sitting by the tree, dancing
    /// to music, asleep when the Mac has been left alone, yawning late at night.
    @Published var moodOverride: CatMood?
    var catMood: CatMood {
        if let m = moodOverride { return m }
        let hour = Calendar.current.component(.hour, from: now)
        let idle = (CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)) > 300
        let pressing = deadlines.pressing
        if pressing && !idle { return .worried }
        if focus.running && focus.resting { return .stretch }
        if focus.running { return focus.pomodoro ? .study : .focus }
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
        focus.onFinish = { [weak self] message in self?.alert(title: message.0, subtitle: message.1, symbol: "leaf.fill") }
        let violet = Theme.deadlines, teal = Theme.schedule
        deadlines.onRemind = { [weak self] d, kind in
            let title = kind == "due" ? "Đến hạn: \(d.title)" : kind == "1h" ? "Còn 1 giờ: \(d.title)" : "Còn 1 ngày: \(d.title)"
            self?.alert(title: title, subtitle: "\(DeadlineText.hhmm(d.due)) · \(String(format: "%02d/%02d", Days.day(d.due), Days.month(d.due))) · mở để xem",
                        symbol: "calendar.badge.exclamationmark", tint: violet, tab: .deadlines, bypassDnd: Store.shared.s.deadlinesBypassDnd)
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
                        subtitle: body, symbol: "graduationcap.fill", tint: colour, tab: .deadlines, bypassDnd: true)
        }
        schedule.deadlines = deadlines
        schedule.onUpcoming = { [weak self] c, start in
            let mins = max(1, Int((start.timeIntervalSinceNow / 60).rounded()))
            self?.alert(title: "Sắp vào \(c.subject)", subtitle: "\(DeadlineText.hhmm(start))" + (c.room.map { " · phòng \($0)" } ?? "") + " · còn \(mins) phút",
                        symbol: "calendar", tint: teal, tab: .schedule)
        }
        schedule.onTomorrow = { [weak self] list in
            self?.alert(title: "Mai bạn có \(list.count) buổi học",
                        subtitle: "Tiết đầu \(Timetable.hm(list[0].start)) · \(list[0].subject)" + (list[0].room.map { " · \($0)" } ?? "") + " · nhớ đặt báo thức",
                        symbol: "calendar", tint: teal, tab: .schedule)
        }
        deadlines.start()
        schedule.start()
        HotKey.register(keyCode: 45 /* N */, control: true, option: true) { [weak self] in self?.openQuickNote() }
        music.onTrackChange = { [weak self] t in
            guard let self, !self.expanded else { return }
            self.alert(title: t.title, subtitle: t.artist, symbol: "music.note")
        }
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
            self.quickTimerTick()
        }
    }

    func alert(title: String, subtitle: String, symbol: String, tint: Color = .white, tab: IslandTab? = nil, bypassDnd: Bool = false) {
        if Store.shared.s.doNotDisturb && !bypassDnd { return }
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) {
                self.alert = IslandAlert(title: title, subtitle: subtitle, symbol: symbol, tint: tint, tab: tab)
            }
            self.alertTimer?.invalidate()
            self.alertTimer = Timer.scheduledTimer(withTimeInterval: 4.5, repeats: false) { [weak self] _ in
                withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { self?.alert = nil }
            }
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
}
