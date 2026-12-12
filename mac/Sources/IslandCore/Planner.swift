import Foundation

/// A deadline to count down to; reminders already sent are remembered (Windows: Deadline).
public struct Deadline: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var title = ""
    public var due = Date()
    public var warned24h = false
    public var warned1h = false
    public var warnedDue = false
    /// Reminder steps already shown ("3d", "1d", "6h", "1h", "15m", "due"). Optional so older
    /// saved lists still load.
    public var warnedSteps: [String]?
    /// An exam ("Thi …"): counted down in days, a notice each morning.
    public var exam = false
    /// Only a day was given (no time).
    public var noTime = false
    /// Brought in from a linked sheet (its key); replaced when that sheet is read again.
    public var source: String?
    public init(title: String = "", due: Date = Date(), exam: Bool = false, noTime: Bool = false, source: String? = nil) {
        self.title = title; self.due = due; self.exam = exam; self.noTime = noTime; self.source = source
    }
}

/// A line typed without a time: kept as a note.
public struct QuickNote: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var text = ""
    public var time = Date()
    public init(text: String, time: Date = Date()) { self.text = text; self.time = time }
}

/// Reading what's typed into Hạn chót, and the ways times are said. Port of DeadlineService's statics.
public enum DeadlineText {
    static let dateRx = Rx(#"(?<!\d)(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?(?!\d)"#)
    static let timeRx = Rx.ci(#"(?<![\d/])(\d{1,2})(?:\s*(?:h|g|giờ|:)\s*(\d{2})?)(?:\s*(sáng|chiều|tối|trưa|pm|am))?(?![\p{L}\d])"#)
    static let wordRx = Rx.ci(#"(?<!\p{L})(hôm nay|nay|ngày mai|mai|ngày mốt|mốt|tuần sau|thứ\s*([2-7]|hai|ba|tư|năm|sáu|bảy)|chủ nhật|cn)(?!\p{L})"#)
    static let filler = Rx.ci(#"(?<!\p{L})(lúc|vào|ngày|hạn|deadline|trước)(?!\p{L})\s*$"#)
    static let whenWords = Rx.ci(#"(?<!\p{L})(buổi\s+)?(sáng|trưa|chiều|tối|đêm|khuya)(?!\p{L})|(?<!\p{L})(lúc|vào lúc|vào|hạn chót|hạn|deadline)(?=\s|$)"#)

    public static func parse(_ text: String, now: Date) -> (title: String, due: Date)? {
        var rest = " " + text.trimmed + " "
        var date: Date?
        var time: Int?
        let today = Days.startOfDay(now)

        if let m = dateRx.match(rest), let day = Int(m.group(1)!), let month = Int(m.group(2)!) {
            var year = Days.year(now)
            if let ys = m.group(3), let y = Int(ys) { year = y < 100 ? y + 2000 : y }
            if month >= 1 && month <= 12 && day >= 1 && day <= Days.daysInMonth(year, month), var d = Days.make(year, month, day) {
                if m.group(3) == nil && d < Days.add(-1, to: today) { d = Days.calendar.date(byAdding: .year, value: 1, to: d)! }
                date = d
                rest = rest.removing(m.range, insert: " ")
            }
        }
        if date == nil, let w = wordRx.match(rest) {
            let word = w.value.lowercased()
            switch word {
            case "hôm nay", "nay": date = today
            case "ngày mai", "mai": date = Days.add(1, to: today)
            case "ngày mốt", "mốt": date = Days.add(2, to: today)
            case "tuần sau": date = Days.add(7, to: today)
            default: date = nextWeekday(now, word)
            }
            rest = rest.removing(w.range, insert: " ")
        }
        if let t = timeRx.match(rest), var h = Int(t.group(1)!) {
            let min = Int(t.group(2) ?? "") ?? 0
            let part = (t.group(3) ?? "").lowercased()
            if ["chiều", "tối", "pm"].contains(part) && h < 12 { h += 12 }
            if part == "trưa" && h < 6 { h += 12 }
            if h <= 23 && min <= 59 {
                time = h * 60 + min
                rest = rest.removing(t.range, insert: " ")
            }
        }
        if date == nil && time == nil { return nil }
        var due: Date
        if let date { due = Days.at(date, minutes: time ?? 23 * 60 + 59) }
        else {
            due = Days.at(today, minutes: time!)
            if due <= now { due = Days.add(1, to: due) }
        }
        if let tm = time, tm < 12 * 60, rest.has(#"(?<!\p{L})(chiều|tối)(?!\p{L})"#) {
            let t2 = tm + 12 * 60
            due = Days.at(date ?? Days.startOfDay(due), minutes: t2)
            if date == nil && due <= now { due = Days.add(1, to: due) }
        }
        var title = whenWords.replace(rest, " ")
        title = Rx(#"\s+"#).replace(title, " ").trim(" ,-·:")
        title = filler.replace(title, "").trim(" ,-·:")
        return (title.capitalisedFirst, due)
    }

    static func nextWeekday(_ now: Date, _ word: String) -> Date {
        let target: Int   // ISO
        if word.hasPrefix("chủ") || word == "cn" { target = 7 }
        else if word.hasSuffix("2") || word.hasSuffix("hai") { target = 1 }
        else if word.hasSuffix("3") || word.hasSuffix("ba") { target = 2 }
        else if word.hasSuffix("4") || word.hasSuffix("tư") { target = 3 }
        else if word.hasSuffix("5") || word.hasSuffix("năm") { target = 4 }
        else if word.hasSuffix("6") || word.hasSuffix("sáu") { target = 5 }
        else { target = 6 }
        var add = (target - Days.iso(now) + 7) % 7
        if add == 0 { add = 7 }
        return Days.add(add, to: Days.startOfDay(now))
    }

    /// "Thi PE PRO192 20/11 7h30", "Kiểm tra giữa kỳ MAD 18/11": counted down by days.
    public static func isExamTitle(_ title: String) -> Bool { title.has(#"^(thi|kiểm tra|ktra|exam|pe|fe)(?!\p{L})"#) }

    /// The text that puts a deadline back in the box for editing: "Nộp báo cáo 15/11/2026 17:00".
    public static func editText(_ d: Deadline) -> String {
        let f = DateFormatter(); f.calendar = Days.calendar; f.timeZone = Days.calendar.timeZone
        f.dateFormat = "dd/MM/yyyy HH:mm"
        return "\(d.title) \(f.string(from: d.due))"
    }

    /// "còn 2 ngày", "còn 3 giờ 20 phút", "quá hạn 1 giờ".
    public static func left(_ due: Date, now: Date) -> String {
        var t = due.timeIntervalSince(now)
        let late = t < 0
        if late { t = -t }
        let totalDays = t / 86400, totalHours = t / 3600
        let hours = Int(t / 3600) % 24, minutes = Int(t / 60) % 60
        let s: String
        if totalDays >= 1 { s = "\(Int(totalDays)) ngày" + (hours > 0 && totalDays < 3 ? " \(hours) giờ" : "") }
        else if totalHours >= 1 { s = "\(Int(totalHours)) giờ" + (minutes > 0 ? " \(minutes) phút" : "") }
        else { s = "\(max(1, Int((t / 60).rounded(.up)))) phút" }
        return late ? "quá hạn \(s)" : "còn \(s)"
    }

    /// "còn 6 ngày", "ngày mai", "hôm nay 7:30" for an exam.
    public static func daysLeft(_ due: Date, now: Date) -> String {
        let days = Days.between(now, due)
        switch days {
        case ..<0: return "đã thi"
        case 0: return due > now ? "hôm nay \(hhmm(due))" : "đang thi"
        case 1: return "ngày mai"
        default: return "còn \(days) ngày"
        }
    }

    public static func hhmm(_ d: Date) -> String {
        let m = Days.minutesOfDay(d)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }
}

/// A quick countdown typed into the Hạn chót box: "15p nấu mì", "1h30p giặt đồ".
public enum QuickTimer {
    public static let maxMinutes = 12 * 60
    static let lengthRx = Rx.ci(#"(?<![\p{L}\d:/])(?:(?<h>\d{1,2})\s*(?:h|g|giờ|tiếng)\s*)?(?<m>\d{1,3})\s*(?:phút|ph|p|min|m|')(?![\p{L}\d])"#)
    static let leadRx = Rx.ci(#"^\s*(?:hẹn\s*giờ|đếm\s*ngược|timer)\s*[:\-]?\s*"#)

    public static func parse(_ text: String) -> (minutes: Int, label: String)? {
        if text.trimmed.isEmpty { return nil }
        let ms = lengthRx.matches(text)
        guard ms.count == 1, let m = ms.first else { return nil }
        let hours = Int(m.group("h") ?? "") ?? 0
        let minutes = hours * 60 + (Int(m.group("m") ?? "") ?? 0)
        if minutes < 1 || minutes > maxMinutes { return nil }
        var label = (text.utf16Prefix(m.index) + " " + text.utf16Suffix(from: m.index + m.length)).trimmed
        label = leadRx.replace(label, "")
        label = Rx.ci(#"^(?:sau|trong|nữa)\s+|\s+(?:nữa|sau)$"#).replace(label, "")
        label = Rx(#"\s{2,}"#).replace(label, " ").trim(" ,-:·")
        label = label.isEmpty ? "Hẹn giờ" : label.capitalisedFirst
        return (minutes, label)
    }

    /// "12:05" or "1:02:05" left.
    public static func format(_ left: TimeInterval) -> String {
        let s = max(0, Int(left))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }
}

/// Sorting what a sheet holds, kinds of session, and the ways the timetable talks about time.
public enum Timetable {
    public struct SheetPreview {
        public var url: String, title: String
        public var weekly: [ClassSlot], dated: [ClassSlot], exams: [ClassSlot], due: [ClassSlot]
        public var mode: String
        public var isEmpty: Bool { weekly.count + dated.count + exams.count + due.count == 0 }

        /// "70 buổi hằng tuần · 5 lịch thi (18/11 Thi Toán…) · 3 buổi theo ngày".
        public var summary: String {
            func ddmm(_ d: Date?) -> String { d.map { String(format: "%02d/%02d", Days.day($0), Days.month($0)) } ?? "" }
            func firstTwo(_ l: [ClassSlot]) -> String {
                l.sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }.prefix(2).map { "\(ddmm($0.date)) \($0.subject)" }.joined(separator: ", ")
                    + (l.count > 2 ? "…" : "")
            }
            var parts: [String] = []
            if !weekly.isEmpty { parts.append("\(weekly.count) buổi hằng tuần") }
            if !exams.isEmpty { parts.append("\(exams.count) lịch thi (\(firstTwo(exams)))") }
            if !due.isEmpty { parts.append("\(due.count) hạn chót (\(firstTwo(due)))") }
            if !dated.isEmpty { parts.append("\(dated.count) buổi theo ngày") }
            return parts.joined(separator: " · ")
        }
    }

    /// Weekly sessions stay; dated exams (by name, or an exam sheet) and deadlines (no time, or a
    /// deadline sheet) go to Hạn chót; the rest are sessions on that day. "classes" keeps all.
    public static func sort(url: String, title: String, _ all: [ClassSlot], mode: String, examSheet: Bool, deadlineSheet: Bool = false) -> SheetPreview {
        func exam(_ c: ClassSlot) -> Bool { c.date != nil && mode != "classes" && (mode == "exams" || examSheet || ScheduleImport.looksLikeExam(c.subject)) }
        func due(_ c: ClassSlot) -> Bool { c.date != nil && mode != "classes" && !exam(c) && (c.allDay || deadlineSheet) }
        return SheetPreview(url: url, title: title,
                            weekly: all.filter { $0.date == nil },
                            dated: all.filter { $0.date != nil && !exam($0) && !due($0) },
                            exams: all.filter(exam), due: all.filter(due), mode: mode)
    }

    /// What kind of session, from its name: "teach" (Dạy …), "self" (Luyện …, BTVN …, Tự học, Ôn …),
    /// "extra" (a teacher named: thầy / cô), else "class". A kind picked by hand wins.
    public static func kind(_ subject: String, picked: [String: String] = [:]) -> String {
        let s = subject.trimmed.lowercased()
        if let k = picked[s] { return k }
        if s.has(#"^(dạy|day)\b"#) { return "teach" }
        if s.has(#"^(luyện|luyen|btvn|tự học|tu hoc|ôn|on tap|bù|làm bài)"#) { return "self" }
        if s.has(#"(?<!\p{L})(thầy|cô)(?!\p{L})"#) { return "extra" }
        return "class"
    }

    /// "7:30", "13:00".
    public static func hm(_ minutes: Int) -> String { "\((minutes / 60) % 24):" + String(format: "%02d", minutes % 60) }

    /// "1 giờ 20 phút", "15 phút".
    public static func until(_ seconds: TimeInterval) -> String {
        let t = max(0, seconds)
        if t >= 3600 { let m = Int(t / 60) % 60; return "\(Int(t / 3600)) giờ" + (m > 0 ? " \(m) phút" : "") }
        return "\(max(1, Int((t / 60).rounded(.up)))) phút"
    }

    public static let weekdays = ["Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"]
    public static let shortDays = ["CN", "T2", "T3", "T4", "T5", "T6", "T7"]
    /// Name of the day (Windows: Weekdays[(int)DayOfWeek]).
    public static func dayName(_ d: Date) -> String { weekdays[Days.calendar.component(.weekday, from: d) - 1] }
    public static func shortDay(_ d: Date) -> String { shortDays[Days.calendar.component(.weekday, from: d) - 1] }

    /// "vừa xong", "5 phút trước", "Hôm qua 21:30".
    public static func ago(_ time: Date, now: Date = Date()) -> String {
        let d = now.timeIntervalSince(time)
        if d < 45 { return "vừa xong" }
        if d < 3600 { return "\(max(1, Int(d / 60))) phút trước" }
        if Days.startOfDay(time) == Days.startOfDay(now) { return d < 6 * 3600 ? "\(Int(d / 3600)) giờ trước" : DeadlineText.hhmm(time) }
        if Days.startOfDay(time) == Days.add(-1, to: Days.startOfDay(now)) { return "Hôm qua " + DeadlineText.hhmm(time) }
        return String(format: "%02d/%02d ", Days.day(time), Days.month(time)) + DeadlineText.hhmm(time)
    }
}
