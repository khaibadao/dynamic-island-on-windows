import Foundation
import AppKit
import Vision
import Combine
import IslandCore

/// Lịch học: the week's classes, a reminder 15 minutes before each one, the class going on now
/// (for the pill), and at 20:00 a line about tomorrow. The timetable comes from Google Sheet links
/// (re-read every 6 hours), a file (.xlsx · .csv · .ics), the text copied from FAP, or a photo of
/// the timetable (read on this Mac by Apple's text recognition). Port of the Windows ScheduleService.
final class ScheduleService: ObservableObject {
    private let store = Store.shared
    private var bag = Set<AnyCancellable>()
    private var timer: Timer?
    private var reminded = Set<String>()
    weak var deadlines: DeadlineService?

    /// A class starts in about 15 minutes.
    var onUpcoming: ((ClassSlot, Date) -> Void)?
    /// 20:00: tomorrow's classes (only if there are any).
    var onTomorrow: (([ClassSlot]) -> Void)?
    var onToday: (([ClassSlot]) -> Void)?

    init() {
        store.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
    }

    func start() {
        // Sessions typed for one day go a week after it
        let weekAgo = Days.add(-7, to: Days.startOfDay(Date()))
        if store.s.schedule.contains(where: { $0.origin == "typed" && ($0.date.map { $0 < weekAgo } ?? false) }) {
            store.change { $0.schedule.removeAll { $0.origin == "typed" && ($0.date.map { $0 < weekAgo } ?? false) } }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
    }

    var hasAny: Bool { !store.s.schedule.isEmpty }
    var sources: [ScheduleSource] { store.s.scheduleSources }

    /// The classes on a day, by time.
    func on(_ day: Date) -> [ClassSlot] {
        let wd = Days.iso(day), d0 = Days.startOfDay(day)
        return store.s.schedule.filter { c in c.date.map { Days.startOfDay($0) == d0 } ?? (c.weekday == wd) }
            .enumerated().sorted { $0.element.start != $1.element.start ? $0.element.start < $1.element.start : $0.offset < $1.offset }
            .map(\.element)
    }

    /// The class going on right now, if any.
    func now(_ date: Date = Date()) -> ClassSlot? {
        let m = Days.minutesOfDay(date)
        return on(date).first { m >= $0.start && m < $0.end }
    }

    @discardableResult
    func replace(_ slots: [ClassSlot], origin: String) -> Int {
        store.change { s in
            s.schedule.removeAll { $0.origin == origin }
            s.schedule.append(contentsOf: slots)
        }
        reminded.removeAll()
        return slots.count
    }

    // ── By hand ──
    func addTyped(_ slot: ClassSlot) {
        var c = slot; c.origin = "typed"
        store.change { $0.schedule.append(c) }
    }
    func updateTyped(_ id: UUID, with: ClassSlot) {
        guard let i = store.s.schedule.firstIndex(where: { $0.id == id }) else { return }
        store.change { s in
            s.schedule[i].subject = with.subject; s.schedule[i].start = with.start; s.schedule[i].end = with.end
            s.schedule[i].room = with.room; s.schedule[i].date = with.date; s.schedule[i].weekday = with.weekday
        }
    }
    func setKind(_ subject: String, _ kind: String) {
        store.change { $0.scheduleKinds[subject.trimmingCharacters(in: .whitespaces).lowercased()] = kind }
    }
    static let kindPalette = ["#FF6482", "#64D2FF", "#FFD60A", "#AC8E68", "#5E5CE6", "#FF375F", "#66D4CF"]
    /// A new kind of session; its key (an existing one if the name is taken).
    func addKind(_ name: String) -> String {
        let n = name.trimmingCharacters(in: .whitespaces)
        if let same = store.s.customKinds.first(where: { $0.name.lowercased() == n.lowercased() }) { return same.key }
        let kind = SessionKind(key: "k" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased(),
                               name: n, color: Self.kindPalette[store.s.customKinds.count % Self.kindPalette.count])
        store.change { $0.customKinds.append(kind) }
        return kind.key
    }
    func kind(_ subject: String) -> String { Timetable.kind(subject, picked: store.s.scheduleKinds) }

    func remove(_ id: UUID) { store.change { $0.schedule.removeAll { $0.id == id } } }

    func clear() {
        for src in store.s.scheduleSources { deadlines?.replaceFromSource(src.key, []) }
        store.change { $0.schedule.removeAll(); $0.scheduleSources.removeAll() }
    }

    func setReminders(_ on: Bool) { store.change { $0.scheduleReminders = on } }

    // ── Linked Google Sheets ──
    /// Reads a sheet ("Anyone with the link can view") and sorts what's in it.
    static func previewSheet(_ link: String, mode: String = "auto") async -> (Timetable.SheetPreview?, String?) {
        guard let csv = ScheduleImport.sheetCsvUrl(link), let url = URL(string: csv) else {
            return (nil, "Link này không phải Google Sheet. Dán link dạng docs.google.com/spreadsheets/…")
        }
        do {
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            let (data, resp) = try await URLSession.shared.data(for: req)
            let type = (resp as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
            if (resp as? HTTPURLResponse)?.statusCode != 200 || type.contains("html") {
                return (nil, "Không đọc được sheet. Mở sheet → Chia sẻ → “Bất kỳ ai có đường liên kết” → Người xem, rồi thử lại.")
            }
            let rows = ScheduleImport.parseCsv(String(decoding: data, as: UTF8.self))
            let all = ScheduleImport.fromTable(rows, origin: "sheet")
            let p = Timetable.sort(url: link.trimmingCharacters(in: .whitespaces), title: ScheduleImport.titleOf(rows), all, mode: mode,
                                   examSheet: ScheduleImport.isExamSheet(rows), deadlineSheet: ScheduleImport.isDeadlineSheet(rows))
            return p.isEmpty ? (nil, "Sheet không có buổi nào đọc được. Cần có cột giờ, và cột thứ hoặc ngày (vd: Thứ · Giờ · Môn, hoặc Ngày · Giờ · Môn thi).") : (p, nil)
        } catch {
            return (nil, "Không tải được sheet, kiểm tra mạng rồi thử lại nhé.")
        }
    }

    /// Saves a sheet's sessions (exams and deadlines go to Hạn chót) and keeps the link.
    func apply(_ p: Timetable.SheetPreview) -> String {
        var src = store.s.scheduleSources.first { $0.url == p.url }
            ?? ScheduleSource(key: "sheet:" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased(), url: p.url)
        src.name = p.title
        src.mode = p.mode
        src.syncedAt = Date()
        src.classes = p.weekly.count + p.dated.count
        src.exams = p.exams.count + p.due.count
        let key = src.key
        store.change { s in
            if let i = s.scheduleSources.firstIndex(where: { $0.key == key }) { s.scheduleSources[i] = src } else { s.scheduleSources.append(src) }
        }
        let slots = (p.weekly + p.dated).map { c -> ClassSlot in var x = c; x.origin = key; return x }
        replace(slots, origin: key)
        let dues = p.exams.map { e -> Deadline in
            Deadline(title: DeadlineText.isExamTitle(e.subject) || ScheduleImport.looksLikeExam(e.subject) ? e.subject : "Thi " + e.subject,
                     due: Days.at(e.date!, minutes: e.allDay ? 7 * 60 : e.start), exam: true, noTime: e.allDay)
        } + p.due.map { d -> Deadline in
            Deadline(title: d.subject, due: Days.at(d.date!, minutes: d.allDay ? 23 * 60 + 59 : d.start), exam: false, noTime: d.allDay)
        }
        deadlines?.replaceFromSource(key, dues)
        return "Đã lưu: \(p.summary)" + (dues.isEmpty ? "" : " · lịch thi và hạn chót nằm ở tab Hạn chót") + " · tự cập nhật mỗi 6 giờ"
    }

    /// Unlinks a sheet and takes away what it brought.
    func removeSource(_ key: String) {
        store.change { s in
            s.scheduleSources.removeAll { $0.key == key }
            s.schedule.removeAll { $0.origin == key }
        }
        deadlines?.replaceFromSource(key, [])
    }

    // ── Files ──
    /// A .xlsx, .csv, .tsv, .txt or .ics file; the message to show.
    func fromFile(_ url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "heic", "bmp", "tiff", "gif"].contains(ext) { return "Ảnh thì kéo thả vào ô lịch học nhé." }
        var slots: [ClassSlot] = []
        switch ext {
        case "ics": slots = ScheduleImport.fromIcs((try? String(contentsOf: url, encoding: .utf8)) ?? "", origin: "file")
        case "csv", "txt", "tsv": slots = ScheduleImport.fromTable(ScheduleImport.parseCsv(Self.readText(url)), origin: "file")
        case "xlsx":
            guard let sheet = Self.unzip(url, "xl/worksheets/sheet1.xml") else { return "Không mở được file (file Excel bị khoá hoặc hỏng)." }
            slots = ScheduleImport.fromTable(ScheduleImport.parseXlsx(sharedStrings: Self.unzip(url, "xl/sharedStrings.xml"), sheet: sheet), origin: "file")
        default: break
        }
        if slots.isEmpty {
            return ext == "xlsx" || ext == "csv" ? "Không thấy buổi học nào. Cần các cột: Thứ · Bắt đầu · Kết thúc · Môn · Phòng."
                                                 : "File này không có buổi học nào đọc được."
        }
        replace(slots, origin: "file")
        return "Đã thêm \(slots.count) buổi học từ file"
    }

    /// Text copied from FAP's weekly timetable (or any table), pasted in.
    func fromPastedText(_ text: String) -> String {
        let slots = ScheduleImport.fromText(text, origin: "fap")
        if slots.isEmpty { return "Không thấy buổi học nào trong chữ vừa dán." }
        replace(slots, origin: "fap")
        return "Đã thêm \(slots.count) buổi học từ chữ vừa dán"
    }

    private static func readText(_ url: URL) -> String {
        if let s = try? String(contentsOf: url, encoding: .utf8) { return s }
        if let d = try? Data(contentsOf: url) { return String(decoding: d, as: UTF8.self) }
        return ""
    }

    /// One part of a zip (an .xlsx is a zip), with the unzip that comes with every Mac.
    private static func unzip(_ file: URL, _ part: String) -> Data? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        p.arguments = ["-p", file.path, part]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return p.terminationStatus == 0 && !data.isEmpty ? data : nil
    }

