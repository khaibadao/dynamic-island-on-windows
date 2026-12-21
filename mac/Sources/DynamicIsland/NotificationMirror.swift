import AppKit
import ApplicationServices
import SwiftUI

/// One notification read off a macOS banner.
struct MirroredNote: Identifiable, Equatable {
    let id = UUID()
    let app: String
    let title: String
    let body: String
    let time: Date
}

/// Windows' notification island on a Mac: macOS has no way to read other apps' notifications,
/// but with Accessibility (Trợ năng) the banner Notification Center draws can be read. Each new
/// banner is shown on the island instead and the banner itself is closed, so you don't get both
/// (Windows: ToastSuppressor). The text stays in memory only (gone when the app quits).
final class NotificationMirror: ObservableObject {
    @Published private(set) var items: [MirroredNote] = []
    @Published private(set) var trusted = AXIsProcessTrusted()
    /// A new one came in: the island shows it.
    var onNew: ((MirroredNote, NSImage?) -> Void)?

    private var timer: Timer?
    private var seen: [String: Date] = [:]
    private var icons: [String: NSImage] = [:]
    private var loggedShapes = 0

    /// Runs all the time; each look checks the switch, so turning it on works at once.
    func start() {
        if Store.shared.s.mirrorBanners && !AXIsProcessTrusted() {
            // asks once; the answer comes when you switch it on in System Settings
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.poll() }
    }

    func stop() { timer?.invalidate(); timer = nil }

    func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    func clear() { items.removeAll() }

    /// Pictures mode: a few made-up ones.
    func sample(_ notes: [MirroredNote]) { items = notes; trusted = true }
    func remove(_ n: MirroredNote) { items.removeAll { $0.id == n.id } }

    func isMuted(_ app: String) -> Bool { Store.shared.s.mutedApps.contains(app) }
    func toggleMute(_ app: String) {
        Store.shared.change { s in
            if let i = s.mutedApps.firstIndex(of: app) { s.mutedApps.remove(at: i) } else { s.mutedApps.append(app) }
        }
        objectWillChange.send()
    }

