import SwiftUI
import AppKit
import UniformTypeIdentifiers
import IslandCore

// ═════════════════════════════ Hạn chót ═════════════════════════════
/// One box for everything: "Nộp báo cáo PRO 15/11 17h" (a deadline), "Thi PE 20/11 7h30" (an
/// exam, counted in days), "15p nấu mì" (a quick timer), a line with no time (a note). Click a row
/// to fix it. Port of the Windows Hạn chót tab.
struct DeadlinesTab: View {
    @EnvironmentObject var model: IslandModel
    @ObservedObject var store = Store.shared
    @State private var text = ""
    @State private var hint: String?
    @State private var hintColour = Color(hex: "#FFC05A")
    @State private var editingDeadline: UUID?
    @State private var editingNote: UUID?
    @FocusState private var focused: Bool

    private var deadlines: DeadlineService { model.deadlines }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InputBox(icon: "plus", iconColor: Theme.deadlines,
                     placeholder: "Nộp báo cáo PRO 15/11 17h · Thi PE 20/11 7h30 · 15p nấu mì = hẹn giờ",
                     text: $text, focus: $focused, onSubmit: submit, onEscape: cancel)
                .onChange(of: text) { t in
                    if editingDeadline == nil, hint != nil, !t.isEmpty, DeadlineText.parse(t, now: Date()) != nil { hint = nil }
                }
            if let hint {
                Text(hint).font(.system(size: 11)).foregroundStyle(hintColour).padding(.leading, 4).padding(.top, 4)
            }
            list.padding(.top, 8)
        }
        .onReceive(model.$quickNoteRequest.dropFirst()) { _ in openQuickNote() }
    }

    @ViewBuilder private var list: some View {
        let items = deadlines.items, notes = deadlines.notes, now = model.now
        if items.isEmpty && notes.isEmpty && model.quickTimer == nil {
            VStack(spacing: 8) {
                Image(systemName: "calendar.badge.clock").font(.system(size: 24)).foregroundStyle(Theme.deadlines.opacity(0x55 / 255.0))
                Text("Chưa có gì. Hạn chót được nhắc trước 1 ngày, 1 giờ và lúc đến hạn. Bắt đầu bằng \"Thi\" để đếm ngược ngày thi. ⌃⌥N để ghi nhanh từ bất cứ đâu.")
                    .font(.system(size: 12)).foregroundStyle(Color.w(0x99)).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14)
        } else {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 5) {
                    if let t = model.quickTimer {
                        PlannerRow(colour: Theme.timer, glyph: "timer", title: t.label,
                                   sub: "Hẹn giờ \(t.minutes) phút · xong lúc \(DeadlineText.hhmm(t.end))",
                                   badge: QuickTimer.format(t.end.timeIntervalSince(now)), strike: false, highlighted: false,
                                   remove: { model.cancelQuickTimer() }, click: {})
                    }
                    // Exams first (counted in days), then deadlines, then notes
                    ForEach(items.filter(\.exam)) { d in
                        let days = Days.between(now, d.due)
                        let colour = days <= 0 ? Color(hex: "#FF5C5C") : days <= 3 ? Color(hex: "#FF9F0A") : Color(hex: "#4DA3FF")
                        PlannerRow(colour: colour, glyph: "graduationcap.fill", title: d.title,
                                   sub: "Thi · \(Timetable.dayName(d.due)), \(ddmm(d.due))" + (d.noTime ? "" : " · \(DeadlineText.hhmm(d.due))"),
                                   badge: days == 0 && (d.due > now || d.noTime) ? "Hôm nay · thi tốt nhé!" : DeadlineText.daysLeft(d.due, now: now),
                                   strike: d.due < now.addingTimeInterval(-3 * 3600), highlighted: d.id == editingDeadline,
                                   remove: { deadlines.remove(d.id) }, click: { beginEdit(d) })
                    }
                    ForEach(items.filter { !$0.exam }) { d in
                        let left = d.due.timeIntervalSince(now)
                        let colour = left < 3600 ? Color(hex: "#FF5C5C") : left < 86400 ? Color(hex: "#FFB020") : Color(hex: "#B38CFF")
                        PlannerRow(colour: colour, glyph: nil, title: d.title,
                                   sub: "\(Timetable.dayName(d.due)), \(ddmm(d.due))" + (d.noTime ? " · cả ngày" : " · \(DeadlineText.hhmm(d.due))"),
                                   badge: DeadlineText.left(d.due, now: now), strike: left < 0, highlighted: d.id == editingDeadline,
                                   remove: { deadlines.remove(d.id) }, click: { beginEdit(d) })
                    }
                    if !notes.isEmpty {
                        Text("GHI CHÚ").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color.w(0x88))
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4).padding(.top, items.isEmpty ? 0 : 6).padding(.bottom, 0)
                        ForEach(notes) { n in
                            PlannerRow(colour: Color(hex: "#FFD60A"), glyph: "pencil", title: n.text, sub: Timetable.ago(n.time, now: now), badge: nil,
                                       strike: false, highlighted: n.id == editingNote,
                                       remove: { deadlines.removeNote(n.id) }, click: { beginEditNote(n) })
                        }
                    }
                }
            }
            .frame(maxHeight: 190)
        }
    }

    private func ddmm(_ d: Date) -> String { String(format: "%02d/%02d", Days.day(d), Days.month(d)) }

    private func say(_ s: String?, _ colour: String = "#FFC05A") { hint = s; hintColour = Color(hex: colour) }

    private func submit() {
        let t = text.trimmingCharacters(in: .whitespaces)
        if t.isEmpty { return }
        let hasTime = DeadlineText.parse(t, now: Date()) != nil
        var problem: String?
        if let noteId = editingNote {
            // A note given a time becomes a deadline
            if hasTime { problem = deadlines.add(t); if problem == nil { deadlines.removeNote(noteId) } }
            else { deadlines.updateNote(noteId, text: t) }
        } else if let id = editingDeadline {
            problem = deadlines.update(id, text: t)
        } else if let timer = QuickTimer.parse(t) {
            model.startQuickTimer(minutes: timer.minutes, label: timer.label)
        } else if !hasTime {
            deadlines.addNote(t)
        } else {
            problem = deadlines.add(t)
        }
        if let problem { say(problem) } else { endEdit(); text = "" }
    }

    private func cancel() { text = ""; endEdit() }

    private func endEdit() { editingDeadline = nil; editingNote = nil; hint = nil }

    private func beginEdit(_ d: Deadline) {
        editingNote = nil
        editingDeadline = d.id
        text = DeadlineText.editText(d)
        focused = true
        say("Đang sửa · Enter để lưu · Esc để huỷ", "#B38CFF")
    }

    private func beginEditNote(_ n: QuickNote) {
        editingDeadline = nil
        editingNote = n.id
        text = n.text
        focused = true
        say("Đang sửa ghi chú · thêm giờ (vd 17h mai) để thành hạn chót · Enter để lưu", "#FFD60A")
    }

    /// ⌃⌥N anywhere: the panel opens on Hạn chót with the cursor in the box.
    private func openQuickNote() {
        text = ""
        endEdit()
        focused = true
        say("Ghi nhanh · có giờ thì thành hạn chót, không có giờ thì lưu ghi chú · Esc để đóng", "#FFD60A")
    }
}

