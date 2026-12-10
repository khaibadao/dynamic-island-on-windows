import SwiftUI
import AppKit
import IslandCore

/// Pictures of the island in its states, with sample data, drawn without a screen.
/// The build machine makes them on every build so the look can be checked before shipping.
@MainActor
enum Snapshot {
    static func render(to folder: URL, only: String? = nil) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let art = sampleArtwork()
        let darkArt = darkArtwork()

        func model() -> IslandModel {
            let m = IslandModel()
            m.notchSize = CGSize(width: 190, height: 32)   // a 14" MacBook Pro's notch
            m.hasNotch = true
            m.now = Calendar.current.date(bySettingHour: 15, minute: 43, second: 0, of: Date()) ?? Date()
            m.battery = (73, false)
            m.volume = 51
            return m
        }
        func playing(_ m: IslandModel) {
            m.moodOverride = .dance
            m.music.track = Track(title: "Thì Vui Biết Mấy", artist: "The Flob ft. Phùng Khánh Linh", artworkURL: nil,
                                  playing: true, position: 173, duration: 268, app: "Spotify")
            m.music.artwork = art
            m.music.palette = Palette.from(art)
        }

        var scenes: [(String, IslandModel)] = []
        var times: [String: TimeInterval] = [:]

        let closed = model(); playing(closed)
        scenes.append(("1-dong-co-nhac", closed))

        let alert = model(); playing(alert)
        alert.alert = IslandAlert(title: "Thì Vui Biết Mấy", subtitle: "The Flob ft. Phùng Khánh Linh", symbol: "music.note")
        scenes.append(("2-bao-bai-moi", alert))

        // the open music tab at three moments, to see the notes, glows and Mây move
        for (i, t) in [0.0, 4.0, 8.0].enumerated() {
            let music = model(); playing(music); music.expanded = true; music.tab = .music
            let name = "3-mo-nhac-\(["a", "b", "c"][i])"
            scenes.append((name, music)); times[name] = t
        }
        // a dark cover (like a night-time music video): the colours must still glow
        let dark = model(); playing(dark); dark.expanded = true; dark.tab = .music
        dark.music.track = Track(title: "ngày mùa đông - chillies", artist: "Chillies", artworkURL: nil,
                                 playing: true, position: 181, duration: 284, app: "Microsoft Edge")
        dark.music.artwork = darkArt
        dark.music.palette = Palette.from(darkArt)
        scenes.append(("3d-bia-toi", dark))

        let lyr = model(); playing(lyr); lyr.expanded = true; lyr.tab = .music
        scenes.append(("3e-loi-bai-hat", lyr))
        let vol = model(); playing(vol); vol.pop = .volume(0.62, false)
        scenes.append(("1b-am-luong", vol))
        let hs = model(); hs.pop = .headset(name: "AirPods Pro của Khai", percent: 78, parts: 2, low: false)
        scenes.append(("1c-tai-nghe", hs))
        let tm = model(); tm.startQuickTimer(minutes: 15, label: "Nấu mì")
        scenes.append(("1d-hen-gio", tm))

        let noMusic = model(); noMusic.expanded = true; noMusic.tab = .music; noMusic.moodOverride = .idle
        scenes.append(("4-mo-chua-co-nhac", noMusic))

        let focus = model(); playing(focus); focus.expanded = true; focus.tab = .focus
        focus.focus.preview(sessions: sampleForest(), running: (50, 0.6, .Cherry))
        focus.moodOverride = .focus
        scenes.append(("5-trong-cay", focus))

        let pick = model(); pick.expanded = true; pick.tab = .focus; pick.moodOverride = .idle
        pick.focus.preview(sessions: sampleForest(), running: nil)
        pick.focusView = "pick"
        scenes.append(("5b-chon-cay", pick))
        let st = model(); st.expanded = true; st.tab = .focus; st.moodOverride = .idle
        st.focus.preview(sessions: sampleForest(), running: nil)
        st.focusView = "stats"
        scenes.append(("5c-thong-ke", st))

        let clip = model(); playing(clip); clip.expanded = true; clip.tab = .clipboard
        let shotID = UUID()
        clip.clipboard.preview([
            ClipItem(time: Date().addingTimeInterval(-30), text: "https://github.com/khaibadao/dynamic-island-on-windows", source: "Microsoft Edge"),
            ClipItem(time: Date().addingTimeInterval(-400), text: "Nộp báo cáo lab OSG202 trước 23h59 thứ Sáu", source: "Messenger"),
            ClipItem(id: shotID, time: Date().addingTimeInterval(-900), imageFile: "x.bin", source: "Chụp màn hình"),
            ClipItem(time: Date().addingTimeInterval(-7200), text: "DE210098_LeKhai", pinned: true, source: "Notes"),
        ], images: [shotID: art])
        scenes.append(("6-copy", clip))

