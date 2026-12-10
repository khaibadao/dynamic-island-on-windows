import XCTest
@testable import IslandCore

/// The Windows app's tests (tests/DynamicIslandNotifier.Tests), case for case.
final class ScheduleImportTests: XCTestCase {
    func hm(_ h: Int, _ m: Int) -> Int { h * 60 + m }

    func testWeekdays() {
        let cases: [(String, Int)] = [("Thứ 2", 1), ("T3", 2), ("thứ tư", 3), ("5", 4), ("FRI", 5), ("Saturday", 6), ("CN", 7), ("Chủ nhật", 7), ("Môn", 0)]
        for (t, e) in cases { XCTAssertEqual(ScheduleImport.weekday(t), e, t) }
    }

    func testSheetWithHeader() {
        let csv = "Thứ,Bắt đầu,Kết thúc,Môn,Phòng\n2,7:30,9:50,OSG202,DE-C201\nThứ 4,12:50,15:10,MAD101,BE-305\n"
        let slots = ScheduleImport.fromTable(ScheduleImport.parseCsv(csv), origin: "sheet")
        XCTAssertEqual(slots.count, 2)
        XCTAssertEqual(slots[0].weekday, 1)
        XCTAssertEqual(slots[0].start, hm(7, 30))
        XCTAssertEqual(slots[0].end, hm(9, 50))
        XCTAssertEqual(slots[0].subject, "OSG202")
        XCTAssertEqual(slots[0].room, "DE-C201")
        XCTAssertEqual(slots[1].weekday, 3)
    }

    func testSheetWithTimeRangeAndSemicolons() {
        let slots = ScheduleImport.fromTable(ScheduleImport.parseCsv("Môn;Thứ;Giờ\nPRO192;T6;10h00 - 12h20\n"), origin: "file")
        XCTAssertEqual(slots.count, 1)
        XCTAssertEqual(slots[0].weekday, 5)
        XCTAssertEqual(slots[0].start, hm(10, 0))
        XCTAssertEqual(slots[0].end, hm(12, 20))
    }

    func testFapWeeklyText() {
        let text = [
            "YEAR 2026\tMON\tTUE\tWED\tTHU\tFRI\tSAT\tSUN",
            "WEEK 09/11 To 15/11\t09/11\t10/11\t11/11\t12/11\t13/11\t14/11\t15/11",
            "Slot 0\t-\t-\t-\t-\t-\t-\t-",
            "Slot 1\tOSG202-", "at DE-C201", "(Not yet)", "(7:30-9:50)\t-\tMAD101-", "at BE-305", "(attended)", "(7:30-9:50)\t-\t-\t-\t-",
            "Slot 2\t-\tPRO192-", "at DE-210", "(10:00-12:20)\t-\t-\t-\t-\t-",
        ].joined(separator: "\n")
        let slots = ScheduleImport.fromText(text, origin: "fap")
        XCTAssertEqual(slots.count, 3)
        let osg = slots.first { $0.subject == "OSG202" }!
        XCTAssertEqual(osg.weekday, 1)
        XCTAssertEqual(osg.room, "DE-C201")
        XCTAssertEqual(slots.first { $0.subject == "MAD101" }!.weekday, 3)
        let pro = slots.first { $0.subject == "PRO192" }!
        XCTAssertEqual(pro.weekday, 2)
        XCTAssertEqual(pro.start, hm(10, 0))
    }

    func testPlainLinesWithDays() {
        let slots = ScheduleImport.fromText("Thứ 2\nOSG202 7:30-9:50 phòng 304\nThứ 5\nNWC203c 15:20 - 17:40", origin: "fap")
        XCTAssertEqual(slots.count, 2)
        XCTAssertEqual(slots[0].room, "304")
        XCTAssertEqual(slots[1].weekday, 4)
        XCTAssertEqual(slots[1].subject, "NWC203c")
    }

    func testPhotoWordsByColumn() {
        func w(_ t: String, _ x: Double, _ y: Double) -> ScheduleImport.Word { .init(t, x, y, Double(t.count * 7), 12) }
        let words = [w("MON", 100, 10), w("TUE", 200, 10), w("WED", 300, 10), w("THU", 400, 10),
                     w("OSG202", 95, 50), w("(7:30-9:50)", 92, 66), w("MAD101", 295, 50), w("(12:50-15:10)", 290, 66)]
        let slots = ScheduleImport.fromWords(words, origin: "photo")
        XCTAssertEqual(slots.count, 2)
        XCTAssertEqual(slots.first { $0.subject == "OSG202" }!.weekday, 1)
        XCTAssertEqual(slots.first { $0.subject == "MAD101" }!.weekday, 3)
    }