/// One row in Hạn chót: a coloured mark, the name, a small line under it, a badge and ✕.
struct PlannerRow: View {
    let colour: Color
    let glyph: String?
    let title: String
    let sub: String
    let badge: String?
    let strike: Bool
    let highlighted: Bool
    let remove: () -> Void
    let click: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if let glyph {
                Image(systemName: glyph).font(.system(size: 13)).foregroundStyle(colour).frame(width: 16).padding(.trailing, 9)
            } else {
                RoundedRectangle(cornerRadius: 2).fill(colour).frame(width: 4, height: 26).padding(.trailing, 10)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1).strikethrough(strike)
                Text(sub).font(.system(size: 11)).foregroundStyle(Color.w(0x99)).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let badge {
                Text(badge).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(colour)
                    .padding(.horizontal, 8).padding(.top, 2).padding(.bottom, 3)
                    .background(RoundedRectangle(cornerRadius: 9).fill(colour.opacity(0x30 / 255.0)))
                    .padding(.leading, 8).padding(.trailing, 6)
            }
            Image(systemName: "xmark").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Color.w(0x88))
                .padding(6).tap(remove).help("Xoá")
        }
        .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(highlighted ? Color(hex: "#30B38CFF") : Color.w(0x16)))
        .tap(click)
        .help("Bấm để sửa")
    }
}

