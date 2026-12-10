import Foundation

/// One class: a weekday (or a single date), start and end (minutes after midnight; 1440 = until
/// midnight), subject and room. Same fields as the Windows app's ClassSlot.
public struct ClassSlot: Codable, Equatable, Identifiable {
    public var id = UUID()
    /// Monday = 1 … Sunday = 7 (ignored when `date` is set).
    public var weekday = 0
    /// A single day; nil = every week.
    public var date: Date?
    public var start = 0
    public var end = 0
    public var subject = ""
    public var room: String?
    /// "sheet", "file", "fap", "photo", "typed", or a linked sheet's key.
    public var origin: String?
    /// No time was written, only a day.
    public var allDay = false

    public init(weekday: Int = 0, date: Date? = nil, start: Int = 0, end: Int = 0, subject: String = "",
                room: String? = nil, origin: String? = nil, allDay: Bool = false) {
        self.weekday = weekday; self.date = date; self.start = start; self.end = end
        self.subject = subject; self.room = room; self.origin = origin; self.allDay = allDay
    }
}

/// Reads a timetable from what people have at hand: a table (Google Sheet, .csv, .xlsx), a
/// calendar file (.ics), the text copied from FAP's weekly timetable, or the words read out of
/// a photo of a timetable. A line-by-line port of the Windows app's ScheduleImport.
public enum ScheduleImport {
    static let codeRx = Rx(#"(?<![A-Za-z0-9])([A-Z]{2,4}\d{3}[a-zA-Z]?)(?![A-Za-z0-9])"#)
    static let rangeRx = Rx.ci(#"(?<!\d)(\d{1,2})\s*(?:[:.]\s*(\d{2})|[hg]\s*(\d{2})?)\s*(?:-|–|—|~|đến|to)\s*(\d{1,2})\s*(?:[:.]\s*(\d{2})|[hg]\s*(\d{2})?)(?!\d)"#)
    static let oneTimeRx = Rx.ci(#"^\s*(\d{1,2})\s*(?:[:hg.]\s*(\d{2})?)?\s*$"#)
    static let roomRx = Rx.ci(#"(?:\bat\s+|\bph(?:ò|o)ng\s*|\broom\s*|\bP\.\s?)([A-Za-z0-9][A-Za-z0-9.\-]*\d[A-Za-z0-9.\-]*)"#)
    static let dayMonthRx = Rx(#"(?<!\d)(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?(?!\d)"#)

    /// FPT's usual slots, for a timetable that only says "Slot 3".
    static let fptSlots: [(Int, Int)] = [
        (420, 420), (450, 590), (600, 740), (770, 910), (920, 1060), (1070, 1210), (1220, 1360),
    ]

    // ── Weekday words ──
    /// Monday = 1 … Sunday = 7 from "Thứ 2", "T2", "2", "Mon", "Monday", "CN", "Chủ nhật"; 0 if not a day.
    public static func weekday(_ text: String) -> Int {
        var t = text.trimmed.lowercased().replacingOccurrences(of: ".", with: "")
        t = Rx(#"\s+"#).replace(t, " ")
        if t.isEmpty { return 0 }
        if ["cn", "chủ nhật", "chu nhat", "sun", "sunday", "su"].contains(t) { return 7 }
        let en = ["mon", "tue", "wed", "thu", "fri", "sat"], enLong = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        for i in 0..<6 where t == en[i] || t == enLong[i] { return i + 1 }
        let vi = ["hai", "ba", "tư", "năm", "sáu", "bảy"]
        var n: String?
        if let m = Rx(#"^(?:thứ|thu|t)\s*([2-7]|hai|ba|tư|tu|năm|nam|sáu|sau|bảy|bay)$"#).match(t) { n = m.group(1) }
        else if Rx(#"^[2-7]$"#).isMatch(t) { n = t }
        guard var word = n else { return 0 }
        if let k = Int(word) { return k - 1 }
        word = ["tu": "tư", "nam": "năm", "sau": "sáu", "bay": "bảy"][word] ?? word
        if let idx = vi.firstIndex(of: word) { return idx + 1 }
        return 0
    }

    static func time(_ text: String) -> Int? {
        guard let m = oneTimeRx.match(text), let h = Int(m.group(1) ?? "") else { return nil }
        let min = m.group(2).flatMap(Int.init) ?? 0
        return h >= 0 && h < 24 && min < 60 ? h * 60 + min : nil
    }

    static func range(_ text: String) -> (Int, Int)? { rangeAt(text)?.0 }

    static func rangeAt(_ text: String) -> ((Int, Int), RxMatch)? {
        guard let m = rangeRx.match(text) else { return nil }
        func mins(_ a: Int, _ b: Int) -> Int { Int(m.group(a) ?? "") ?? Int(m.group(b) ?? "") ?? 0 }
        guard let h1 = Int(m.group(1) ?? ""), let h2 = Int(m.group(4) ?? "") else { return nil }
        let m1 = mins(2, 3), m2 = mins(5, 6)
        if h1 > 23 || h2 > 24 || m1 > 59 || m2 > 59 { return nil }
        let a = h1 * 60 + m1
        var b = h2 * 60 + m2
        if b <= a && h2 == 0 { b += 1440 }   // "22h30-0h": until midnight
        return b > a ? ((a, b), m) : nil
    }

    // ── A table: Google Sheet / .csv / .xlsx ──
    public static func fromTable(_ rows: [[String]], origin: String, today: Date = Date()) -> [ClassSlot] {
        var result: [ClassSlot] = []
        if rows.isEmpty { return result }

        // Grid layout: a row with at least 5 weekday names
        for r in 0..<min(rows.count, 6) {
            let dayCols = rows[r].enumerated().map { (day: weekday($0.element), col: $0.offset) }.filter { $0.day > 0 }
            if dayCols.count >= 5 {
                return fromGrid(Array(rows.dropFirst(r + 1)), Dictionary(dayCols.map { ($0.col, $0.day) }, uniquingKeysWith: { a, _ in a }), origin: origin)
            }
        }
        // Grid by date: a row with at least 3 dates across
        for r in 0..<min(rows.count, 6) {
            let dateCols = rows[r].enumerated().compactMap { (i, c) -> (Int, Date)? in
                guard c.trimmed.count <= 20, let d = dateIn(c, today: today) else { return nil }
                return (i, d)
            }
            if dateCols.count >= 3 {
                let dates = Dictionary(dateCols, uniquingKeysWith: { a, _ in a })
                return fromGrid(Array(rows.dropFirst(r + 1)), dates.mapValues { Days.iso($0) }, origin: origin, dates: dates)
            }
        }

        // Find the header row
        var header = -1
        var cDay = -1, cStart = -1, cEnd = -1, cSubject = -1, cRoom = -1, cTime = -1, cDate = -1, cDone = -1
        var r = 0
        while r < min(rows.count, 8) && header < 0 {
            for (c, cell) in rows[r].enumerated() {
                let h = cell.trimmed.lowercased()
                if h.isEmpty { continue }
                if cDate < 0 && h.has(#"^(ngày|ngay|date|hạn|han|deadline|due)"#) { cDate = c }
                else if cDay < 0 && h.has(#"^(thứ|thu|day|weekday|ngày trong tuần)"#) { cDay = c }
                else if cStart < 0 && h.has(#"(bắt đầu|bat dau|start|^từ|^tu$|giờ vào|from)"#) { cStart = c }
                else if cEnd < 0 && h.has(#"(kết thúc|ket thuc|end|^đến|^den$|giờ ra|^to$)"#) { cEnd = c }
                else if cSubject < 0 && h.has(#"(môn|mon hoc|subject|course|học phần|lớp|class|công việc|cong viec|^việc|nội dung|task|^tên|title|sự kiện|event|bài tập|assignment)"#) { cSubject = c }
                else if cDone < 0 && h.has(#"(tiến độ|tien do|trạng thái|trang thai|status|check|xong|done)"#) { cDone = c }
                else if cRoom < 0 && h.has(#"(phòng|phong|room|địa điểm|location)"#) { cRoom = c }
                else if cTime < 0 && h.has(#"^(giờ|gio|time|thời gian|ca|slot|tiết)"#) { cTime = c }
            }
            if cSubject >= 0 && (((cDay >= 0 || cDate >= 0) && (cStart >= 0 || cTime >= 0)) || cDate >= 0) { header = r }
            else { cDay = -1; cStart = -1; cEnd = -1; cSubject = -1; cRoom = -1; cTime = -1; cDate = -1; cDone = -1 }
            r += 1
        }
        if header < 0 {
            let dated = fromDatedRows(rows, origin: origin, today: today)
            return !dated.isEmpty ? dated : fromText(rows.map { $0.joined(separator: "\t") }.joined(separator: "\n"), origin: origin, today: today)
        }

        for row in rows.dropFirst(header + 1) {
            func cell(_ c: Int) -> String { c >= 0 && c < row.count ? row[c].trimmed : "" }
            let subject = cell(cSubject)
            if subject.isEmpty { continue }
            if cDone >= 0 && isDone(cell(cDone)) { continue }

            var start = time(cell(cStart)), end = time(cell(cEnd))
            if let rg = range(cell(cTime)) { (start, end) = (rg.0, rg.1) }
            else if let rg2 = range(cell(cStart)) { (start, end) = (rg2.0, rg2.1) }
            else if start == nil, let sm = Rx(#"\d+"#).match(cell(cTime)), let slot = Int(sm.value), slot >= 1 && slot < 7 {
                (start, end) = (fptSlots[slot].0, fptSlots[slot].1)
            }
            let date = cDate >= 0 ? dateIn(cell(cDate), today: today) : nil
            let allDay = start == nil
            if allDay && date == nil { continue }
            let s = start ?? 420
            let e = end ?? s + (allDay ? 60 : 90)
            let wd = date.map { Days.iso($0) } ?? weekday(cell(cDay))
            if wd == 0 { continue }
            result.append(ClassSlot(weekday: wd, date: date, start: s, end: e, subject: subject,
                                    room: nullIfEmpty(cell(cRoom)), origin: origin, allDay: allDay))
        }
        return result
    }

    static func fromGrid(_ rows: [[String]], _ dayOfColumn: [Int: Int], origin: String, dates: [Int: Date]? = nil) -> [ClassSlot] {
        var result: [ClassSlot] = []
        let firstDay = dayOfColumn.keys.min() ?? 0
        func side(_ row: [String]) -> String { row.prefix(min(firstDay, row.count)).joined(separator: " ") }
        let starts: [Int?] = rows.map { range(side($0))?.0 ?? time(lastTime(side($0))) }
        for (r, row) in rows.enumerated() {
            let first = side(row)
            var rowTime = range(first)
            if rowTime == nil, let sm = Rx.ci(#"(?:slot|ca|tiết|tiet)\s*(\d)"#).match(first), let slot = Int(sm.group(1) ?? ""), slot >= 1 && slot < 7 {
                rowTime = fptSlots[slot]
            }
            if rowTime == nil, let single = starts[r] {
                let next = starts.dropFirst(r + 1).first { $0 != nil && $0! > single } ?? nil
                rowTime = (single, next ?? single + 45)
            }
            for (col, day) in dayOfColumn.sorted(by: { $0.key < $1.key }) {
                if col >= row.count { continue }
                for var found in fromCell(row[col], rowTime) {
                    found.weekday = day
                    if let on = dates?[col] { found.date = on }
                    found.origin = origin
                    result.append(found)
                }
            }
        }
        return merge(dedupe(result))
    }

    /// The date in a cell: "18/11", "18/11/2026", "Thứ 3, 18-11", "2026-11-18". Without a year,
    /// the one that puts it nearest today.
    public static func dateIn(_ cell: String, today: Date = Date()) -> Date? {
        var d = 0, mo = 0, y = 0
        if let iso = Rx(#"(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)"#).match(cell) {
            y = Int(iso.group(1)!)!; mo = Int(iso.group(2)!)!; d = Int(iso.group(3)!)!
        } else {
            guard let m = Rx(#"(?<![\d:h])(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?(?![\d:])"#).match(cell) else { return nil }
            d = Int(m.group(1)!)!; mo = Int(m.group(2)!)!
            if let ys = m.group(3), let yy = Int(ys) { y = yy < 100 ? yy + 2000 : yy }
            else {
                let t = Days.startOfDay(today)
                y = Days.year(t)
                if mo >= 1 && mo <= 12, let first = Days.make(y, mo, 1) {
                    let sixBack = Days.calendar.date(byAdding: .month, value: -6, to: t)!
                    let sevenOn = Days.calendar.date(byAdding: .month, value: 7, to: t)!
                    if first < sixBack { y += 1 } else if first > sevenOn { y -= 1 }
                }
            }
        }
        if mo < 1 || mo > 12 || y < 2000 || y > 2100 || d < 1 || d > Days.daysInMonth(y, mo) { return nil }
        return Days.make(y, mo, d)
    }

    static func fromDatedRows(_ rows: [[String]], origin: String, today: Date) -> [ClassSlot] {
        var result: [ClassSlot] = []
        for row in rows {
            let cells = row.map { $0.trimmed }.filter { !$0.isEmpty }
            if cells.isEmpty { continue }
            guard let dateCell = cells.first(where: { dateIn($0, today: today) != nil }), let date = dateIn(dateCell, today: today) else { continue }
            let line = cells.filter { $0 != dateCell }.joined(separator: "  ")
            var rest = Rx(#"(?<![\d:h])\d{1,2}[/\-.]\d{1,2}(?:[/\-.]\d{2,4})?(?![\d:])"#).replace(dateCell, "")
            rest = Rx.ci(#"^\s*(thứ\s*\S+|chủ nhật|cn)[,\s]*"#).replace(rest, "").trim(" ,-")
            var slot = fromLine((rest.isEmpty ? "" : rest + " ") + line)
            if slot == nil {
                let name = Rx(#"\s+"#).replace(line, " ").trimmed
                if name.isEmpty || notAClass.isMatch(name) { continue }
                slot = ClassSlot(start: 420, end: 480, subject: name, allDay: true)
            }
            slot!.date = date
            slot!.weekday = Days.iso(date)
            slot!.origin = origin
            result.append(slot!)
        }
        return result.count >= 2 || (result.count == 1 && rows.count <= 3) ? dedupe(result) : []
    }

    static let examRx = Rx.ci(#"(?<!\p{L})(thi|kiểm tra|ktra|exam|final|midterm|giữa kỳ|cuối kỳ|bảo vệ|pe|fe)(?!\p{L})"#)
    /// An exam by its name: "Thi Toán", "PE PRO192", "Kiểm tra giữa kỳ".
    public static func looksLikeExam(_ subject: String) -> Bool { examRx.isMatch(subject) }

    /// "Hoàn thành", "Xong", "Done", a ticked box (TRUE), "✓" (but not "Chưa hoàn thành").
    static func isDone(_ cell: String) -> Bool {
        let t = cell.trimmed.lowercased()
        if t.isEmpty || t.has(#"chưa|chua|not|đang|dang|in progress|todo"#) { return false }
        return t.has(#"^(✓|✔|☑|x|true|yes|có|done|xong|đã xong|hoàn thành|hoan thanh|completed|finished|100\s*%)$"#)
    }

    public static func isDeadlineSheet(_ rows: [[String]]) -> Bool {
        rows.prefix(3).flatMap { $0 }.contains { $0.has(#"dea?l?d?line|dealdine|hạn chót|han chot|hạn nộp|due date"#) }
    }
    public static func isExamSheet(_ rows: [[String]]) -> Bool {
        rows.prefix(3).flatMap { $0 }.contains { $0.has(#"lịch\s*thi|exam\s*schedule|kiểm tra"#) }
    }
    public static func titleOf(_ rows: [[String]]) -> String {
        let first = rows.flatMap { $0 }.map { $0.trimmed }.first { !$0.isEmpty } ?? "Google Sheet"
        return first.count > 48 ? String(first.prefix(47)) + "…" : first
    }

    static func lastTime(_ side: String) -> String {
        Rx.ci(#"\d{1,2}\s*(?:[:.]\s*\d{2}|[hg]\s*(?:\d{2})?)"#).matches(side).last?.value ?? ""
    }

    /// Two periods of the same subject back to back (a short break between) become one.
    static func merge(_ list: [ClassSlot]) -> [ClassSlot] {
        var merged: [ClassSlot] = []
        for s in stableSorted(list) {
            if var last = merged.last, last.weekday == s.weekday, last.date == s.date,
               last.subject.lowercased() == s.subject.lowercased(), s.start >= last.start, s.start - last.end <= 20 {
                if s.end > last.end { last.end = s.end }
                if last.room == nil { last.room = s.room }
                merged[merged.count - 1] = last
                continue
            }
            merged.append(s)
        }
        return merged
    }

    static let notAClass = Rx.ci(#"^(giải lao|giai lao|nghỉ|nghi|nghỉ trưa|ra chơi|ra choi|dậy|day|vào lớp|vao lop|ăn trưa|ăn sáng|ăn tối|break|lunch|x|-+|–)$"#)

    /// One cell of a timetable: "PRF192- at DE-C201 (Not yet) (7:30-9:50)".
    static func fromCell(_ raw: String, _ rowTime: (Int, Int)?) -> [ClassSlot] {
        let cell = raw.trimmed
        if cell.count < 2 || cell == "-" { return [] }
        let codes = codeRx.matches(cell)
        if codes.isEmpty {
            let own = rangeAt(cell)
            var name = own != nil ? cell.removing(own!.1.range) : cell
            name = String(name.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
            name = Rx(#"^[\s:\-–,.]+|[\s:\-–,]+$"#).replace(name, "").trimmed
            let when = own?.0 ?? rowTime
            if let t = when, !name.isEmpty, !notAClass.isMatch(name) {
                return [ClassSlot(start: t.0, end: t.1, subject: name, room: room(cell))]
            }
            return []
        }
        var out: [ClassSlot] = []
        for (i, code) in codes.enumerated() {
            let from = code.index, to = i + 1 < codes.count ? codes[i + 1].index : cell.utf16Count
            let piece = cell.utf16Slice(from, to)
            guard let rg = range(piece) ?? rowTime else { continue }
            out.append(ClassSlot(start: rg.0, end: rg.1, subject: code.group(1)!, room: room(piece)))
        }
        return out
    }

    static func room(_ text: String) -> String? {
        if let m = roomRx.match(text) { return m.group(1)!.trim(".-") }
        if let fpt = Rx(#"(?<![A-Za-z0-9])([A-Z]{1,2}-?[A-Z]?\d{3})(?![A-Za-z0-9])"#).match(text), !codeRx.isMatch(fpt.value) {
            return fpt.group(1)
        }
        return nil
    }

    // ── FAP's weekly timetable (copied with ⌘A ⌘C) ──
    public static func fromText(_ input: String, origin: String, today: Date = Date()) -> [ClassSlot] {
        let text = input.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let lines = text.components(separatedBy: "\n")

        var headerLine = -1
        var dayOfColumn: [Int: Int]?
        for (i, l) in lines.enumerated() where headerLine < 0 {
            let cells = l.components(separatedBy: "\t")
            let days = cells.enumerated().map { (day: weekday($0.element), col: $0.offset) }.filter { $0.day > 0 }
            if days.count >= 5 { headerLine = i; dayOfColumn = Dictionary(days.map { ($0.col, $0.day) }, uniquingKeysWith: { a, _ in a }) }
        }

        if let dayCols = dayOfColumn {
            var rows: [[String]] = []
            var current = ""
            func flush() {
                if !current.isEmpty { rows.append(current.components(separatedBy: "\t")) }
                current = ""
            }
            for i in (headerLine + 1)..<lines.count {
                let line = lines[i]
                if line.has(#"^\s*(slot|ca|tiết|tiet)\s*\d"#) { flush() }
                if !current.isEmpty { current += "\n" }
                current += line
            }
            flush()
            let firstDayCol = dayCols.keys.min() ?? 0
            let offset = 1 - firstDayCol
            let shifted = Dictionary(dayCols.map { ($0.key + offset, $0.value) }, uniquingKeysWith: { a, _ in a })
            let slotRows = rows.filter { $0.count > 1 && $0[0].has(#"(slot|ca|tiết|tiet)\s*\d"#) }
            let fromGridResult = fromGrid(slotRows, shifted, origin: origin)
            if !fromGridResult.isEmpty { return fromGridResult }
        }

        var result: [ClassSlot] = []
        var day = 0
        for raw in lines {
            let line = raw.trimmed
            if line.isEmpty { continue }
            if let fw = Rx.ci(#"^(thứ\s*\S+|chủ nhật|cn|mon|tue|wed|thu|fri|sat|sun)\w*"#).match(line), weekday(fw.value) > 0 {
                day = weekday(fw.value)
            } else if let dm = dayMonthRx.match(line), line.count <= 12, let dd = Int(dm.group(1)!), let mo = Int(dm.group(2)!),
                      mo >= 1 && mo <= 12 && dd >= 1 && dd <= 31 {
                let y = Days.year(today)
                if let d = Days.make(y, mo, min(dd, Days.daysInMonth(y, mo))) { day = Days.iso(d) }
            }
            if day == 0 { continue }
            for var found in fromCell(line, nil) { found.weekday = day; found.origin = origin; result.append(found) }
        }
        return dedupe(result)
    }

    /// One line typed by hand: "Họp nhóm SWP 15h-16h30 phòng 304", "Gym 18h" (an hour long).
    public static func fromLine(_ input: String) -> ClassSlot? {
        let text = Rx(#"https?://\S+|www\.\S+"#).replace(input, " ").trimmed
        if text.isEmpty { return nil }
        var when: (Int, Int)
        var rest: String
        if let r = rangeAt(text) {
            when = r.0
            rest = text.removing(r.1.range)
        } else {
            guard let one = Rx.ci(#"(?<!\d)(\d{1,2})\s*(?:[:.]\s*(\d{2})|[hg]\s*(\d{2})?)(?!\d)"#).match(text),
                  let h = Int(one.group(1)!) else { return nil }
            let m = Int(one.group(2) ?? "") ?? Int(one.group(3) ?? "") ?? 0
            if h > 23 || m > 59 { return nil }
            when = (h * 60 + m, h * 60 + m + 60)
            rest = text.removing(one.range)
        }
        let rm = room(rest)
        if let rm { rest = Rx.ci(#"(?:\bat\s+|\bph(?:ò|o)ng\s*|\broom\s*|\bP\.\s?)"# + NSRegularExpression.escapedPattern(for: rm)).replace(rest, "") }
        let subject = Rx(#"\s+"#).replace(rest, " ").trim(" :-–,.·")
        if subject.isEmpty { return nil }
        return ClassSlot(start: when.0, end: when.1, subject: subject, room: rm)
    }

    // ── Words read from a photo ──
    public struct Word {
        public var text: String, x: Double, y: Double, width: Double, height: Double
        public init(_ text: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double) {
            self.text = text; self.x = x; self.y = y; self.width = width; self.height = height
        }
    }

    public static func fromWords(_ words: [Word], origin: String) -> [ClassSlot] {
        var heads: [(day: Int, x: Double, y: Double)] = []
        for i in 0..<words.count {
            var d = weekday(words[i].text)
            if d == 0 && i + 1 < words.count && abs(words[i + 1].y - words[i].y) < words[i].height {
                d = weekday(words[i].text + " " + words[i + 1].text)
            }
            if d > 0 && !heads.contains(where: { $0.day == d }) { heads.append((d, words[i].x + words[i].width / 2, words[i].y)) }
        }
        if heads.count < 3 { return fromText(lines(words).joined(separator: "\n"), origin: origin) }

        let headerY = heads.map(\.y).max()!
        let columns = heads.sorted { $0.x < $1.x }
        var byColumn: [Int: [Word]] = Dictionary(uniqueKeysWithValues: columns.map { ($0.day, []) })
        for w in words where w.y > headerY + 2 {
            let cx = w.x + w.width / 2
            let nearest = columns.min { abs($0.x - cx) < abs($1.x - cx) }!
            let gap = columns.count > 1 ? (columns.last!.x - columns[0].x) / Double(columns.count - 1) : 100
            if cx < columns[0].x - gap * 0.6 { continue }
            byColumn[nearest.day]!.append(w)
        }
        var result: [ClassSlot] = []
        for (day, list) in byColumn.sorted(by: { $0.key < $1.key }) {
            for var found in fromCell(lines(list).joined(separator: "\n"), nil) { found.weekday = day; found.origin = origin; result.append(found) }
        }
        return dedupe(result)
    }

    static func lines(_ words: [Word]) -> [String] {
        var out: [String] = []
        var line: [Word] = []
        for w in words.sorted(by: { $0.y < $1.y }) {
            if let f = line.first, abs(w.y - f.y) > f.height * 0.6 {
                out.append(line.sorted { $0.x < $1.x }.map(\.text).joined(separator: " "))
                line.removeAll()
            }
            line.append(w)
        }
        if !line.isEmpty { out.append(line.sorted { $0.x < $1.x }.map(\.text).joined(separator: " ")) }
        return out
    }

    // ── Calendar file (.ics) ──
    public static func fromIcs(_ input: String, origin: String, today: Date = Date()) -> [ClassSlot] {
        var result: [ClassSlot] = []
        let text = Rx(#"\n[ \t]"#).replace(input.replacingOccurrences(of: "\r\n", with: "\n"), "")
        for ev in Rx(#"BEGIN:VEVENT(.*?)END:VEVENT"#, [.dotMatchesLineSeparators]).matches(text) {
            let body = ev.group(1) ?? ""
            func field(_ name: String) -> String? {
                Rx("^\(name)(?:;[^:\\n]*)?:(.*)$", [.anchorsMatchLines]).match(body)?.group(1)?.trimmed
            }
            guard let start = icsTime(field("DTSTART")),
                  let summary = field("SUMMARY")?.replacingOccurrences(of: "\\,", with: ",").replacingOccurrences(of: "\\;", with: ";").replacingOccurrences(of: "\\n", with: " "),
                  !summary.trimmed.isEmpty else { continue }
            let end = icsTime(field("DTEND")) ?? start.addingTimeInterval(90 * 60)
            if Days.startOfDay(end) != Days.startOfDay(start) || end <= start { continue }
            let weekly = field("RRULE")?.uppercased().contains("FREQ=WEEKLY") == true
            result.append(ClassSlot(weekday: Days.iso(start), date: weekly ? nil : Days.startOfDay(start),
                                    start: Days.minutesOfDay(start), end: Days.minutesOfDay(end), subject: summary,
                                    room: nullIfEmpty(field("LOCATION")?.replacingOccurrences(of: "\\,", with: ",")), origin: origin))
        }
        let from = Days.add(-1, to: Days.startOfDay(today)), until = Days.add(120, to: from)
        return dedupe(result.filter { $0.date == nil || ($0.date! >= from && $0.date! <= until) })
    }

    static func icsTime(_ value: String?) -> Date? {
        guard let value else { return nil }
        let utc = value.hasSuffix("Z")
        let v = value.trim("Z")
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = utc ? TimeZone(identifier: "UTC") : .current
        for fmt in ["yyyyMMdd'T'HHmmss", "yyyyMMdd'T'HHmm"] {
            f.dateFormat = fmt
            if let d = f.date(from: v) { return d }
        }
        return nil
    }

    // ── .csv and .xlsx into rows ──
    public static func parseCsv(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var cell = ""
        var quoted = false
        let first = text.components(separatedBy: "\n").first ?? ""
        let sep: Character = first.filter { $0 == ";" }.count > first.filter { $0 == "," }.count ? ";" : ","
        let chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n"))
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if quoted {
                if ch == "\"" && i + 1 < chars.count && chars[i + 1] == "\"" { cell.append("\""); i += 1 }
                else if ch == "\"" { quoted = false }
                else { cell.append(ch) }
            } else if ch == "\"" { quoted = true }
            else if ch == sep || ch == "\t" { row.append(cell); cell = "" }
            else if ch == "\n" { row.append(cell.trim("\r")); cell = ""; rows.append(row); row = [] }
            else { cell.append(ch) }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell.trim("\r")); rows.append(row) }
        return rows
    }

    /// docs.google.com/spreadsheets/d/ID/edit#gid=N → the link that downloads it as .csv.
    public static func sheetCsvUrl(_ link: String) -> String? {
        guard let m = Rx(#"docs\.google\.com/spreadsheets/d/([A-Za-z0-9_\-]+)"#).match(link.trimmed) else { return nil }
        let gid = Rx(#"[#&?]gid=(\d+)"#).match(link)
        return "https://docs.google.com/spreadsheets/d/\(m.group(1)!)/export?format=csv" + (gid.map { "&gid=\($0.group(1)!)" } ?? "")
    }

    /// Excel keeps times as parts of a day (0.3125 = 7:30) and dates as days since 1900.
    public static func excelNumber(_ n: Double) -> String {
        if n > 0 && n < 1 {
            let mins = Int((n * 1440).rounded())
            return "\(mins / 60):" + String(format: "%02d", mins % 60)
        }
        if n > 30000 && n < 80000 {
            let base = Days.make(1899, 12, 30)!
            let d = base.addingTimeInterval(n * 86400)
            let f = DateFormatter()
            f.timeZone = Days.calendar.timeZone
            f.dateFormat = abs(n - n.rounded()) < 1e-9 ? "dd/MM/yyyy" : "dd/MM/yyyy HH:mm"
            return f.string(from: d)
        }
        return n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
    }

    // ── Helpers ──
    static func nullIfEmpty(_ s: String?) -> String? {
        guard let s, !s.trimmed.isEmpty else { return nil }
        return s.trimmed
    }

    static func dedupe(_ list: [ClassSlot]) -> [ClassSlot] {
        var seen = Set<String>()
        var out: [ClassSlot] = []
        for s in list {
            let key = "\(s.weekday)|\(s.date?.timeIntervalSince1970 ?? -1)|\(s.start)|\(s.subject.uppercased())"
            if seen.insert(key).inserted { out.append(s) }
        }
        return stableSorted(out)
    }

    /// By date (weekly ones first), weekday, start; equal ones keep their order (like .NET's OrderBy).
    static func stableSorted(_ list: [ClassSlot]) -> [ClassSlot] {
        list.enumerated().sorted { x, y in
            let a = x.element, b = y.element
            let da = a.date ?? .distantPast, db = b.date ?? .distantPast
            if da != db { return da < db }
            if a.weekday != b.weekday { return a.weekday < b.weekday }
            if a.start != b.start { return a.start < b.start }
            return x.offset < y.offset
        }.map(\.element)
    }

    /// The first sheet of an .xlsx as rows of text: give the two XML parts from inside the file
    /// (xl/sharedStrings.xml may be missing, xl/worksheets/sheet1.xml).
    public static func parseXlsx(sharedStrings: Data?, sheet: Data) -> [[String]] {
        let shared = sharedStrings.map { XlsxShared.read($0) } ?? []
        return XlsxSheet.read(sheet, shared: shared)
    }
}

/// xl/sharedStrings.xml: every <si>'s text, joined from its <t> parts.
final class XlsxShared: NSObject, XMLParserDelegate {
    var out: [String] = []
    var current = "", inT = false, inSi = false
    static func read(_ data: Data) -> [String] {
        let d = XlsxShared(); let p = XMLParser(data: data); p.delegate = d; p.parse(); return d.out
    }
    func parser(_ parser: XMLParser, didStartElement el: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if el == "si" { inSi = true; current = "" } else if el == "t" { inT = true }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inSi && inT { current += string } }
    func parser(_ parser: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
        if el == "t" { inT = false } else if el == "si" { inSi = false; out.append(current) }
    }
}

/// A worksheet's rows: each <c r="B3" t="s"><v>…</v></c>, shared strings and Excel numbers turned into text.
final class XlsxSheet: NSObject, XMLParserDelegate {
    var shared: [String] = []
    var rows: [[String]] = []
    var cells: [Int: String] = [:]
    var col = 0, type: String?, text = "", inV = false, inT = false
    static func read(_ data: Data, shared: [String]) -> [[String]] {
        let d = XlsxSheet(); d.shared = shared
        let p = XMLParser(data: data); p.delegate = d; p.parse(); return d.rows
    }
    func parser(_ parser: XMLParser, didStartElement el: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String] = [:]) {
        switch el {
        case "row": cells = [:]
        case "c":
            var c = 0
            for ch in (a["r"] ?? "") where ch.isLetter { c = c * 26 + Int(ch.uppercased().unicodeScalars.first!.value) - 64 }
            col = max(0, c - 1); type = a["t"]; text = ""
        case "v": inV = true
        case "t": inT = true
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if inV || inT { text += string } }
    func parser(_ parser: XMLParser, didEndElement el: String, namespaceURI: String?, qualifiedName: String?) {
        switch el {
        case "v": inV = false
        case "t": inT = false
        case "c":
            var value = text
            if type == "s", let i = Int(text), i < shared.count { value = shared[i] }
            else if type == nil || type == "n", let n = Double(text) { value = ScheduleImport.excelNumber(n) }
            cells[col] = value
        case "row":
            if let mx = cells.keys.max() { rows.append((0...mx).map { cells[$0] ?? "" }) }
        default: break
        }
    }
}
