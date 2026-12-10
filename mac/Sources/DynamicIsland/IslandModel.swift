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
        notchSize.width + (alert != nil ? 280 : (music.track != nil || focus.running) ? 92 : 0)
    }

    var expandedSize: CGSize { CGSize(width: 660, height: 214 + max(30, notchSize.height)) }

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