    /// The app a notification came from, brought forward (Windows: a click opens its page).
    func open(app: String) {
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == app }) {
            running.activate()
        } else if let url = appURL(app) {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func icon(for app: String) -> NSImage? {
        if let i = icons[app] { return i }
        var image: NSImage?
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == app }) {
            image = running.icon
        } else if let url = appURL(app) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        }
        if let image { icons[app] = image }
        return image
    }

    private func appURL(_ app: String) -> URL? {
        for dir in ["/Applications", "/System/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
            let u = URL(fileURLWithPath: dir).appendingPathComponent(app + ".app")
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        return nil
    }

    // ── Reading the banners ──

    private func poll() {
        let ok = AXIsProcessTrusted()
        if ok != trusted { trusted = ok }
        guard ok, Store.shared.s.mirrorBanners,
              let nc = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first
        else { return }
        let app = AXUIElementCreateApplication(nc.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.25)
        guard let windows = Self.attr(app, kAXWindowsAttribute) as? [AXUIElement], !windows.isEmpty else { return }
        var banners: [AXUIElement] = []
        for w in windows { find(w, depth: 0, into: &banners) }
        let now = Date()
        seen = seen.filter { now.timeIntervalSince($0.value) < 30 }
        for b in banners { take(b, now: now) }
    }

    /// A banner: a group Notification Center marks as one, or anything with a Close action.
    private func find(_ e: AXUIElement, depth: Int, into out: inout [AXUIElement]) {
        if depth > 9 { return }
        let sub = Self.attr(e, kAXSubroleAttribute) as? String ?? ""
        if sub.hasPrefix("AXNotificationCenter") && !sub.contains("Stack") || (depth > 1 && closeAction(e) != nil && !texts(e).isEmpty) {
            out.append(e)
            return
        }
        for c in (Self.attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { find(c, depth: depth + 1, into: &out) }
    }

    private func take(_ banner: AXUIElement, now: Date) {
        let parts = texts(banner)
        guard !parts.isEmpty else { return }
        logShape(banner)
        let desc = Self.attr(banner, kAXDescriptionAttribute) as? String ?? ""
        let (app, title, body) = split(parts: parts, desc: desc, banner: banner)
        let key = app + "\u{1}" + title + "\u{1}" + body
        if seen[key] != nil { return }
        seen[key] = now
        if isMuted(app) { return }   // muted: left to macOS
        let note = MirroredNote(app: app, title: title, body: body, time: now)
        items.insert(note, at: 0)
        if items.count > 50 { items.removeLast(items.count - 50) }
        // shown on the island, so the banner goes (unless Không làm phiền keeps the island quiet)
        if !Store.shared.s.doNotDisturb {
            onNew?(note, icon(for: app))
            close(banner)
        }
    }

    /// Title, subtitle, body: by their identifiers when macOS gives them, else in order.
    private func texts(_ e: AXUIElement) -> [(String, String)] {
        var out: [(String, String)] = []
        func walk(_ x: AXUIElement, _ d: Int) {
            if d > 4 { return }
            if (Self.attr(x, kAXRoleAttribute) as? String) == kAXStaticTextRole as String,
               let v = Self.attr(x, kAXValueAttribute) as? String, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                out.append((Self.attr(x, kAXIdentifierAttribute) as? String ?? "", v))
            }
            for c in (Self.attr(x, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) }
        }
        walk(e, 0)
        return out
    }

    private func split(parts: [(String, String)], desc: String, banner: AXUIElement) -> (String, String, String) {
        let byId = Dictionary(parts.map { ($0.0.lowercased(), $0.1) }, uniquingKeysWith: { a, _ in a })
        var title = byId["title"] ?? parts.first?.1 ?? ""
        var body = byId["body"] ?? (parts.count > 1 ? parts.dropFirst().map(\.1).joined(separator: " · ") : "")
        if let sub = byId["subtitle"], !sub.isEmpty { body = body.isEmpty ? sub : sub + " · " + body }
        // the app: the banner's description starts with it ("Messages, Lan, hello"), or its icon is named
        var app = ""
        let first = desc.components(separatedBy: ", ").first ?? ""
        if !first.isEmpty && first != title && !body.hasPrefix(first) { app = first }
        if app.isEmpty { app = imageName(banner) ?? "" }
        if app.isEmpty { app = "Thông báo" }
        if title.isEmpty { title = app }
        if body == title { body = "" }
        return (app, title, body)
    }

    private func imageName(_ e: AXUIElement) -> String? {
        for c in (Self.attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
            if (Self.attr(c, kAXRoleAttribute) as? String) == kAXImageRole as String,
               let d = Self.attr(c, kAXDescriptionAttribute) as? String, !d.isEmpty { return d }
        }
        return nil
    }

    private func closeAction(_ e: AXUIElement) -> String? {
        var names: CFArray?
        guard AXUIElementCopyActionNames(e, &names) == .success, let list = names as? [String] else { return nil }
        // "Name:Close\nTarget:0x0\nSelector:(null)" on recent macOS; plain "Close" or AXCancel elsewhere
        return list.first { $0.hasPrefix("Name:Close") || $0 == "Close" || $0 == "Đóng" || $0.hasPrefix("Name:Đóng") }
            ?? list.first { $0 == kAXCancelAction as String }
    }

    private func close(_ banner: AXUIElement) {
        if let a = closeAction(banner) {
            AXUIElementPerformAction(banner, a as CFString)
            return
        }
        // a close button inside it
        for c in (Self.attr(banner, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
            let role = Self.attr(c, kAXRoleAttribute) as? String
            let d = (Self.attr(c, kAXDescriptionAttribute) as? String ?? "").lowercased()
            if role == kAXButtonRole as String && (d.contains("close") || d.contains("đóng")) {
                AXUIElementPerformAction(c, kAXPressAction as CFString)
                return
            }
        }
    }

    /// The first few banners' shapes (roles, ids, actions; never their text) go to a log, so
    /// reading them can be fixed if a macOS update moves things around.
    private func logShape(_ banner: AXUIElement) {
        guard loggedShapes < 3 else { return }
        loggedShapes += 1
        var lines: [String] = ["— \(Date()) · macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"]
        func walk(_ e: AXUIElement, _ d: Int) {
            if d > 5 { return }
            let role = Self.attr(e, kAXRoleAttribute) as? String ?? ""
            let sub = Self.attr(e, kAXSubroleAttribute) as? String ?? ""
            let ident = Self.attr(e, kAXIdentifierAttribute) as? String ?? ""
            let text = (Self.attr(e, kAXValueAttribute) as? String)?.count ?? 0
            let desc = (Self.attr(e, kAXDescriptionAttribute) as? String)?.components(separatedBy: ", ").count ?? 0
            var names: CFArray?
            AXUIElementCopyActionNames(e, &names)
            let acts = ((names as? [String]) ?? []).map { $0.components(separatedBy: "\n").first ?? $0 }
            lines.append(String(repeating: "  ", count: d) + "\(role) [\(sub)] id=\(ident) text=\(text) descParts=\(desc) acts=\(acts)")
            for c in (Self.attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(c, d + 1) }
        }
        walk(banner, 0)
        guard !Store.inMemory else { return }
        let url = Store.folder.appendingPathComponent("banner-shape.log")
        let text = lines.joined(separator: "\n") + "\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(Data(text.utf8)); try? h.close()
        } else {
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private static func attr(_ e: AXUIElement, _ a: String) -> AnyObject? {
        var v: AnyObject?
        return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil
    }
}
