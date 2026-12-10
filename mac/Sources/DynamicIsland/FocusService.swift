import Foundation
import AppKit
import Combine
import IslandCore

/// One finished focus session: a tree that grew (success) or died (Windows: FocusSession).
struct FocusSession: Codable, Equatable {
    var start: Date
    var minutes: Int
    var success: Bool
    var kind: String?
    var treeKind: TreeKind { TreeKind.parse(kind) }
}

/// A Pomodoro rhythm: minutes of study, then minutes of rest.
struct PomoPlan: Equatable {
    let key: String, name: String, study: Int, rest: Int, hint: String
    /// The longer rest after the 4th round.
    var longBreak: Int { study <= 30 ? 15 : 20 }
}

/// Trồng cây (Forest-style): plant a tree for N minutes; it grows while the timer runs and only
/// dies if you give up. Sessions are kept in forest.json; a session in progress survives quitting
/// or restarting. Pomodoro rounds grow trees too, with rests between; Deep focus nudges you when
/// something on your distraction list comes up. Port of the Windows FocusService, PomodoroService
/// and DeepFocus.
final class FocusService: ObservableObject {
    static let minMinutes = 5, maxMinutes = 180
    static let rounds = 4
    static let plans = [
        PomoPlan(key: "short", name: "Ngắn", study: 25, rest: 5, hint: "bài tập nhỏ"),
        PomoPlan(key: "mid", name: "Vừa", study: 45, rest: 10, hint: "đọc tài liệu"),
        PomoPlan(key: "deep", name: "Sâu", study: 50, rest: 10, hint: "code, lab"),
        PomoPlan(key: "long", name: "Dài", study: 90, rest: 20, hint: "ôn thi"),
    ]
    static let defaultDistractions = ["YouTube", "Facebook", "TikTok", "Instagram", "Netflix", "Steam", "Liên Quân"]

    private let store = Store.shared
    private var bag = Set<AnyCancellable>()
    @Published private(set) var log: [FocusSession] = []

    /// A session ended (tree grown or dead).
    var onFinished: ((FocusSession) -> Void)?
    /// A rest begins: (round just finished, minutes, long rest).
    var onBreakStarted: ((Int, Int, Bool) -> Void)?
    var onRoundStarted: ((Int) -> Void)?
    var onCycleDone: (() -> Void)?
    /// Deep focus: something from the list is in front ("YouTube"); nil when you're back.
    @Published private(set) var distraction: String?
    var onDistracted: ((String) -> Void)?
    private var lastNudge = Date.distantPast

    static var logFile: URL { Store.folder.appendingPathComponent("forest.json") }

    init() {
        if !Store.inMemory, let data = try? Data(contentsOf: Self.logFile),
           let l = try? Store.decoder.decode([FocusSession].self, from: data) { log = l }
        store.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
    }

    // ── The session in progress ──
    var startedAt: Date? { store.s.focusStart }
    var minutes: Int { store.s.focusMinutes }
    var currentKind: TreeKind { TreeKind.parse(store.s.focusKind) }
    var running: Bool { startedAt != nil && minutes > 0 }

    var remaining: TimeInterval {
        guard let s = startedAt else { return 0 }
        return max(0, s.addingTimeInterval(TimeInterval(minutes * 60)).timeIntervalSinceNow)
    }
    /// 0 when just planted, 1 when fully grown.
    var progress: Double {
        guard let s = startedAt, minutes > 0 else { return 0 }
        return min(1, max(0, Date().timeIntervalSince(s) / TimeInterval(minutes * 60)))
    }

    /// Hours of focus in trees that grew (given-up ones don't count).
    var focusedHours: Double { Double(log.filter(\.success).reduce(0) { $0 + $1.minutes }) / 60 }
    func isUnlocked(_ k: TreeKind) -> Bool { focusedHours >= Double(k.unlockHours) }
    var totalTrees: Int { log.filter(\.success).count }

    func start(minutes: Int, kind: TreeKind) {
        guard minutes > 0, !running else { return }
        let k = isUnlocked(kind) ? kind : .Oak
        store.change { $0.focusStart = Date(); $0.focusMinutes = minutes; $0.focusKind = k.rawValue }
    }