    // ── A photo / screenshot of a timetable, read on this Mac (nothing is sent anywhere) ──
    func fromImage(_ image: NSImage) async -> (String, Int) {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return ("Không mở được ảnh này.", 0) }
        let W = Double(cg.width), H = Double(cg.height)
        let words: [ScheduleImport.Word] = await withCheckedContinuation { cont in
            let req = VNRecognizeTextRequest { req, _ in
                var out: [ScheduleImport.Word] = []
                for obs in (req.results as? [VNRecognizedTextObservation]) ?? [] {
                    guard let cand = obs.topCandidates(1).first else { continue }
                    let s = cand.string
                    // word by word, each with where it is (top-left origin, in pixels, like Windows' OCR)
                    var idx = s.startIndex
                    for part in s.split(separator: " ", omittingEmptySubsequences: true) {
                        guard let r = s.range(of: part, range: idx..<s.endIndex) else { continue }
                        idx = r.upperBound
                        let box = (try? cand.boundingBox(for: r))?.boundingBox ?? obs.boundingBox
                        out.append(.init(String(part), box.minX * W, (1 - box.maxY) * H, box.width * W, box.height * H))
                    }
                }
                cont.resume(returning: out)
            }
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = false
            let langs = (try? req.supportedRecognitionLanguages()) ?? []
            req.recognitionLanguages = ["vi-VT", "vi-VN", "en-US"].filter { langs.contains($0) } + (langs.contains("en-US") ? [] : ["en-US"])
            do { try VNImageRequestHandler(cgImage: cg).perform([req]) } catch { cont.resume(returning: []) }
        }
        let slots = ScheduleImport.fromWords(words, origin: "photo")
        if slots.isEmpty { return ("Không đọc được lịch trong ảnh. Thử ảnh rõ hơn, chụp cả hàng tên thứ ở trên.", 0) }
        await MainActor.run { _ = self.replace(slots, origin: "photo") }
        return ("Đọc được \(slots.count) buổi học từ ảnh · kiểm tra lại bên dưới, sai thì bấm ✕", slots.count)
    }

    // ── Every 30 s ──
    private func tick() {
        let now = Date()
        for src in store.s.scheduleSources where src.syncedAt.map({ now.timeIntervalSince($0) >= 6 * 3600 }) ?? true {
            let key = src.key
            store.change { s in if let i = s.scheduleSources.firstIndex(where: { $0.key == key }) { s.scheduleSources[i].syncedAt = now } }
            Task { [weak self] in
                let (p, _) = await Self.previewSheet(src.url, mode: src.mode)
                if let p { await MainActor.run { _ = self?.apply(p) } }
            }
        }
        guard store.s.scheduleReminders, !store.s.schedule.isEmpty else { return }
        let m = Days.minutesOfDay(now)
        for c in on(now) {
            let left = c.start - m
            let key = "\(c.id)|\(Days.startOfDay(now).timeIntervalSince1970)"
            // 30 minutes, 10 minutes and as it starts (only the closest one if several passed)
            let step: String? = left <= 0 && left > -5 ? "0" : left > 0 && left <= 10 ? "10" : left > 10 && left <= 30 ? "30" : nil
            if let step, reminded.insert(key + "|" + step).inserted {
                onUpcoming?(c, Days.at(now, minutes: c.start))
                if step != "30" { reminded.insert(key + "|30") }
                if step == "0" { reminded.insert(key + "|10") }
            }
        }
        // 7:00 (or the first look after it): today's classes
        if Days.calendar.component(.hour, from: now) >= 7,
           store.s.todayNoticeDay.map({ Days.startOfDay($0) }) != Days.startOfDay(now) {
            store.change { $0.todayNoticeDay = Days.startOfDay(now) }
            let today = on(now).filter { $0.end > m }
            if !today.isEmpty { onToday?(today) }
        }
        if Days.calendar.component(.hour, from: now) == 20,
           store.s.tomorrowNoticeDay.map({ Days.startOfDay($0) }) != Days.startOfDay(now) {
            store.change { $0.tomorrowNoticeDay = Days.startOfDay(now) }
            let tomorrow = on(Days.add(1, to: now))
            if !tomorrow.isEmpty { onTomorrow?(tomorrow) }
        }
    }
}
