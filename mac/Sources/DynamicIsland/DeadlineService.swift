import Foundation
import Combine
import IslandCore

/// Hạn chót: type "Nộp báo cáo PRO 15/11 17h" and it's kept with its due time. Reminds a day
/// before, an hour before and when it's due; old ones go two days after. Exams are counted down
/// in days with a notice each morning; lines without a time are kept as notes.
/// (Port of the Windows DeadlineService.)
final class DeadlineService: ObservableObject {
    private let store = Store.shared
    private var bag = Set<AnyCancellable>()
    private var timer: Timer?
    private var lastSummaryHour = -1
    private var lastReminder = Date.distantPast

    /// A deadline and how soon: "24h", "1h" or "due".
    var onRemind: ((Deadline, String) -> Void)?
    /// About once an hour (8:00–22:00), the nearest deadlines.
    var onSummary: (([Deadline]) -> Void)?
    /// Once a day from 7:00: exams in the next 14 days.
    var onExamNotice: (([Deadline]) -> Void)?

    init() {
        store.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.check() }
    }

    var items: [Deadline] { store.s.deadlines.sorted { $0.due < $1.due } }
    var notes: [QuickNote] { store.s.notes.sorted { $0.time > $1.time } }
    var next: Deadline? { items.first { $0.due > Date() } }
    var exams: [Deadline] { items.filter { $0.exam && $0.due > Date().addingTimeInterval(-3 * 3600) } }

    /// Something to worry about: a deadline within the hour, or an exam today.
    var pressing: Bool {
        let now = Date()
        return store.s.deadlines.contains { d in
            (d.due > now && d.due.timeIntervalSince(now) <= 3600) ||
            (d.exam && Days.startOfDay(d.due) == Days.startOfDay(now) && d.due > now.addingTimeInterval(-3 * 3600))
        }
    }

    private static let needDate = "Thêm ngày nhé, vd: 15/11 17h · mai 9h · thứ 6"

    /// Adds from one typed line; the problem to show, or nil.
    @discardableResult
    func add(_ text: String) -> String? {
        guard let p = DeadlineText.parse(text, now: Date()) else { return Self.needDate }
        if p.title.isEmpty { return "Thêm tên công việc nhé" }
        var d = Deadline(title: p.title, due: p.due, exam: DeadlineText.isExamTitle(p.title))
        markWindows(&d)
        store.change { $0.deadlines.append(d) }
        return nil
    }

    func update(_ id: UUID, text: String) -> String? {
        guard let i = store.s.deadlines.firstIndex(where: { $0.id == id }) else { return "Hạn chót này không còn nữa" }
        guard let p = DeadlineText.parse(text, now: Date()) else { return Self.needDate }
        if p.title.isEmpty { return "Thêm tên công việc nhé" }
        store.change { s in
            s.deadlines[i].title = p.title
            s.deadlines[i].exam = DeadlineText.isExamTitle(p.title)
            if s.deadlines[i].due != p.due {
                s.deadlines[i].due = p.due
                self.markWindows(&s.deadlines[i])
            }
        }
        return nil
    }

    /// Already within a window: don't fire that reminder at once.
    private func markWindows(_ d: inout Deadline) {
        let left = d.due.timeIntervalSinceNow
        d.warned24h = left <= 86400
        d.warned1h = left <= 3600
        d.warnedDue = left <= 0
    }

    func remove(_ id: UUID) { store.change { $0.deadlines.removeAll { $0.id == id } } }

    // ── Notes ──
    func addNote(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return }
        store.change { $0.notes.append(QuickNote(text: t)) }
    }
    func updateNote(_ id: UUID, text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let i = store.s.notes.firstIndex(where: { $0.id == id }) else { return }
        store.change { $0.notes[i].text = t }
    }
    func removeNote(_ id: UUID) { store.change { $0.notes.removeAll { $0.id == id } } }

    /// The exams and deadlines from one linked sheet take the place of the ones it gave before.
    func replaceFromSource(_ source: String, _ list: [Deadline]) {
        store.change { s in
            let old = s.deadlines.filter { $0.source == source }
            s.deadlines.removeAll { $0.source == source }
            let now = Date()
            for var d in list {
                d.source = source
                if let same = old.first(where: { $0.title == d.title && $0.due == d.due }) {
                    d.id = same.id; d.warned24h = same.warned24h; d.warned1h = same.warned1h; d.warnedDue = same.warnedDue
                } else {
                    d.warned24h = d.due <= now.addingTimeInterval(86400)
                    d.warned1h = d.due <= now.addingTimeInterval(3600)
                    d.warnedDue = d.due <= now
                }
                if d.exam && d.noTime { d.warned1h = true; d.warnedDue = true }
                s.deadlines.append(d)
            }
        }
    }

    // ── Every 30 s ──
    /// Reminder steps, furthest first: (name, seconds before the time).
    static let steps: [(String, TimeInterval)] = [("3d", 3 * 86400), ("1d", 86400), ("6h", 6 * 3600), ("1h", 3600), ("15m", 900), ("due", 0)]

    func check() {
        let now = Date()
        var fired: [(Deadline, String)] = []
        var s = store.s
        var dirty = false
        s.deadlines.removeAll { d in
            if d.due.timeIntervalSince(now) < -2 * 86400 { dirty = true; return true }
            return false
        }
        // More reminders so nothing is missed: 3 days, 1 day, 6 hours, 1 hour, 15 minutes and at
        // the time. Only the closest step fires (one added 2 days ahead gets "3d" now, then "1d"…);
        // the steps before it count as done.
        for i in s.deadlines.indices {
            let left = s.deadlines[i].due.timeIntervalSince(now)
            if left < -3600 { continue }
            var done = Set(s.deadlines[i].warnedSteps ?? [])
            if s.deadlines[i].warnedDue { done.insert("due") }
            guard let at = Self.steps.lastIndex(where: { left <= $0.1 }) else { continue }
            let step = Self.steps[at].0
            if done.contains(step) { continue }
            for k in 0...at { done.insert(Self.steps[k].0) }
            s.deadlines[i].warnedSteps = Self.steps.map(\.0).filter { done.contains($0) }
            if step == "due" { s.deadlines[i].warnedDue = true }
            if left <= 3600 { s.deadlines[i].warned1h = true }
            s.deadlines[i].warned24h = true
            dirty = true; lastReminder = now
            fired.append((s.deadlines[i], step))
        }
        let hour = Days.calendar.component(.hour, from: now), minute = Days.calendar.component(.minute, from: now)
        var summary: [Deadline]?
        if hour >= 8 && hour <= 22 && hour != lastSummaryHour && minute < 10 {
            lastSummaryHour = hour
            let next = s.deadlines.filter { $0.due > now.addingTimeInterval(-12 * 3600) }.sorted { $0.due < $1.due }.prefix(3)
            if !next.isEmpty && now.timeIntervalSince(lastReminder) > 15 * 60 { summary = Array(next) }
        }
        var examList: [Deadline]?
        if hour >= 7 && (s.examNoticeDay.map { Days.startOfDay($0) } != Days.startOfDay(now)) {
            let exams = s.deadlines.filter { $0.exam && $0.due > now && Days.between(now, $0.due) <= 14 }.sorted { $0.due < $1.due }.prefix(2)
            s.examNoticeDay = Days.startOfDay(now)
            dirty = true
            if !exams.isEmpty { examList = Array(exams) }
        }
        if dirty { store.change { $0 = s } }
        for (d, k) in fired { onRemind?(d, k) }
        if let summary { onSummary?(summary) }
        if let examList { onExamNotice?(examList) }
    }
}
