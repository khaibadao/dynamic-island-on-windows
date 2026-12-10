import Foundation

struct Deadline: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var due: Date
    var warnedDay = false
    var warnedHour = false
    var warnedDue = false
    var isExam: Bool { title.range(of: #"^(thi|kiểm tra|pe|fe)(?!\p{L})"#, options: [.regularExpression, .caseInsensitive]) != nil }
}

/// Hạn chót: type "Nộp báo cáo PRO 15/12 17h" (or "Thi PE mai 7h30"), get reminded
/// a day before, an hour before and when it's due.
final class DeadlineService: ObservableObject {
    @Published private(set) var items: [Deadline] = []
    var onRemind: ((Deadline, String) -> Void)?
    private let key = "deadlines"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([Deadline].self, from: data) { items = saved }
    }

    /// Adds from one typed line; returns a problem to show, or nil.
    func add(_ text: String) -> String? {
        guard let (title, due) = Self.parse(text, now: Date()) else {
            return "Chưa thấy ngày/giờ, vd: Nộp báo cáo 15/12 17h · Thi PE mai 7h30"
        }
        if title.isEmpty { return "Thiếu tên việc" }
        items.append(Deadline(title: title, due: due))
        sortAndSave()
        return nil
    }

    /// For pictures of the panel.
    func preview(_ list: [Deadline]) { items = list }

    func remove(_ d: Deadline) { items.removeAll { $0.id == d.id }; sortAndSave() }

    private func sortAndSave() {
        items.sort { $0.due < $1.due }
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: key) }
    }

    func tick() {
        let now = Date()
        var changed = false
        for i in items.indices {
            let left = items[i].due.timeIntervalSince(now)
            if !items[i].warnedDay, left <= 86_400, left > 3_600 { items[i].warnedDay = true; changed = true; onRemind?(items[i], "Còn 1 ngày") }
            if !items[i].warnedHour, left <= 3_600, left > 0 { items[i].warnedHour = true; changed = true; onRemind?(items[i], "Còn 1 giờ") }
            if !items[i].warnedDue, left <= 0, left > -600 { items[i].warnedDue = true; changed = true; onRemind?(items[i], "Đến hạn rồi!") }
        }
        // Gone a week after their time
        let before = items.count
        items.removeAll { $0.due < now.addingTimeInterval(-7 * 86_400) }
        if changed || items.count != before { sortAndSave() }
    }

    /// "còn 2 ngày", "còn 3 giờ", "còn 25 phút", "quá hạn".
    static func left(_ due: Date, now: Date) -> String {
        let s = due.timeIntervalSince(now)
        if s < 0 { return "quá hạn" }
        if s >= 86_400 { return "còn \(Int(s / 86_400)) ngày" }
        if s >= 3_600 { return "còn \(Int(s / 3_600)) giờ" }
        return "còn \(max(1, Int(s / 60))) phút"
    }

    // ── Reading a typed line ──
    static func parse(_ raw: String, now: Date) -> (String, Date)? {
        var text = " " + raw + " "
        let cal = Calendar.current
        var day: Date?
        var hour: Int?, minute = 0

        func take(_ pattern: String) -> [String]? {
            guard let rx = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = rx.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
            var groups: [String] = []
            for i in 0..<m.numberOfRanges {
                if let r = Range(m.range(at: i), in: text) { groups.append(String(text[r])) } else { groups.append("") }
            }
            if let r = Range(m.range, in: text) { text.replaceSubrange(r, with: " ") }
            return groups
        }

        if let g = take(#"(?<!\d)(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?(?!\d)"#), let d = Int(g[1]), let mo = Int(g[2]) {
            var y = Int(g[3]) ?? cal.component(.year, from: now)
            if y < 100 { y += 2000 }
            if var date = cal.date(from: DateComponents(year: y, month: mo, day: d)) {
                if g[3].isEmpty, date < cal.startOfDay(for: now).addingTimeInterval(-60 * 86_400) {
                    date = cal.date(byAdding: .year, value: 1, to: date) ?? date
                }
                day = date
            }
        } else if take(#"\s(ngày\s*)?mai\s"#) != nil {
            day = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))
        } else if take(#"\s(hôm nay|tối nay|chiều nay|sáng nay|nay)\s"#) != nil {
            day = cal.startOfDay(for: now)
        }

        if let g = take(#"(?<![\d/])(\d{1,2})\s*(?:h|g|giờ|:)\s*(\d{2})?(?!\d)"#), let h = Int(g[1]), h < 24 {
            hour = h
            minute = Int(g[2]) ?? 0
        }
        let evening = take(#"\s(chiều|tối|đêm|pm)\s"#) != nil
        _ = take(#"\s(sáng|trưa|am|lúc|vào|hạn|deadline)\s"#)
        if evening, let h = hour, h < 12 { hour = h + 12 }

        if day == nil && hour == nil { return nil }
        var date = day ?? cal.startOfDay(for: now)
        if let h = hour {
            date = cal.date(bySettingHour: h, minute: minute, second: 0, of: date) ?? date
            if day == nil, date < now { date = cal.date(byAdding: .day, value: 1, to: date) ?? date }
        } else {
            date = cal.date(bySettingHour: 23, minute: 59, second: 0, of: date) ?? date
        }
        var title = text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
        title = title.trimmingCharacters(in: CharacterSet(charactersIn: " -–:,."))
        if let first = title.first { title = first.uppercased() + title.dropFirst() }
        return (title, date)
    }
}