    func testCalendarFile() {
        let ics = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:20261109T073000\r\nDTEND:20261109T095000\r\nRRULE:FREQ=WEEKLY;COUNT=10\r\nSUMMARY:OSG202\r\nLOCATION:DE-C201\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
        let slots = ScheduleImport.fromIcs(ics, origin: "file")
        XCTAssertEqual(slots.count, 1)
        XCTAssertNil(slots[0].date)
        XCTAssertEqual(slots[0].weekday, 1)
        XCTAssertEqual(slots[0].room, "DE-C201")
    }

    func testSheetLink() {
        XCTAssertEqual(ScheduleImport.sheetCsvUrl("https://docs.google.com/spreadsheets/d/abc_123/edit#gid=42"),
                       "https://docs.google.com/spreadsheets/d/abc_123/export?format=csv&gid=42")
        XCTAssertNil(ScheduleImport.sheetCsvUrl("https://example.com"))
    }

    func testExams() {
        for (t, e) in [("Thi PE PRO192", true), ("Kiểm tra giữa kỳ MAD", true), ("PE PRO192", true), ("Nộp báo cáo", false), ("Thiết kế web", false)] {
            XCTAssertEqual(DeadlineText.isExamTitle(t), e, t)
        }
    }

    func testGridSheetWithTimeColumn() {
        let text = "THỜI KHÓA BIỂU NĂM HỌC 2026-2027 (Áp dụng sau GKI - Đã sửa đổi)\n\tTHỜI GIAN\tTHỨ 2\tTHỨ 3\tTHỨ 4\tTHỨ 5\tTHỨ 6\tTHỨ 7\tCHỦ NHẬT\nSÁNG\t4h - 6h\tChuyên đề Anh ( Thầy Cường )\tChuyên đề Anh ( Cô Thương )\tChuyên đề Anh ( Thầy Cường )\tChuyên đề Anh ( Cô Thương )\tChuyên đề Anh ( Thầy Cường )\tChuyên đề Anh ( Cô Thương )\t\n\t6h45\tVào lớp\tVào lớp\tVào lớp\tVào lớp\tVào lớp\tVào lớp\tDậy\n\t7h-7h45\tChào cờ\tVăn\tVăn\tToán\tToán\tChuyên đề ( Cô Thương )\t7h15-8h45: IELTS Writing cô Mến\n\t7h50-8h35\tTin học\tVăn\tVăn\tToán\tToán\tChuyên đề ( Cô Thương )\t\n\t8h35-8h55\tGiải lao\tGiải lao\tGiải lao\tGiải lao\tGiải lao\tGiải lao\tBTVN cô Mến\n\t8h55-9h40\tTin học\tGiáo dục địa phương\tTiếng pháp\tSử\tChuyên đề ( Thầy Cường )\tToán\t\n\t9h45-10h30\tKinh tế pháp luật\tLý\tTiếng pháp\tSử\tChuyên đề ( Thầy Cường )\t\tDạy Tom\n\t10h35-11h20\tKinh tế pháp luật\tLý\tChuyên đề ( Cô Thương )\tTiếng Pháp\tLý\t\t\nCHIỀU\t13h-14h\tGiải đề HSGTP 12\tToán\tToán\tToán\tToán\tHọc Mỹ thuật\tIELTS Writing Task 1\n\t14h-15h\t\tHọc Thể dục-GDQP\tHọc chuyên đề cô Thương\tLuyện IELTS Writing task 1\tHọc chuyên đề thầy Cường\t\tIELTS Writing Task 2\n\t15h-16h\t\t\t\tLuyện IELTS Writing task 2\t\tGiải lao\t15h30-17h: Toán thầy Lư\n\t16h-17h\tLý\t\tVăn\tVăn\tLuyện Listening\tVăn\t\n\t17h-18h\t\t\t\t17h30-19h: Toán thầy Lư\t17h-19h: Văn thầy Dũng\t17h-19h: Văn thầy Dũng\t\nTỐI\t19h-20h30 (1h30)\tLuyện IELTS Reading\t19h15-20h45: IELTS Speaking thầy Chương\t19h-20h30: Toán thầy Lư\t19h15-20h45: IELTS Reading x Listening cô Trân\t19h-21h: Văn thầy Dũng\tLuyện IELTS Reading\tBù môn\n\t20h30-21h30 (1h)\tBTVN Toán thầy Lư\t\tBTVN Toán thầy Lư\t\t\tVăn\t\n\t21h30-22h30 (1h)\tVăn\tLuyện Listening\tLý\tBTVN cô Trân\tBTVN Toán thầy Lư\tLý\t\n\t22h30-23h (30p)\tLuyện Speaking\tLuyện Speaking\tLuyện Speaking\t22h30-0h: Dạy IELTS Reading\t22h30-0h: Dạy IELTS Writing\tLuyện Listening\t\n\t23h-23h30\tLuyện Listening\tLuyện Listening\tLuyện Listening\tLuyện Speaking\tLuyện Speaking\tLuyện Speaking\t"
        let slots = ScheduleImport.fromTable(ScheduleImport.parseCsv(text), origin: "sheet")
        let van = slots.filter { $0.weekday == 2 && $0.subject == "Văn" && $0.start == hm(7, 0) }
        XCTAssertEqual(van.count, 1)
        XCTAssertEqual(van.first?.end, hm(8, 35))
        let toan = slots.filter { $0.weekday == 4 && $0.subject == "Toán thầy Lư" && $0.start == hm(17, 30) }
        XCTAssertEqual(toan.count, 1)
        XCTAssertEqual(toan.first?.end, hm(19, 0))
        XCTAssertTrue(slots.contains { $0.weekday == 5 && $0.subject == "Dạy IELTS Writing" && $0.end == 1440 })
        XCTAssertFalse(slots.contains { ["Giải lao", "Vào lớp", "Dậy"].contains($0.subject) })
        XCTAssertTrue(slots.contains { $0.weekday == 7 && $0.subject == "IELTS Writing cô Mến" && $0.start == hm(7, 15) })
        XCTAssertTrue(slots.contains { $0.weekday == 1 && $0.subject == "Chuyên đề Anh ( Thầy Cường )" && $0.start == hm(4, 0) && $0.end == hm(6, 0) })
        XCTAssertGreaterThan(slots.count, 60)
    }

