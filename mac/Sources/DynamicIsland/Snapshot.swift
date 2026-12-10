import SwiftUI
import AppKit
import Metal

/// Pictures of the island in its states, with sample data, drawn without a screen.
/// The build machine makes them on every build so the look can be checked before shipping.
@MainActor
enum Snapshot {
    static func render(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let art = sampleArtwork()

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
            m.music.track = Track(title: "Thì Vui Biết Mấy", artist: "The Flob ft. Phùng Khánh Linh", artworkURL: nil,
                                  playing: true, position: 173, duration: 268, app: "Spotify")
            m.music.artwork = art
            m.music.palette = Palette.from(art)
        }

        var scenes: [(String, IslandModel)] = []

        let closed = model(); playing(closed)
        scenes.append(("1-dong-co-nhac", closed))

        let alert = model(); playing(alert)
        alert.alert = IslandAlert(title: "Thì Vui Biết Mấy", subtitle: "The Flob ft. Phùng Khánh Linh", symbol: "music.note")
        scenes.append(("2-bao-bai-moi", alert))

        let music = model(); playing(music); music.expanded = true; music.tab = .music
        scenes.append(("3-mo-nhac", music))

        let noMusic = model(); noMusic.expanded = true; noMusic.tab = .music
        scenes.append(("4-mo-chua-co-nhac", noMusic))

        let focus = model(); playing(focus); focus.expanded = true; focus.tab = .focus
        focus.focus.preview(remaining: 19 * 60 + 44, length: 50 * 60)
        scenes.append(("5-trong-cay", focus))

        let clip = model(); playing(clip); clip.expanded = true; clip.tab = .clipboard
        clip.clipboard.preview([
            ClipItem(text: "https://github.com/khaibadao/dynamic-island-on-windows"),
            ClipItem(text: "Nộp báo cáo lab OSG202 trước 23h59 thứ Sáu"),
            ClipItem(image: art.pngData()),
            ClipItem(text: "DE210098_LeKhai"),
        ])
        scenes.append(("6-copy", clip))

        let dl = model(); dl.expanded = true; dl.tab = .deadlines
        let now = Date()
        dl.deadlines.preview([
            Deadline(title: "Nộp báo cáo PRO192", due: now.addingTimeInterval(50 * 60)),
            Deadline(title: "Thi PE NWC204", due: now.addingTimeInterval(20 * 3600)),
            Deadline(title: "Kiểm tra cuối kì MAD101", due: now.addingTimeInterval(4 * 86400)),
        ])
        scenes.append(("7-han-chot", dl))

        for (name, m) in scenes {
            let view = ZStack(alignment: .top) {
                Desktop()
                IslandView().environmentObject(m)
            }
            .frame(width: NotchController.windowSize.width, height: NotchController.windowSize.height)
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
        if MTLCreateSystemDefaultDevice() != nil {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            return renderer.nsImage?.pngData()
        }
        let size = NotchController.windowSize
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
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