// ═════════════════════════════ Lịch học ═════════════════════════════
/// The day's classes like a calendar (times down the left, a block per session coloured by kind,
/// a red "now" line, past ones faded, the current and next one marked), the week's days on top,
/// "+ Thêm buổi" and "Nhập lịch" (Google Sheet links, files, a photo of the timetable, FAP text).
/// Port of the Windows Lịch học tab.
struct ScheduleTab: View {
    @EnvironmentObject var model: IslandModel
    @ObservedObject var store = Store.shared
    @State private var day = Days.startOfDay(Date())
    @State private var importing = false
    @State private var hint: String?
    @State private var hintOk = true
    @State private var toDeadlines = false
    @State private var kindPickerFor: UUID?
    // the session editor
    @State private var editorOpen = false
    @State private var addText = ""
    @State private var addOnce = true
    @State private var editingClass: UUID?
    @State private var namingKindFor: String?
    @FocusState private var addFocused: Bool
    // importing
    @State private var link = ""
    @FocusState private var linkFocused: Bool
    @State private var preview: Timetable.SheetPreview?
    @State private var confirmClear = false
    @State private var dropping = false

    private var schedule: ScheduleService { model.schedule }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SegTrack {
                    ForEach(0..<7, id: \.self) { i in
                        let d = Days.add(i, to: monday)
                        Seg(label: Timetable.shortDay(d), on: d == day, padH: 8, padV: 3, underline: d == Days.startOfDay(model.now)) {
                            day = d; kindPickerFor = nil
                            if importing { importing = false }
                        }
                        .opacity(schedule.on(d).isEmpty ? 0.55 : 1)
                    }
                }
                Spacer(minLength: 6)
                ActionButton(title: "+ Thêm buổi", padH: 12, padV: 4) {
                    if editorOpen && editingClass == nil && namingKindFor == nil { closeEditor() } else { openEditor() }
                }
                ActionButton(title: importing ? (schedule.hasAny ? "Xem lịch" : "Nhập lịch") : "Nhập lịch",
                             background: Color(hex: "#2634C7C7"), foreground: Color(hex: "#7FE3E3"), padH: 12, padV: 4) {
                    withAnimation(.easeOut(duration: 0.2)) { importing.toggle() }
                }
                .opacity(importing && !schedule.hasAny ? 0 : 1)
            }

            if let hint {
                Text(hint).font(.system(size: 11)).foregroundStyle(hintOk ? Color(hex: "#7FE3E3") : Color(hex: "#FFC05A"))
                    .fixedSize(horizontal: false, vertical: true).padding(.leading, 4).padding(.top, 6)
            }
            if toDeadlines {
                ActionButton(title: "Xem ở Hạn chót →", background: Color(hex: "#26B38CFF"), foreground: Color(hex: "#D2C2FF"), padH: 12, padV: 4) {
                    toDeadlines = false; hint = nil
                    withAnimation(.easeOut(duration: 0.18)) { model.tab = .deadlines }
                }
                .padding(.top, 6)
            }
            if editorOpen { editor.padding(.top, 8) }

            Group {
                if importing { importView } else { dayView }
            }
            .padding(.top, 8)
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $dropping) { providers in drop(providers) }
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.schedule, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).opacity(dropping ? 1 : 0))
        .onReceive(model.$scheduleImportRequest.dropFirst()) { _ in importing = true }
    }

    private var monday: Date { Days.add(-(Days.iso(model.now) - 1), to: Days.startOfDay(model.now)) }

    // ── The day ──
    @ViewBuilder private var dayView: some View {
        let classes = schedule.on(day)
        let now = model.now
        if classes.isEmpty {
            Text(schedule.hasAny ? "\(Timetable.dayName(day)) không có tiết nào. Nghỉ ngơi nhé!" : "Chưa có lịch học. Bấm “Nhập lịch” để thêm.")
                .font(.system(size: 12)).foregroundStyle(Color.w(0x99))
                .frame(maxWidth: .infinity).padding(.vertical, 18)
        } else {
            let today = day == Days.startOfDay(now)
            let nowT = Days.minutesOfDay(now)
            let next = today ? classes.first { $0.start > nowT } : nil
            let current = today ? classes.first { nowT >= $0.start && nowT < $0.end } : nil
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        summary(classes, today: today, next: next, current: current, nowT: nowT)
                            .padding(.leading, 2).padding(.bottom, 8)
                        let nowIndex = today ? (classes.firstIndex { $0.start > nowT } ?? classes.count) : -1
                        ForEach(Array(classes.enumerated()), id: \.element.id) { i, c in
                            if i == nowIndex { NowLine(now: now).id("now") }
                            let live = c.id == current?.id, isNext = c.id == next?.id
                            let past = today && c.end <= nowT
                            block(c, live: live, isNext: isNext, nowT: nowT)
                                .opacity(past ? 0.4 : 1)
                                .id(live ? "now-live" : c.id.uuidString)
                        }
                        if nowIndex == classes.count { NowLine(now: now).id("now") }
                    }
                }
                .frame(maxHeight: 190)
                .onAppear { scrollToNow(proxy, current: current) }
                .onChange(of: day) { _ in scrollToNow(proxy, current: current) }
            }
        }
    }

    private func scrollToNow(_ proxy: ScrollViewProxy, current: ClassSlot?) {
        guard day == Days.startOfDay(model.now) else { return }
        DispatchQueue.main.async { proxy.scrollTo(current != nil ? "now-live" : "now", anchor: UnitPoint(x: 0, y: 0.3)) }
    }

    private func summary(_ classes: [ClassSlot], today: Bool, next: ClassSlot?, current: ClassSlot?, nowT: Int) -> some View {
        let minutes = classes.reduce(0) { $0 + ($1.end - $1.start) }
        let left = today ? classes.filter { $0.start > nowT }.count : classes.count
        var t = Text(today ? "Hôm nay " : "\(Timetable.dayName(day)) ")
        t = t + Text("\(classes.count) buổi").fontWeight(.semibold).foregroundColor(.white)
        t = t + Text(" · \(minutes / 60) giờ" + (minutes % 60 > 0 ? " \(minutes % 60) phút" : ""))
        if today {
            t = t + Text(" · còn ") + Text("\(left)").fontWeight(.semibold).foregroundColor(.white)
            if let next {
                t = t + Text(" · tiếp theo ") + Text(next.subject).fontWeight(.semibold).foregroundColor(.white)
                    + Text(" lúc \(Timetable.hm(next.start)) (sau \(Timetable.until(TimeInterval((next.start - nowT) * 60))))")
            } else if current == nil {
                t = t + Text(" · xong hết rồi!")
            }
        }
        return t.font(.system(size: 12)).foregroundColor(Color.w(0xD8)).lineLimit(1)
    }

    private func kindColour(_ kind: String) -> Color {
        if let c = store.s.customKinds.first(where: { $0.key == kind }) { return Color(hex: c.color) }
        switch kind {
        case "extra": return Color(hex: "#FF9F0A")
        case "self": return Color(hex: "#BF8CFF")
        case "teach": return Color(hex: "#30D158")
        default: return Color(hex: "#4DA3FF")
        }
    }
    private func kindName(_ kind: String) -> String {
        if let c = store.s.customKinds.first(where: { $0.key == kind }) { return c.name }
        switch kind { case "extra": return "Học thêm"; case "self": return "Tự học"; case "teach": return "Đi dạy"; default: return "Trên lớp" }
    }

    /// One session: start time on the left, then a coloured block with name, time, kind / countdown and ✕.
    @ViewBuilder private func block(_ c: ClassSlot, live: Bool, isNext: Bool, nowT: Int) -> some View {
        let kind = schedule.kind(c.subject)
        let colour = kindColour(kind)
        let strong = live || isNext
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Text(Timetable.hm(c.start)).font(.system(size: 10.5)).foregroundStyle(Color.w(0x88))
                    .frame(width: 44 - 8, alignment: .trailing).padding(.trailing, 8).padding(.top, 4)
                SessionBlock(c: c, colour: colour, strong: strong,
                             line: "\(Timetable.hm(c.start)) – \(Timetable.hm(c.end)) · \(c.end - c.start) phút" + (c.room.map { " · \($0)" } ?? "")
                                + (strong ? " · \(kindName(kind))" : "")
                                + (c.origin == "typed" ? (c.date == nil ? " · tự thêm, mỗi tuần" : " · tự thêm") : c.date == nil ? "" : " · chỉ ngày \(String(format: "%02d/%02d", Days.day(c.date!), Days.month(c.date!)))"),
                             badge: live ? "đang học · còn \(Timetable.until(TimeInterval((c.end - nowT) * 60)))"
                                    : isNext ? "sau \(Timetable.until(TimeInterval((c.start - nowT) * 60)))" : kindName(kind),
                             remove: { schedule.remove(c.id) },
                             click: { withAnimation(.easeOut(duration: 0.18)) { kindPickerFor = kindPickerFor == c.id ? nil : c.id } })
            }
            .padding(.bottom, 5)
            if kindPickerFor == c.id { kindPicker(c).padding(.leading, 54).padding(.top, -1).padding(.bottom, 7) }
        }
    }

    /// Under a session: pick its kind (for every session with that name), make a new kind, or edit it.
    private func kindPicker(_ c: ClassSlot) -> some View {
        let now = schedule.kind(c.subject)
        let kinds = ["class", "extra", "self", "teach"] + store.s.customKinds.map(\.key)
        let white = Color(hex: "#EEEEF2")
        return FlowLayout(spacing: 5) {
            ForEach(kinds, id: \.self) { key in
                chip(kindName(key), kindColour(key), on: key == now) {
                    kindPickerFor = nil
                    schedule.setKind(c.subject, key)
                    say("Mọi buổi “\(c.subject)” giờ là \(kindName(key))")
                }
            }
            chip("+ Loại mới…", white, on: false) { openEditor(namingKindFor: c.subject) }
            if c.origin == "typed" { chip("Sửa buổi này", white, on: false) { openEditor(editing: c) } }
        }
    }

    private func chip(_ text: String, _ colour: Color, on: Bool, _ action: @escaping () -> Void) -> some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(colour)
            .padding(.horizontal, 9).padding(.top, 2).padding(.bottom, 3)
            .background(RoundedRectangle(cornerRadius: 9).fill(colour.opacity(on ? 0x55 / 255.0 : 0x22 / 255.0)))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? colour : .clear, lineWidth: 1))
            .tap(action)
    }

    // ── Typing a session (or a new kind's name) ──
    private var editor: some View {
        VStack(alignment: .leading, spacing: 6) {
            InputBox(placeholder: namingKindFor != nil ? "Tên loại mới, vd: Thể thao, CLB, Làm thêm · Enter để lưu"
                                                       : "vd: Họp nhóm SWP 15h-16h30 phòng 304 · Enter để lưu",
                     text: $addText, focus: $addFocused, onSubmit: submitSession, onEscape: closeEditor)
            HStack(spacing: 8) {
                if namingKindFor == nil {
                    SegTrack {
                        Seg(label: "Chỉ ngày này", on: addOnce, padH: 9, padV: 3) { addOnce = true }
                        Seg(label: "Mỗi tuần", on: !addOnce, padH: 9, padV: 3) { addOnce = false }
                    }
                }
                Text(namingKindFor.map { "cho mọi buổi “\(String($0.prefix(24)))” · Esc để huỷ" }
                     ?? (addOnce ? "chỉ \(Timetable.dayName(day)) \(String(format: "%02d/%02d", Days.day(day), Days.month(day))) · Esc để huỷ"
                                 : "mỗi \(Timetable.dayName(day)) · Esc để huỷ"))
                    .font(.system(size: 11)).foregroundStyle(Color.w(0x88))
            }
        }
    }

    private func openEditor(editing: ClassSlot? = nil, namingKindFor: String? = nil) {
        importing = false
        editingClass = editing?.id
        self.namingKindFor = namingKindFor
        addOnce = editing == nil || editing?.date != nil
        addText = editing.map { "\($0.subject) \(Timetable.hm($0.start))-\(Timetable.hm($0.end))" + ($0.room.map { " phòng \($0)" } ?? "") } ?? ""
        withAnimation(.easeOut(duration: 0.2)) { editorOpen = true }
        DispatchQueue.main.async { addFocused = true }
    }

    private func closeEditor() {
        editingClass = nil
        namingKindFor = nil
        addFocused = false
        withAnimation(.easeOut(duration: 0.2)) { editorOpen = false }
    }

    private func submitSession() {
        let text = addText.trimmingCharacters(in: .whitespaces)
        if text.isEmpty { return }
        // A sheet link pasted here: read it as a sheet, not as a session
        if namingKindFor == nil && editingClass == nil && ScheduleImport.sheetCsvUrl(text) != nil {
            closeEditor()
            importing = true
            link = text
            loadPreview(text, mode: "auto")
            return
        }
        if let subject = namingKindFor {
            let key = schedule.addKind(text)
            kindPickerFor = nil
            closeEditor()
            schedule.setKind(subject, key)
            say("Đã tạo loại “\(text)” cho mọi buổi “\(subject)”")
            return
        }
        guard var slot = ScheduleImport.fromLine(text) else {
            say("Thiếu giờ rồi, vd: Họp nhóm 15h-16h30 (chỉ giờ bắt đầu thì tính 1 tiếng)", ok: false)
            return
        }
        slot.weekday = Days.iso(day)
        slot.date = addOnce ? day : nil
        let editing = editingClass
        if let id = editing { schedule.updateTyped(id, with: slot) } else { schedule.addTyped(slot) }
        kindPickerFor = nil
        closeEditor()
        addText = ""
        say((editing != nil ? "Đã sửa: " : "Đã thêm: ") + "\(slot.subject) \(Timetable.hm(slot.start))–\(Timetable.hm(slot.end))"
            + (slot.date != nil ? " · \(Timetable.dayName(day)) \(String(format: "%02d/%02d", Days.day(day), Days.month(day)))" : " · mỗi \(Timetable.dayName(day))"))
    }

    private func say(_ text: String, ok: Bool = true) {
        hint = text.isEmpty ? nil : text
        hintOk = ok
    }

    /// After an import: back to today's classes (never another day), and if exams / deadlines
    /// came in too, a button to the Hạn chót tab.
    private func imported(_ message: String, ok: Bool, toDeadlines: Bool = false) {
        say(message, ok: ok)
        day = Days.startOfDay(Date())
        self.toDeadlines = ok && toDeadlines
        withAnimation(.easeOut(duration: 0.2)) { importing = !(ok && schedule.hasAny) }
    }

    // ── Bringing a timetable in ──
    private var importView: some View {
        VStack(alignment: .leading, spacing: 0) {
            InputBox(icon: "link", iconColor: Theme.schedule, placeholder: "Dán link Google Sheet rồi Enter (chia sẻ: ai có link đều xem được)",
                     text: $link, focus: $linkFocused,
                     onSubmit: { let l = link.trimmingCharacters(in: .whitespaces); if !l.isEmpty { linkFocused = false; loadPreview(l, mode: "auto") } })
            if let p = preview {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Đọc được từ “\(p.title)”").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(p.summary + (p.exams.count + p.due.count > 0 ? " · lịch thi và hạn chót sẽ vào tab Hạn chót, được đếm ngược" : ""))
                        .font(.system(size: 11.5)).foregroundStyle(Color.w(0xCC)).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2).padding(.bottom, 6)
                    HStack(spacing: 4) {
                        ForEach([("auto", "Tự nhận"), ("classes", "Tất cả là buổi học"), ("exams", "Ngày cụ thể là lịch thi")], id: \.0) { key, label in
                            SegTrack { Seg(label: label, on: p.mode == key, padH: 9, padV: 3) { if p.mode != key { loadPreview(p.url, mode: key) } } }
                        }
                    }
                    .padding(.bottom, 6)
                    HStack(spacing: 6) {
                        ActionButton(title: "Lưu", background: .white, foreground: Color(hex: "#0B3B3B"), padH: 16, padV: 4) {
                            let toDl = p.exams.count + p.due.count > 0
                            let msg = schedule.apply(p)
                            preview = nil; link = ""
                            imported(msg, ok: true, toDeadlines: toDl)
                        }
                        ActionButton(title: "Huỷ", padV: 4) { withAnimation { preview = nil } }
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: "#1434C7C7")))
                .padding(.top, 8)
            }
            // Sheets already linked
            VStack(alignment: .leading, spacing: 4) {
                ForEach(schedule.sources, id: \.key) { src in
                    HStack {
                        Label("\(src.name) · \(src.classes) buổi" + (src.exams > 0 ? " · \(src.exams) lịch thi" : "") + " · đọc \(src.syncedAt.map { Timetable.ago($0) } ?? "chưa đọc")",
                              systemImage: "tablecells")
                            .font(.system(size: 11)).foregroundStyle(Color.w(0xBB)).lineLimit(1)
                        Spacer()
                        Text("Gỡ").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(hex: "#FF8A84"))
                            .padding(.leading, 8).padding(.vertical, 2)
                            .tap { schedule.removeSource(src.key); say("Đã gỡ sheet") }
                            .help("Gỡ sheet này và những gì nó thêm vào")
                    }
                }
            }
            .padding(.top, 6)
            HStack(spacing: 6) {
                ActionButton(title: "Dán ảnh / chữ lịch", fill: true) { pasteFromClipboard() }
                    .help("Chụp lịch (⌘⇧4, giữ Control để chép) rồi bấm · hoặc chép chữ lịch tuần trên FAP (⌘A ⌘C) rồi bấm · kéo ảnh vào đây cũng được")
                ActionButton(title: "Chọn file…", fill: true) { pickFile() }.help(".xlsx · .csv · .ics (lịch Google Calendar) · ảnh")
            }
            .padding(.top, 8)
            Text("Sheet / Excel cần các cột: Thứ · Bắt đầu · Kết thúc · Môn · Phòng. Kéo thả ảnh chụp lịch hoặc file vào bảng này cũng được. Ảnh được đọc ngay trên máy, không gửi đi đâu.")
                .font(.system(size: 11)).foregroundStyle(Color.w(0x88)).fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 2).padding(.top, 8)
            HStack(spacing: 8) {
                SmallSwitch(on: store.s.scheduleReminders) { schedule.setReminders(!store.s.scheduleReminders) }
                Text("Nhắc trước 15 phút · 20h báo lịch ngày mai").font(.system(size: 11.5)).foregroundStyle(Color.w(0xCC))
                Spacer()
                if schedule.hasAny {
                    ActionButton(title: confirmClear ? "Bấm lần nữa để xoá" : "Xoá lịch", background: Color(hex: "#33FF5A52"),
                                 foreground: Color(hex: "#FF8A84"), padH: 12, padV: 4) { clearTapped() }
                }
            }
            .padding(.top, 8)
        }
    }

    private func loadPreview(_ link: String, mode: String) {
        say("Đang đọc sheet…")
        Task {
            let (p, problem) = await ScheduleService.previewSheet(link, mode: mode)
            await MainActor.run {
                if let p { say(""); withAnimation(.easeOut(duration: 0.2)) { preview = p } } else { say(problem ?? "", ok: false) }
            }
        }
    }

    private func clearTapped() {
        if !confirmClear {
            confirmClear = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { confirmClear = false }
            return
        }
        confirmClear = false
        schedule.clear()
        link = ""
        say("Đã xoá lịch học")
        importing = true
    }

    private func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let img = NSImage(pasteboard: pb), pb.availableType(from: [.png, .tiff]) != nil {
            readPicture(img)
        } else if let text = pb.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if ScheduleImport.sheetCsvUrl(text) != nil { link = text; loadPreview(text, mode: "auto"); return }
            let msg = schedule.fromPastedText(text)
            imported(msg, ok: msg.hasPrefix("Đã"))
        } else {
            say("Chưa có ảnh hay chữ lịch trong clipboard. Chụp lịch (⌘⌃⇧4) hoặc chép chữ lịch tuần trên FAP rồi bấm lại, hoặc kéo ảnh vào đây.", ok: false)
        }
    }

    private func readPicture(_ img: NSImage) {
        say("Đang đọc ảnh…")
        Task {
            let (msg, count) = await schedule.fromImage(img)
            await MainActor.run { imported(msg, ok: count > 0) }
        }
    }

    private func importFile(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "heic", "bmp", "tiff", "gif"].contains(ext) {
            if let img = NSImage(contentsOf: url) { readPicture(img) }
            return
        }
        let msg = schedule.fromFile(url)
        imported(msg, ok: msg.hasPrefix("Đã"))
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.title = "Chọn file lịch học"
        panel.allowedContentTypes = ["xlsx", "csv", "tsv", "txt", "ics", "png", "jpg", "jpeg", "heic"].compactMap { UTType(filenameExtension: $0) }
        panel.allowsMultipleSelection = false
        model.typing = true          // keep the panel open while the dialog is up
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { result in
            model.typing = false
            if result == .OK, let url = panel.url { importFile(url) }
        }
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        guard let p = providers.first else { return false }
        if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = p.loadObject(ofClass: URL.self) { url, _ in if let url { DispatchQueue.main.async { importFile(url) } } }
            return true
        }
        if p.canLoadObject(ofClass: NSImage.self) {
            _ = p.loadObject(ofClass: NSImage.self) { img, _ in if let img = img as? NSImage { DispatchQueue.main.async { readPicture(img) } } }
            return true
        }
        return false
    }
}