    func giveUp() { finish(success: false) }

    private func finish(success: Bool) {
        guard let s = startedAt else { return }
        let session = FocusSession(start: s, minutes: minutes, success: success, kind: currentKind.rawValue)
        log.append(session)
        store.change { $0.focusStart = nil; $0.focusMinutes = 0; $0.focusKind = nil }
        saveLog()
        onFinished?(session)
        roundFinished(session)
    }

    private func saveLog() {
        if Store.inMemory { return }
        try? FileManager.default.createDirectory(at: Store.folder, withIntermediateDirectories: true)
        try? Store.encoder.encode(log).write(to: Self.logFile, options: .atomic)
    }

    /// Every second.
    func tick() {
        if let s = startedAt, Date() >= s.addingTimeInterval(TimeInterval(minutes * 60)) { finish(success: true) }
        pomoTick()
        deepTick()
    }

    // ── Stats ──
    func between(_ from: Date, _ to: Date) -> [FocusSession] { log.filter { $0.start >= from && $0.start < to } }
    func today() -> [FocusSession] { log.filter { Days.startOfDay($0.start) == Days.startOfDay(Date()) } }
    /// Minutes of grown trees per day, for the last `days` days (oldest first).
    func lastDays(_ days: Int) -> [(day: Date, minutes: Int, trees: Int)] {
        let today = Days.startOfDay(Date())
        return (0..<days).map { i in
            let day = Days.add(i - days + 1, to: today)
            let grown = log.filter { $0.success && Days.startOfDay($0.start) == day }
            return (day, grown.reduce(0) { $0 + $1.minutes }, grown.count)
        }
    }
    /// Days in a row with a grown tree, ending today (or yesterday).
    func streak() -> Int {
        let days = Set(log.filter(\.success).map { Days.startOfDay($0.start) })
        var day = Days.startOfDay(Date())
        if !days.contains(day) { day = Days.add(-1, to: day) }
        var n = 0
        while days.contains(day) { n += 1; day = Days.add(-1, to: day) }
        return n
    }

    // ── Pomodoro ──
    var pomoMode: Bool { store.s.focusMode == "pomodoro" }
    var pomoActive: Bool { store.s.pomoActive }
    var round: Int { min(Self.rounds, max(1, store.s.pomoRound)) }
    var onBreak: Bool { pomoActive && store.s.pomoBreakUntil != nil }
    var longBreakNow: Bool { onBreak && store.s.pomoLongBreak }
    var studying: Bool { pomoActive && !onBreak && running }
    var breakRemaining: TimeInterval { max(0, store.s.pomoBreakUntil?.timeIntervalSinceNow ?? 0) }
    var breakMinutes: Int { store.s.pomoBreakMinutes }

    /// The plan picked in the tab (custom = your own minutes).
    var selectedPlan: PomoPlan {
        if store.s.pomoPlan == "custom" {
            return PomoPlan(key: "custom", name: "Tự chỉnh", study: min(180, max(5, store.s.pomoCustomStudy)), rest: min(60, max(1, store.s.pomoCustomBreak)), hint: "tuỳ bạn")
        }
        return Self.plans.first { $0.key == store.s.pomoPlan } ?? Self.plans[0]
    }

    func setMode(_ mode: String) {
        if running || onBreak || store.s.focusMode == mode { return }
        store.change { $0.focusMode = mode }
    }

    func startPomodoro(_ plan: PomoPlan, kind: TreeKind) {
        if running { return }
        store.change { s in
            s.pomoActive = true; s.pomoRound = 1; s.pomoStudy = plan.study; s.pomoBreak = plan.rest
            s.pomoBreakUntil = nil; s.pomoKind = kind.rawValue
        }
        start(minutes: plan.study, kind: kind)
    }

    func skipBreak() { if onBreak { endBreak() } }

    func stopPomodoro() { store.change { $0.pomoActive = false; $0.pomoBreakUntil = nil } }