        // Hạn chót and Lịch học read the settings: fill them with a sample week
        let now = Calendar.current.date(bySettingHour: 15, minute: 43, second: 0, of: Date()) ?? Date()
        let today = Days.startOfDay(now), wd = Days.iso(now)
        Store.shared.change { s in
            s.deadlines = [
                Deadline(title: "Nộp báo cáo PRO192", due: now.addingTimeInterval(50 * 60)),
                Deadline(title: "Lab OSG202 tuần 12", due: now.addingTimeInterval(30 * 3600)),
                Deadline(title: "Thi PE NWC204", due: Days.at(Days.add(1, to: today), minutes: 7 * 60 + 30), exam: true),
                Deadline(title: "Kiểm tra cuối kì MAD101", due: Days.at(Days.add(6, to: today), minutes: 13 * 60), exam: true),
            ]
            s.notes = [QuickNote(text: "Mua sạc dự phòng", time: now.addingTimeInterval(-40 * 60))]
            s.schedule = [
                ClassSlot(weekday: wd, start: 7 * 60 + 30, end: 9 * 60 + 50, subject: "OSG202", room: "DE-C201", origin: "sheet"),
                ClassSlot(weekday: wd, start: 10 * 60, end: 12 * 60 + 20, subject: "MAD101", room: "BE-305", origin: "sheet"),
                ClassSlot(weekday: wd, start: 15 * 60 + 20, end: 17 * 60 + 40, subject: "PRO192", room: "DE-210", origin: "sheet"),
                ClassSlot(weekday: wd, start: 19 * 60, end: 20 * 60 + 30, subject: "Luyện IELTS Reading", origin: "typed"),
                ClassSlot(weekday: wd, start: 21 * 60, end: 22 * 60, subject: "Toán thầy Lư", room: "304", origin: "sheet"),
                ClassSlot(weekday: wd % 7 + 1, start: 7 * 60 + 30, end: 9 * 60 + 50, subject: "NWC204", origin: "sheet"),
            ]
            s.scheduleSources = [ScheduleSource(key: "sheet:demo", url: "https://docs.google.com/spreadsheets/d/x", name: "Lịch học kì Fall", syncedAt: now.addingTimeInterval(-2 * 3600), classes: 24, exams: 2)]
        }
        let dl = model(); dl.expanded = true; dl.tab = .deadlines; dl.moodOverride = .worried
        dl.startQuickTimer(minutes: 15, label: "Nấu mì")
        scenes.append(("7-han-chot", dl))

        let sc = model(); sc.expanded = true; sc.tab = .schedule; sc.moodOverride = .study
        scenes.append(("8-lich-hoc", sc))

        // single pieces, to find what a Mac without a graphics chip can't draw
        var parts: [(String, AnyView)] = [
            ("p-cat-moods", AnyView(catSheet())),
            ("p-wave", AnyView(WavySeekBar(progress: 0.6, playing: true).frame(width: 300, height: 20))),
            ("p-ambient", AnyView(AmbientBackdrop(palette: Palette.from(art), moving: false).frame(width: 600, height: 260))),
            ("p-trees", AnyView(HStack(spacing: 4) { ForEach(TreeKind.allCases, id: \.self) { k in TreeView(kind: k, at: 1.0) } })),
            ("p-trees-small", AnyView(HStack(spacing: 4) {
                TreeView(kind: .Oak, growth: 0.1, at: 1.0); TreeView(kind: .Oak, growth: 0.5, at: 1.0)
                TreeView(kind: .Cherry, dead: true, at: 1.0); TreeView(kind: .Maple, animated: false)
            })),
            ("p-slider", AnyView(ThinSlider(value: .constant(0.5)).frame(width: 120))),
        ]
        if only == "list" {
            print((scenes.map(\.0) + parts.map(\.0)).joined(separator: " "))
            return
        }
        if let only {
            scenes = scenes.filter { $0.0 == only }
            parts = parts.filter { $0.0 == only }
        }
        for (name, v) in parts {
            if let png = draw(v.padding(10).background(Color.black)) {
                try? png.write(to: folder.appendingPathComponent("\(name).png")); print("wrote \(name).png")
            }
        }
        if only == "3e-loi-bai-hat" { Store.shared.change { $0.lyricsOpen = true } }
        for (name, m) in scenes {
            AnimClock.fixed = times[name] ?? 2.0
            let view = ZStack(alignment: .top) {
                Desktop()
                IslandView().environmentObject(m)
                // the Mac's real notch (hardware), on top of everything
                NotchShape(radius: 8).fill(Color.black).frame(width: m.notchSize.width, height: m.notchSize.height)
            }
            .frame(width: NotchController.windowSize.width, height: 440, alignment: .top)
            .clipped()
            // once so the panel can measure its tab, then for real
            _ = draw(view)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            if let png = draw(view) {
                try? png.write(to: folder.appendingPathComponent("\(name).png"))
                print("wrote \(name).png")
            } else {
                print("could not draw \(name)")
            }
        }
    }

    /// With a graphics chip, SwiftUI draws it itself; on Macs without one (GitHub's Intel
    /// machines) the view is put in an off-screen window and AppKit draws it instead.
    static func draw<V: View>(_ view: V) -> Data? {
        #if arch(arm64)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.nsImage?.pngData()
        #else
        Theme.noGPU = true
        let size = NotchController.windowSize
        let host = NSHostingView(rootView: view)
        let fit = host.fittingSize
        host.frame = CGRect(origin: .zero, size: fit.width > 0 && fit.height > 0 ? CGSize(width: min(fit.width, size.width), height: min(fit.height, size.height)) : size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * 2), pixelsHigh: Int(host.bounds.height * 2),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
        #endif
    }

    /// Every mood of Mây, big, at four moments each (to check the drawing and the movement).
    static func catSheet() -> some View {
        let moods: [CatMood] = [.idle, .dance, .happy, .excited, .focus, .study, .stretch, .sleep, .yawn, .worried, .curious, .sad]
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(moods.enumerated()), id: \.offset) { _, mood in
                HStack(spacing: 14) {
                    Text(String(describing: mood)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).frame(width: 64, alignment: .leading)
                    ForEach([0.0, 0.2, 0.5, 2.9], id: \.self) { t in
                        CatAt(mood: mood, t: t)
                    }
                    CatPeekAt(mood: mood, t: 0.2)
                }
            }
        }
        .padding(16)
    }

    /// A stand-in album cover: warm colours with a few shapes, like a real one.
    static func sampleArtwork() -> NSImage {
        let size = NSSize(width: 300, height: 300)
        let img = NSImage(size: size)
        img.lockFocus()
        NSGradient(colors: [NSColor(red: 0.85, green: 0.22, blue: 0.16, alpha: 1), NSColor(red: 0.35, green: 0.06, blue: 0.08, alpha: 1)])?
            .draw(in: NSRect(origin: .zero, size: size), angle: -60)
        NSColor(red: 1, green: 0.78, blue: 0.35, alpha: 0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 95, y: 70, width: 110, height: 110)).fill()
        NSColor(red: 0.12, green: 0.04, blue: 0.05, alpha: 0.85).setFill()
        NSBezierPath(ovalIn: NSRect(x: 128, y: 103, width: 44, height: 44)).fill()
        let text = NSAttributedString(string: "VUI BIẾT MẤY", attributes: [.font: NSFont.systemFont(ofSize: 30, weight: .black),
                                                                           .foregroundColor: NSColor.white])
        text.draw(at: NSPoint(x: 40, y: 220))
        img.unlockFocus()
        return img
    }
}

