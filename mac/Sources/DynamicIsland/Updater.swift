import AppKit
import CryptoKit
import SwiftUI

/// Checks GitHub for a newer Mac build (tags `mac-v…`) when the app opens and every 6 hours,
/// shows "Có bản mới" with what changed, and installs it: download, check the SHA-256, swap
/// the app in place, open it again. Port of the Windows UpdateChecker + UpdateWindow.
final class Updater: ObservableObject {
    static let shared = Updater()
    static let repo = "khaibadao/dynamic-island-on-windows"

    struct Release: Equatable {
        let version: String, notes: String, zip: URL, sha: URL?
    }

    @Published var found: Release?
    @Published var status: String?
    @Published var installing = false
    private var timer: Timer?
    private var window: NSWindow?
    private var skipped: String? { UserDefaults.standard.string(forKey: "skippedVersion") }

    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { self.check(manual: false) }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.check(manual: false) }
    }

    /// `manual`: from the menu, so say so when there's nothing new.
    func check(manual: Bool, onNothing: ((String) -> Void)? = nil) {
        var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repo)/releases?per_page=40")!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 20
        URLSession.shared.dataTask(with: req) { data, _, error in
            guard let data, error == nil, let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                DispatchQueue.main.async { if manual { onNothing?("Không kiểm tra được (mạng?). Thử lại sau nhé.") } }
                return
            }
            let beta = Store.shared.s.betaChannel || Self.isBeta(Self.current)
            var best: Release?
            for r in list {
                guard let tag = r["tag_name"] as? String, tag.hasPrefix("mac-v"), (r["draft"] as? Bool) != true else { continue }
                let v = String(tag.dropFirst(5))
                // Beta builds only for the Beta channel (or while you're on a beta already)
                if Self.isBeta(v) && !beta { continue }
                guard Self.compare(v, Self.current) > 0, best.map({ Self.compare(v, $0.version) > 0 }) ?? true else { continue }
                let assets = r["assets"] as? [[String: Any]] ?? []
                func asset(_ name: String) -> URL? {
                    (assets.first { ($0["name"] as? String) == name }?["browser_download_url"] as? String).flatMap(URL.init(string:))
                }
                guard let zip = asset("DynamicIsland-mac.zip") else { continue }
                best = Release(version: v, notes: r["body"] as? String ?? "", zip: zip, sha: asset("DynamicIsland-mac.zip.sha256"))
            }
            DispatchQueue.main.async {
                guard let best else { if manual { onNothing?("Bạn đang dùng bản mới nhất (v\(Self.current)).") }; return }
                if !manual && best.version == self.skipped { return }
                self.found = best
                self.status = nil
                self.show()
            }
        }.resume()
    }

    static func isBeta(_ v: String) -> Bool { v.contains("-") }

    /// Semantic versions: 0.2.0-beta.3 < 0.2.0-beta.10 < 0.2.0.
    static func compare(_ a: String, _ b: String) -> Int {
        func split(_ v: String) -> ([Int], [String]) {
            let parts = v.split(separator: "-", maxSplits: 1).map(String.init)
            let core = parts[0].split(separator: ".").map { Int($0) ?? 0 }
            let pre = parts.count > 1 ? parts[1].split(separator: ".").map(String.init) : []
            return (core, pre)
        }
        let (ca, pa) = split(a), (cb, pb) = split(b)
        for i in 0..<max(ca.count, cb.count) {
            let x = i < ca.count ? ca[i] : 0, y = i < cb.count ? cb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        if pa.isEmpty && pb.isEmpty { return 0 }
        if pa.isEmpty { return 1 }
        if pb.isEmpty { return -1 }
        for i in 0..<max(pa.count, pb.count) {
            guard i < pa.count else { return -1 }
            guard i < pb.count else { return 1 }
            if let x = Int(pa[i]), let y = Int(pb[i]) { if x != y { return x < y ? -1 : 1 } }
            else if pa[i] != pb[i] { return pa[i] < pb[i] ? -1 : 1 }
        }
        return 0
    }

    func show() {
        if let w = window { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 420), styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Dynamic Island · Bản mới"
        w.contentView = NSHostingView(rootView: UpdateView(updater: self))
        w.isReleasedWhenClosed = false
        w.level = .floating
        w.center()
        window = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            self?.window = nil
        }
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func later() {
        if let v = found?.version { UserDefaults.standard.set(v, forKey: "skippedVersion") }
        window?.close()
    }

    /// Download, check, swap, reopen.
    func install() {
        guard let r = found, !installing else { return }
        installing = true
        status = "Đang tải và kiểm tra…"
        Task.detached {
            do {
                let (zipFile, _) = try await URLSession.shared.download(from: r.zip)
                let data = try Data(contentsOf: zipFile)
                if let shaURL = r.sha {
                    let (shaData, _) = try await URLSession.shared.data(from: shaURL)
                    let want = String(decoding: shaData, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let got = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    guard got == want else { throw UpdateError.checksum }
                }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("di-update-\(UUID().uuidString)")
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let zip = dir.appendingPathComponent("DynamicIsland-mac.zip")
                try data.write(to: zip)
                try Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, dir.path])
                let newApp = dir.appendingPathComponent("DynamicIsland.app")
                guard FileManager.default.fileExists(atPath: newApp.path) else { throw UpdateError.missing }
                let here = Bundle.main.bundlePath
                // A little script swaps the app once this one has quit, then opens it again
                let script = """
                sleep 1
                rm -rf "\(here).old"
                mv "\(here)" "\(here).old" && /usr/bin/ditto "\(newApp.path)" "\(here)" && rm -rf "\(here).old" || mv "\(here).old" "\(here)"
                /usr/bin/xattr -dr com.apple.quarantine "\(here)" 2>/dev/null
                open "\(here)"
                rm -rf "\(dir.path)"
                """
                let sh = dir.appendingPathComponent("swap.sh")
                try script.write(to: sh, atomically: true, encoding: .utf8)
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/bin/sh")
                p.arguments = [sh.path]
                try p.run()
                await MainActor.run { NSApp.terminate(nil) }
            } catch {
                await MainActor.run {
                    self.installing = false
                    let why = (error as? UpdateError)?.text ?? "Không tải được"
                    self.status = why + ". Thử lại sau, hoặc dùng lệnh cài."
                }
            }
        }
    }

    enum UpdateError: Error {
        case checksum, missing
        var text: String { self == .checksum ? "Mã SHA-256 không khớp, đã huỷ để an toàn" : "Gói tải về bị thiếu app" }
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 { throw UpdateError.missing }
    }
}