    private func roundFinished(_ session: FocusSession) {
        guard pomoActive, store.s.pomoBreakUntil == nil else { return }
        if !session.success { stopPomodoro(); return }
        let last = round >= Self.rounds
        let mins = last ? PomoPlan(key: "", name: "", study: store.s.pomoStudy, rest: store.s.pomoBreak, hint: "").longBreak : store.s.pomoBreak
        store.change { s in
            s.pomoLongBreak = last; s.pomoBreakMinutes = mins
            s.pomoBreakUntil = Date().addingTimeInterval(TimeInterval(mins * 60))
        }
        onBreakStarted?(round, mins, last)
    }

    private func pomoTick() {
        guard pomoActive, let until = store.s.pomoBreakUntil, Date() >= until else { return }
        // The Mac was asleep long past the rest: don't start a round out of nowhere
        if Date().timeIntervalSince(until) > 30 * 60 { stopPomodoro(); return }
        endBreak()
    }

    private func endBreak() {
        let wasLong = store.s.pomoLongBreak
        if wasLong {
            store.change { $0.pomoBreakUntil = nil; $0.pomoActive = false }
            onCycleDone?()
            return
        }
        store.change { $0.pomoBreakUntil = nil; $0.pomoRound = min(Self.rounds, max(1, $0.pomoRound)) + 1 }
        start(minutes: store.s.pomoStudy, kind: TreeKind.parse(store.s.pomoKind))
        onRoundStarted?(round)
    }

    // ── Deep focus: nudges when something on the list is in front (nothing is blocked) ──
    var deepEnabled: Bool { store.s.deepFocus }
    func setDeep(_ on: Bool) { store.change { $0.deepFocus = on } }
    private var deepCounter = 0

    private func deepTick() {
        deepCounter += 1
        guard deepCounter % 2 == 0 else { return }   // every 2 s, like Windows
        guard deepEnabled, running, store.s.readWindowTitles else { if distraction != nil { distraction = nil }; return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let hit = Self.match(self.store.s.deepFocusList)
            DispatchQueue.main.async {
                guard let hit else { if self.distraction != nil { self.distraction = nil }; return }
                let fresh = hit != self.distraction
                self.distraction = hit
                if fresh || Date().timeIntervalSince(self.lastNudge) >= 20 {
                    self.lastNudge = Date()
                    self.onDistracted?(hit)
                }
            }
        }
    }

    /// Which item of the list the app in front (or its browser tab's title) matches.
    private static func match(_ list: [String]) -> String? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let appName = app.localizedName ?? ""
        var title = ""
        // The tab in front, for browsers (macOS asks once to allow this)
        let scripts: [String: String] = [
            "com.google.Chrome": "tell application \"Google Chrome\" to get title of active tab of front window",
            "com.microsoft.edgemac": "tell application \"Microsoft Edge\" to get title of active tab of front window",
            "com.brave.Browser": "tell application \"Brave Browser\" to get title of active tab of front window",
            "com.apple.Safari": "tell application \"Safari\" to get name of current tab of front window",
            "company.thebrowser.Browser": "tell application \"Arc\" to get title of active tab of front window",
        ]
        if let id = app.bundleIdentifier, let src = scripts[id] {
            var err: NSDictionary?
            title = NSAppleScript(source: src)?.executeAndReturnError(&err).stringValue ?? ""
        }
        for item in list where !item.trimmingCharacters(in: .whitespaces).isEmpty {
            if title.localizedCaseInsensitiveContains(item) || appName.replacingOccurrences(of: " ", with: "").lowercased() == item.replacingOccurrences(of: " ", with: "").lowercased()
                || appName.localizedCaseInsensitiveContains(item) { return item }
        }
        return nil
    }

    func addDistraction(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !store.s.deepFocusList.contains(where: { $0.lowercased() == t.lowercased() }) else { return }
        store.change { $0.deepFocusList.append(t) }
    }
    func removeDistraction(_ text: String) { store.change { $0.deepFocusList.removeAll { $0 == text } } }

    // For pictures
    func preview(sessions: [FocusSession], running: (Int, Double, TreeKind)?) {
        log = sessions
        if let (mins, done, kind) = running {
            store.change { $0.focusStart = Date().addingTimeInterval(-TimeInterval(mins * 60) * done); $0.focusMinutes = mins; $0.focusKind = kind.rawValue }
        }
    }
}
