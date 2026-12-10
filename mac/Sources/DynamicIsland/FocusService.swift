import Foundation

/// Trồng cây: a focus timer, free length or Pomodoro (study / rest, 4 rounds).
/// Every finished study round grows a tree and adds to your total.
final class FocusService: ObservableObject {
    struct Plan: Identifiable, Equatable {
        let id: String, name: String, study: Int, rest: Int
    }
    static let plans = [
        Plan(id: "short", name: "Ngắn", study: 25, rest: 5),
        Plan(id: "mid", name: "Vừa", study: 45, rest: 10),
        Plan(id: "deep", name: "Sâu", study: 50, rest: 10),
        Plan(id: "long", name: "Dài", study: 90, rest: 20),
    ]
    static let rounds = 4

    @Published var pomodoro = UserDefaults.standard.bool(forKey: "focusPomodoro") {
        didSet { UserDefaults.standard.set(pomodoro, forKey: "focusPomodoro") }
    }
    @Published var minutes = max(5, UserDefaults.standard.integer(forKey: "focusMinutes") == 0 ? 25 : UserDefaults.standard.integer(forKey: "focusMinutes")) {
        didSet { UserDefaults.standard.set(minutes, forKey: "focusMinutes") }
    }
    @Published var plan = plans[0]

    @Published private(set) var running = false
    @Published private(set) var resting = false
    @Published private(set) var round = 1
    @Published private(set) var endsAt: Date?
    @Published private(set) var length: TimeInterval = 0
    @Published private(set) var totalMinutes = UserDefaults.standard.integer(forKey: "focusTotal")
    @Published private(set) var trees = UserDefaults.standard.integer(forKey: "focusTrees")

    /// (title, subtitle) to show on the island.
    var onFinish: (((String, String)) -> Void)?

    var remaining: TimeInterval { max(0, (endsAt ?? Date()).timeIntervalSinceNow) }
    var progress: Double { length > 0 ? 1 - remaining / length : 0 }

    func start() {
        round = 1
        begin(study: true)
    }

    private func begin(study: Bool) {
        resting = !study
        let m = study ? (pomodoro ? plan.study : minutes) : (round >= Self.rounds ? (plan.study <= 30 ? 15 : 20) : plan.rest)
        length = TimeInterval(m * 60)
        endsAt = Date().addingTimeInterval(length)
        running = true
    }

    /// Stop early: the tree being grown dies (a rest just ends).
    func stop() {
        let wasStudying = running && !resting
        running = false
        resting = false
        endsAt = nil
        if wasStudying { onFinish?(("Cây đã héo 🥀", "Lần sau cố gắng thêm chút nhé")) }
    }

    /// For pictures of the panel: a tree part-way grown.
    func preview(remaining: TimeInterval, length: TimeInterval) {
        self.length = length
        endsAt = Date().addingTimeInterval(remaining)
        running = true
        resting = false
    }

    func skipRest() { if resting { round += 1; begin(study: true) } }

    func tick() {
        guard running, remaining <= 0 else { objectWillChange.send(); return }
        if resting {
            if round >= Self.rounds {
                running = false; resting = false; endsAt = nil
                onFinish?(("Xong một vòng Pomodoro 🎉", "\(Self.rounds) phiên · \(Self.rounds) cây mới"))
            } else {
                round += 1
                begin(study: true)
                onFinish?(("Vào phiên \(round)/\(Self.rounds)", "\(plan.study) phút · một cây mới đang lớn"))
            }
            return
        }
        // A study round done: a tree
        let m = Int(length / 60)
        totalMinutes += m
        trees += 1
        UserDefaults.standard.set(totalMinutes, forKey: "focusTotal")
        UserDefaults.standard.set(trees, forKey: "focusTrees")
        if pomodoro {
            begin(study: false)
            let rest = Int(length / 60)
            onFinish?((round >= Self.rounds ? "Xong \(Self.rounds) phiên! Nghỉ dài \(rest) phút" : "Nghỉ \(rest) phút nhé",
                       "Cây đã lớn 🌳 · đứng dậy vươn vai"))
        } else {
            running = false
            endsAt = nil
            onFinish?(("Cây đã lớn 🌳", "\(m) phút tập trung · tổng \(totalMinutes / 60) giờ \(totalMinutes % 60) phút"))
        }
    }
}