    func testKinds() {
        for (s, k) in [("Văn", "class"), ("Chuyên đề ( Thầy Cường )", "extra"), ("Toán thầy Lư", "extra"), ("BTVN Toán thầy Lư", "self"),
                       ("Luyện IELTS Reading", "self"), ("Dạy IELTS Writing", "teach"), ("OSG202", "class")] {
            XCTAssertEqual(Timetable.kind(s), k, s)
        }
    }

    func testLineTypedByHand() {
        let a = ScheduleImport.fromLine("Họp nhóm SWP 15h-16h30 phòng 304")!
        XCTAssertEqual(a.subject, "Họp nhóm SWP")
        XCTAssertEqual(a.start, hm(15, 0)); XCTAssertEqual(a.end, hm(16, 30)); XCTAssertEqual(a.room, "304")
        let b = ScheduleImport.fromLine("Gym 18h")!
        XCTAssertEqual(b.subject, "Gym"); XCTAssertEqual(b.end, hm(19, 0))
        XCTAssertNil(ScheduleImport.fromLine("không có giờ"))
    }

    func testExamListWithHeader() {
        let rows = ScheduleImport.parseCsv("LỊCH THI HỌC KỲ FALL 2026\nSTT,Ngày thi,Môn thi,Giờ thi,Phòng thi\n1,18/11/2026,MAD101,7h30-9h00,DE-201\n2,Thứ 6 20/11/2026,PRO192,13:00 - 14:30,BE-305\n")
        let slots = ScheduleImport.fromTable(rows, origin: "sheet")
        XCTAssertEqual(slots.count, 2)
        XCTAssertEqual(slots[0].date, Days.make(2026, 11, 18))
        XCTAssertEqual(slots[0].start, hm(7, 30))
        XCTAssertEqual(slots[0].room, "DE-201")
        XCTAssertTrue(ScheduleImport.isExamSheet(rows))
        let p = Timetable.sort(url: "u", title: "t", slots, mode: "auto", examSheet: true)
        XCTAssertEqual(p.exams.count, 2)
        XCTAssertTrue(p.weekly.isEmpty)
    }