/// A session's coloured block (Windows: ScheduleBlock's inner box).
struct SessionBlock: View {
    let c: ClassSlot
    let colour: Color
    let strong: Bool
    let line: String
    let badge: String
    let remove: () -> Void
    let click: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 1.5).fill(colour).frame(width: 3).padding(.vertical, 1).padding(.trailing, 9)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.subject).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                Text(line).font(.system(size: 10.5)).foregroundStyle(Color.w(0x99)).lineLimit(1)
            }
            Spacer(minLength: 0)
            Text(badge).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(colour)
                .padding(.horizontal, 7).padding(.top, 1).padding(.bottom, 2)
                .background(RoundedRectangle(cornerRadius: 9).fill(strong ? colour.opacity(0x4D / 255.0) : .clear))
                .padding(.leading, 8).padding(.trailing, 2)
            Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.w(0x88))
                .padding(6).opacity(hover ? 1 : 0).tap(remove).help("Xoá buổi này")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 9).fill(colour.opacity(strong ? 0x48 / 255.0 : 0x22 / 255.0)))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(strong ? colour.opacity(0xCC / 255.0) : .clear, lineWidth: 1))
        .overlay(c.origin == "typed" ? AnyView(DashedBox(colour: colour.opacity(0xB0 / 255.0))) : AnyView(EmptyView()))
        .onHover { hover = $0 }
        .tap(click)
        .help("Bấm để đổi loại buổi" + (c.origin == "typed" ? " hoặc sửa" : ""))
    }
}

/// The red "now" line with the time on its left.
struct NowLine: View {
    let now: Date
    var body: some View {
        let red = Color(hex: "#FF453A")
        HStack(spacing: 0) {
            Text(Timetable.hm(Days.minutesOfDay(now))).font(.system(size: 10.5, weight: .bold)).foregroundStyle(red)
                .frame(width: 38, alignment: .trailing).padding(.trailing, 6)
            ZStack(alignment: .leading) {
                Rectangle().fill(red).frame(height: 1.5).padding(.leading, 3)
                Circle().fill(red).frame(width: 7, height: 7)
            }
        }
        .padding(.top, 1).padding(.bottom, 7)
    }
}

/// Lays chips out in rows, wrapping (Windows: WrapPanel).
struct FlowLayout: Layout {
    var spacing: CGFloat = 5
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 500
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); widest = max(widest, x)
        }
        return CGSize(width: min(maxW, widest), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + sz.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}