/// What's behind the island in the pictures: a wallpaper and the menu bar with the notch.
private struct Desktop: View {
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Theme.rgb(0x2A, 0x3B, 0x5C), Theme.rgb(0x6B, 0x4A, 0x7A), Theme.rgb(0xC9, 0x7B, 0x63)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(Color.black.opacity(0.25)).frame(height: 32)
            HStack {
                Text("  Finder   File   Edit   View").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("Th 4 10 thg 12  15:43  ").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
            }
            .frame(height: 32)
        }
    }
}

extension NSImage {
    func pngData() -> Data? {
        guard let tiff = tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}

private struct CatAt: View {
    let mood: CatMood, t: TimeInterval
    var body: some View {
        MayCat(mood: mood, size: 64, at: t).frame(width: 80, height: 80)
    }
}
private struct CatPeekAt: View {
    let mood: CatMood, t: TimeInterval
    var body: some View {
        MayPeek(mood: mood, size: 40, at: t).frame(width: 50, height: 50).background(Capsule().fill(Color.black))
    }
}

extension Snapshot {
    /// A dark, low-colour cover (a night scene), the hard case for the colour wash.
    static func darkArtwork() -> NSImage {
        let size = NSSize(width: 300, height: 300)
        let img = NSImage(size: size)
        img.lockFocus()
        NSGradient(colors: [NSColor(red: 0.16, green: 0.12, blue: 0.07, alpha: 1), NSColor(red: 0.05, green: 0.04, blue: 0.03, alpha: 1)])?
            .draw(in: NSRect(origin: .zero, size: size), angle: -90)
        NSColor(red: 0.55, green: 0.38, blue: 0.18, alpha: 0.6).setFill()
        NSBezierPath(ovalIn: NSRect(x: 40, y: 20, width: 220, height: 90)).fill()
        NSColor(red: 0.08, green: 0.06, blue: 0.05, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 120, y: 60, width: 26, height: 140)).fill()
        NSBezierPath(rect: NSRect(x: 190, y: 50, width: 30, height: 150)).fill()
        img.unlockFocus()
        return img
    }
}

extension Snapshot {
    /// A few weeks of trees, for the garden and the chart.
    static func sampleForest() -> [FocusSession] {
        var out: [FocusSession] = []
        let kinds: [TreeKind] = [.Oak, .Pine, .Cherry, .Cactus, .Orange, .Oak, .Cherry, .Pine]
        for d in 0..<20 {
            let day = Days.add(-d, to: Days.startOfDay(Date()))
            for k in 0..<(d % 3 + 1) {
                out.append(FocusSession(start: day.addingTimeInterval(Double(8 + k * 3) * 3600), minutes: [25, 45, 50, 90][(d + k) % 4],
                                        success: (d + k) % 7 != 3, kind: kinds[(d * 2 + k) % kinds.count].rawValue))
            }
        }
        return out.sorted { $0.start < $1.start }
    }
}