    func testDatedRowsWithoutHeader() {
        let csv = "18/11 | Thi Toán | 7h30\n20/11 | Thi Văn | 9h-11h\n25/11 | Nộp đồ án SWP\n".replacingOccurrences(of: " | ", with: ",")
        let slots = ScheduleImport.fromTable(ScheduleImport.parseCsv(csv), origin: "sheet")
        XCTAssertEqual(slots.count, 3)
        let toan = slots.first { $0.subject == "Thi Toán" }!
        XCTAssertEqual(Days.month(toan.date!), 11)
        XCTAssertEqual(toan.start, hm(7, 30))
        let p = Timetable.sort(url: "u", title: "t", slots, mode: "auto", examSheet: false)
        XCTAssertEqual(p.exams.count, 2)
        XCTAssertEqual(p.due.map(\.subject), ["Nộp đồ án SWP"])
        XCTAssertTrue(p.dated.isEmpty)
        XCTAssertTrue(Timetable.sort(url: "u", title: "t", slots, mode: "classes", examSheet: false).exams.isEmpty)
    }

    func testGridByDate() {
        let slots = ScheduleImport.fromTable(ScheduleImport.parseCsv("Giờ,18/11,19/11,20/11\n7h-9h,Toán,,Văn\n13h-15h,,Lý,\n"), origin: "sheet")
        XCTAssertEqual(slots.count, 3)
        XCTAssertTrue(slots.contains { $0.subject == "Lý" && Days.day($0.date!) == 19 && $0.start == hm(13, 0) })
    }

    func testDates() {
        for (t, m, d) in [("18/11", 11, 18), ("Thứ 3, 18-11", 11, 18), ("2026-11-18", 11, 18)] {
            let x = ScheduleImport.dateIn(t)!
            XCTAssertEqual(Days.month(x), m, t); XCTAssertEqual(Days.day(x), d, t)
        }
    }

    func testDeadlineSheetWithoutTimes() {
        let rows: [[String]] = [
            ["DEALDINE", "", "", "", "", "", ""],
            ["STT", "Date", "CÔNG VIỆC", "", "TIẾN ĐỘ", "CHECK", "NOTE"],
            ["", "", "NỘI DUNG", "", "", "", "CHI TIẾT"],
            ["1", "18/11", "Kiểm tra cuối kì NWC", "- Kiểm tra PE + FE", "Chưa hoàn thành", "", ""],
            ["2", "20/11", "Kiểm tra cuối kì MAD", "- Kiêm tra PE", "Chưa hoàn thành", "", ""],
            ["3", "21/11", "Kiểm tra cuối kì OSG", "- Kiêm tra PE", "Hoàn thành", "", ""],
            ["4", "25/11", "Nộp báo cáo SWP", "", "Chưa hoàn thành", "", ""],
            ["5", "", "", "", "\u{200B}", "", ""],
        ]
        let slots = ScheduleImport.fromTable(rows, origin: "sheet")
        XCTAssertEqual(slots.count, 3)
        XCTAssertTrue(slots.allSatisfy(\.allDay))
        XCTAssertTrue(ScheduleImport.isDeadlineSheet(rows))
        let p = Timetable.sort(url: "u", title: "t", slots, mode: "auto", examSheet: false, deadlineSheet: true)
        XCTAssertEqual(p.exams.count, 2)
        XCTAssertEqual(p.due.map(\.subject), ["Nộp báo cáo SWP"])
        XCTAssertTrue(p.weekly.isEmpty); XCTAssertTrue(p.dated.isEmpty)
    }

    func testLinkTypedAsSessionIsNotATime() {
        let link = "https://docs.google.com/spreadsheets/d/1k36O0wXSKv559aZRg2H2hl5TJ3uyVEzXocQyv0pS54I/edit?gid=0#gid=0"
        XCTAssertNil(ScheduleImport.fromLine(link))
        XCTAssertNotNil(ScheduleImport.sheetCsvUrl(link))
    }
}

final class DeadlineParseTests: XCTestCase {
    let now = Days.make(2026, 11, 5, 14, 0)!

