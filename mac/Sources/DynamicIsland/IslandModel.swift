import AppKit
import SwiftUI
import Combine

enum IslandTab: String, CaseIterable, Identifiable {
    case music, focus, clipboard, deadlines
    var id: String { rawValue }
    var title: String {
        switch self {
        case .music: return "Nhạc"
        case .focus: return "Trồng cây"
        case .clipboard: return "Copy"
        case .deadlines: return "Hạn chót"
        }
    }
    var symbol: String {
        switch self {
        case .music: return "music.note"
        case .focus: return "leaf.fill"
        case .clipboard: return "doc.on.clipboard"
        case .deadlines: return "calendar.badge.clock"
        }
    }
    var tint: Color {
        switch self {
        case .music: return Theme.music
        case .focus: return Theme.focus
        case .clipboard: return Theme.clipboard
        case .deadlines: return Theme.deadlines
        }
    }
}

/// A short message the island shows by itself for a few seconds.
struct IslandAlert: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let subtitle: String
    let symbol: String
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

    private var clock: Timer?
    private var bag = Set<AnyCancellable>()
    private var alertTimer: Timer?

    /// Closed: the notch, a little wider when there's something to show beside it.
    var collapsedWidth: CGFloat {
        notchSize.width + (alert != nil ? 280 : (music.track != nil || focus.running) ? 124 : 0)
    }

    /// The status row shares the notch's band at the top of the screen.
    var headerHeight: CGFloat { max(30, notchSize.height) }
    /// Every tab gets the Windows panel's content height (its MinHeight 128 plus the music row's margins).
    static let contentHeight: CGFloat = 132
    /// Windows: 620 wide; height = padding 10 + status row + 6 + content + 12. On a Mac the
    /// status row is the notch band, so the top padding is part of it.
    var expandedSize: CGSize { CGSize(width: 620, height: headerHeight + 6 + Self.contentHeight + 12) }

    /// What Mây is doing, picked like on Windows: worried about a deadline within the hour,
    /// stretching on a Pomodoro break, reading during a round, sitting by the tree, dancing
    /// to music, asleep when the Mac has been left alone, yawning late at night.
    @Published var moodOverride: CatMood?
    var catMood: CatMood {
        if let m = moodOverride { return m }
        let hour = Calendar.current.component(.hour, from: now)
        let idle = (CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)) > 300
        let pressing = deadlines.items.contains { d in
            let left = d.due.timeIntervalSince(now)
            return (left > 0 && left < 3600) || (d.isExam && Calendar.current.isDate(d.due, inSameDayAs: now) && left > 0)
        }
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
        deadlines.onRemind = { [weak self] d, text in self?.alert(title: d.title, subtitle: text, symbol: "calendar.badge.exclamationmark") }
        music.onTrackChange = { [weak self] t in
            guard let self, !self.expanded else { return }
            self.alert(title: t.title, subtitle: t.artist, symbol: "music.note")
        }
        // Children publish their own changes; pass them on so the views refresh
        Publishers.MergeMany(music.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                             clipboard.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                             focus.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                             deadlines.objectWillChange.map { _ in () }.eraseToAnyPublisher())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &bag)
        $expanded.removeDuplicates().filter { $0 }.sink { [weak self] _ in self?.refreshSound() }.store(in: &bag)
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.now = Date()
            if Int(self.now.timeIntervalSince1970) % 30 == 0 { self.battery = SystemInfo.battery() }
            self.focus.tick()
            self.deadlines.tick()
        }
    }

    func alert(title: String, subtitle: String, symbol: String) {
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.8)) {
                self.alert = IslandAlert(title: title, subtitle: subtitle, symbol: symbol)
            }
            self.alertTimer?.invalidate()
            self.alertTimer = Timer.scheduledTimer(withTimeInterval: 4.5, repeats: false) { [weak self] _ in
                withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { self?.alert = nil }
            }
        }
    }
}