/// "Có bản mới vX": what changed, then Để sau / Cập nhật ngay (Windows: UpdateWindow).
struct UpdateView: View {
    @ObservedObject var updater: Updater

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Có bản mới v\(updater.found?.version ?? "")")
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(Color(hex: "#F2F2F2"))
            Text("Bạn đang dùng v\(Updater.current). Bản mới được kiểm tra mã SHA-256 trước khi cài, rồi app tự mở lại.")
                .font(.system(size: 12)).foregroundStyle(Color.white.opacity(0xA8 / 255.0))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 12)
            ScrollView {
                Text(Self.plain(updater.found?.notes ?? ""))
                    .font(.system(size: 12.5)).foregroundStyle(Color(hex: "#E0E0E4")).lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 260)
            .padding(EdgeInsets(top: 10, leading: 14, bottom: 12, trailing: 14))
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: "#242428")))
            if let s = updater.status {
                Text(s).font(.system(size: 12)).foregroundStyle(Color(hex: "#FFC05A")).padding(.top, 10)
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Để sau") { updater.later() }.disabled(updater.installing)
                Button("Cập nhật ngay") { updater.install() }
                    .keyboardShortcut(.defaultAction).disabled(updater.installing)
            }
            .padding(.top, 14)
        }
        .padding(EdgeInsets(top: 18, leading: 22, bottom: 18, trailing: 22))
        .frame(width: 500)
        .background(Color(hex: "#161619"))
        .preferredColorScheme(.dark)
    }

    /// Release notes are Markdown; shown as plain lines (headings and bullets kept readable).
    static func plain(_ md: String) -> String {
        md.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            var l = String(line)
            while l.hasPrefix("#") { l.removeFirst() }
            l = l.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
            if l.hasPrefix("- ") || l.hasPrefix("* ") { l = "•  " + l.dropFirst(2) }
            return l.trimmingCharacters(in: .whitespaces)
        }.joined(separator: "\n")
    }
}