    func testReadsTitleAndDue() {
        let cases: [(String, String, Int, Int, Int, Int, Int)] = [
            ("Nộp báo cáo PRO 15/11 17h", "Nộp báo cáo PRO", 2026, 11, 15, 17, 0),
            ("Thi mai 9h30", "Thi", 2026, 11, 6, 9, 30),
            ("Họp nhóm thứ 6 20h", "Họp nhóm", 2026, 11, 6, 20, 0),
            ("Bài tập 20/11", "Bài tập", 2026, 11, 20, 23, 59),
            ("Lab OSG 18:45 hôm nay", "Lab OSG", 2026, 11, 5, 18, 45),
            ("Đi học 7 giờ sáng mai", "Đi học", 2026, 11, 6, 7, 0),
            ("Gặp thầy 3h chiều mốt", "Gặp thầy", 2026, 11, 7, 15, 0),
            ("Thi cuối kỳ 3/1/2027", "Thi cuối kỳ", 2027, 1, 3, 23, 59),
            ("Ôn MAD 2/1", "Ôn MAD", 2027, 1, 2, 23, 59),
            ("Sáng mai đi Coffee học bài 7h", "Đi Coffee học bài", 2026, 11, 6, 7, 0),
            ("chiều nay 3h họp nhóm", "Họp nhóm", 2026, 11, 5, 15, 0),
            ("Nộp lab vào lúc 21h tối mai", "Nộp lab", 2026, 11, 6, 21, 0),
        ]
        for (text, title, y, mo, d, h, mi) in cases {
            let p = DeadlineText.parse(text, now: now)
            XCTAssertNotNil(p, text)
            XCTAssertEqual(p?.title, title, text)
            XCTAssertEqual(p?.due, Days.make(y, mo, d, h, mi), text)
        }
    }

    func testATimeAlreadyPastTodayMeansTomorrow() {
        XCTAssertEqual(DeadlineText.parse("Gọi mẹ 9h", now: now)?.due, Days.make(2026, 11, 6, 9, 0))
    }

    func testEditingTextReadsBackTheSame() {
        let d = Deadline(title: "Nộp báo cáo PRO", due: Days.make(2026, 11, 15, 17, 0)!)
        let p = DeadlineText.parse(DeadlineText.editText(d), now: now)
        XCTAssertEqual(p?.title, d.title)
        XCTAssertEqual(p?.due, d.due)
    }

    func testNoDateOrTimeIsRejected() { XCTAssertNil(DeadlineText.parse("Làm bài tập", now: now)) }

    func testSaysHowLongIsLeft() {
        XCTAssertEqual(DeadlineText.left(now.addingTimeInterval(2 * 86400), now: now), "còn 2 ngày")
        XCTAssertEqual(DeadlineText.left(now.addingTimeInterval(3 * 3600), now: now), "còn 3 giờ")
        XCTAssertEqual(DeadlineText.left(now.addingTimeInterval(-3600), now: now), "quá hạn 1 giờ")
    }
}

final class QuickTimerTests: XCTestCase {
    func testReadsTimers() {
        let cases: [(String, Int, String)] = [("15p nấu mì", 15, "Nấu mì"), ("nấu mì 15 phút", 15, "Nấu mì"), ("phơi đồ 40ph", 40, "Phơi đồ"),
                                              ("1h30p giặt đồ", 90, "Giặt đồ"), ("hẹn giờ 5p", 5, "Hẹn giờ"), ("25'", 25, "Hẹn giờ"),
                                              ("10 min tea", 10, "Tea"), ("ngủ trưa 20p nữa", 20, "Ngủ trưa")]
        for (t, m, l) in cases {
            let r = QuickTimer.parse(t)
            XCTAssertEqual(r?.minutes, m, t); XCTAssertEqual(r?.label, l, t)
        }
    }

    func testLeavesDeadlinesAndNotesAlone() {
        for t in ["Nộp báo cáo PRO 15/11 17h", "Thi mai 9h30", "Lab OSG 18:45 hôm nay", "mua 2 hộp mì", "0p", "Đi học 7 giờ sáng mai"] {
            XCTAssertNil(QuickTimer.parse(t), t)
        }
    }
}

final class LyricsTextTests: XCTestCase {
    func testLrc() {
        let l = LyricsText.parseLrc("[00:12.50]Một\n[00:05.00][01:00.00]Hai\n[ti:x]\n[00:20.00]作词: ai đó\n[00:30.00]")
        XCTAssertEqual(l.map(\.text), ["Hai", "Một", "♪", "Hai"])
        XCTAssertEqual(l[1].time, 12.5, accuracy: 0.001)
    }
    func testYoutubeTitleGuesses() {
        let g = LyricsText.guesses(title: "JACK - J97 | LƯU NIÊN | Album Nhạc (Official MV)", artist: "JACK - J97")
        XCTAssertTrue(g.contains { $0.0 == "LƯU NIÊN" }, "\(g)")
        let h = LyricsText.guesses(title: "Thì Vui Biết Mấy (Official Music Video)", artist: "The Flob - Topic")
        XCTAssertEqual(h.first?.0, "Thì Vui Biết Mấy")
        XCTAssertEqual(h.first?.1, "The Flob")
    }
    func testNormalize() { XCTAssertEqual(LyricsText.normalize("Lưu Niên – Đi!"), "luuniendi") }
}
