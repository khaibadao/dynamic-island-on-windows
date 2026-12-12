import AppKit

struct Track: Equatable {
    var title: String
    var artist: String
    var artworkURL: URL?
    var playing: Bool
    var position: Double
    var duration: Double
    var app: String          // the playing app's name ("Microsoft Edge", "Spotify", "Music"…)
    var appName: String { app == "Music" ? "Apple Music" : app }
}

/// What's playing, in any app: Edge, Chrome, Safari, YouTube, Spotify, Apple Music…
///
/// Since macOS 15.4 only Apple's own programs may read the system's "now playing" (the
/// MediaRemote framework). So, like other notch apps, we ask one of them — /usr/bin/perl —
/// to load a small helper (mediaremote-adapter, BSD licence, bundled in the app) that
/// reads it and prints every change as a line of JSON. If that ever stops working (a
/// future macOS), we fall back to asking Spotify and Apple Music directly with AppleScript.
final class MusicService: ObservableObject {
    @Published var track: Track? {
        didSet { if !viaAdapter, oldValue?.artworkURL != track?.artworkURL { loadArtwork() } }
    }
    /// The album art, and the two colours taken from it for the panel's wash.
    @Published var artwork: NSImage?
    @Published var palette: Palette = .none
    var onTrackChange: ((Track) -> Void)?

    // ── The adapter ──
    private struct Adapter { let script: String, framework: String }
    private static let adapter: Adapter? = {
        guard let script = Bundle.main.url(forResource: "mediaremote-adapter", withExtension: "pl")?.path,
              let fw = Bundle.main.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework").path,
              FileManager.default.fileExists(atPath: fw) else { return nil }
        return Adapter(script: script, framework: fw)
    }()
    private var viaAdapter = false
    private var stream: Process?
    private var buffer = Data()
    private var state: [String: Any] = [:]          // the full now-playing info, kept up to date from diffs
    private var lastArtwork: Data?
    private var elapsedAt: (elapsed: Double, at: Date) = (0, Date())
    private var failures = 0
    private var startedAt = Date()

    // ── AppleScript fallback ──
    private var timer: Timer?
    private let queue = DispatchQueue(label: "music.applescript")
    private var busy = false

    /// Music: On / Off from the menu (Windows: the tray's "Music: On"). Off stops listening entirely.
    private(set) var running = false
    func setEnabled(_ on: Bool) {
        if on == running { return }
        if on { start() } else {
            running = false
            timer?.invalidate(); timer = nil
            stream?.terminate()
            track = nil; artwork = nil; palette = .none
        }
    }

    func start() {
        guard Store.shared.s.musicEnabled else { return }
        running = true
        if Self.adapter != nil {
            viaAdapter = true
            startStream()
            // the song's time moves on its own between updates
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.tickPosition() }
        } else {
            startAppleScript()
        }
    }

    private func startStream() {
        guard let a = Self.adapter else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [a.script, a.framework, "stream", "--micros", "--debounce=80"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        buffer.removeAll()
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let chunk = h.availableData
            guard !chunk.isEmpty else { return }
            DispatchQueue.main.async { self?.receive(chunk) }
        }
        p.terminationHandler = { [weak self] _ in
            out.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async { self?.streamEnded() }
        }
        do {
            startedAt = Date()
            try p.run()
            stream = p
        } catch {
            streamEnded()
        }
    }

    private func streamEnded() {
        stream = nil
        guard running else { return }
        // ended within seconds, three times in a row → this macOS doesn't allow it; use AppleScript
        failures = Date().timeIntervalSince(startedAt) < 5 ? failures + 1 : 0
        if failures >= 3 {
            viaAdapter = false
            timer?.invalidate()
            startAppleScript()
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in if self?.running == true { self?.startStream() } }
    }

    func stop() {
        stream?.terminate()
    }

    private func receive(_ chunk: Data) {
        guard running else { return }
        buffer.append(chunk)
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer.removeSubrange(buffer.startIndex...nl)
            guard !line.isEmpty,
                  let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let payload = obj["payload"] as? [String: Any] else { continue }
            if (obj["diff"] as? Bool) == true {
                for (k, v) in payload {
                    if v is NSNull { state.removeValue(forKey: k) } else { state[k] = v }
                }
            } else {
                state = payload
            }
            apply()
        }
    }

    private func apply() {
        guard let title = state["title"] as? String, !title.isEmpty else {
            if track != nil { track = nil; artwork = nil; palette = .none; lastArtwork = nil }
            return
        }
        let num = { (k: String) -> Double? in (self.state[k] as? NSNumber)?.doubleValue }
        let playing = (state["playing"] as? Bool) ?? ((num("playbackRate") ?? 0) > 0)
        let duration = (num("durationMicros") ?? 0) / 1_000_000
        let elapsed = (num("elapsedTimeMicros") ?? 0) / 1_000_000
        let stamp = num("timestampEpochMicros").map { Date(timeIntervalSince1970: $0 / 1_000_000) } ?? Date()
        elapsedAt = (elapsed, stamp)
        let bundle = (state["parentApplicationBundleIdentifier"] as? String) ?? (state["bundleIdentifier"] as? String) ?? ""

        let new = Track(title: Self.tidy(title), artist: (state["artist"] as? String) ?? (state["album"] as? String) ?? "",
                        artworkURL: nil, playing: playing, position: position(playing: playing, duration: duration),
                        duration: duration, app: Self.appName(bundle))
        let old = track
        if old != new { track = new }
        if new.playing, old?.title != new.title || old?.artist != new.artist { onTrackChange?(new) }

        // artwork arrives as base64, often a moment after the title
        if let b64 = state["artworkData"] as? String, let data = Data(base64Encoded: b64) {
            if data != lastArtwork, let img = NSImage(data: data) {
                lastArtwork = data
                artwork = img
                let p = Palette.from(img)
                palette = p
            }
        } else if old?.title != new.title {
            lastArtwork = nil
            artwork = nil
            palette = .none
        }
    }

    private func position(playing: Bool, duration: Double) -> Double {
        let p = elapsedAt.elapsed + (playing ? Date().timeIntervalSince(elapsedAt.at) : 0)
        return duration > 0 ? min(max(0, p), duration) : max(0, p)
    }

    private func tickPosition() {
        guard viaAdapter, var t = track, t.playing else { return }
        t.position = position(playing: true, duration: t.duration)
        track = t
    }

    /// "com.microsoft.edgemac" → "Microsoft Edge"
    private static var names: [String: String] = [:]
    private static func appName(_ bundle: String) -> String {
        if let n = names[bundle] { return n }
        var name = bundle
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
            name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        } else if let last = bundle.split(separator: ".").last {
            name = last.prefix(1).uppercased() + last.dropFirst()
        }
        names[bundle] = name
        return name
    }

    private func adapterRun(_ args: [String]) {
        guard let a = Self.adapter else { return }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [a.script, a.framework] + args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try? p.run()
    }

    // ── Controls ──
    func playPause() {
        if viaAdapter {
            adapterRun(["send", "2"])
            if var t = track { t.playing.toggle(); elapsedAt = (t.position, Date()); track = t }   // feels instant
        } else { send("playpause") }
    }
    func next() { viaAdapter ? adapterRun(["send", "4"]) : send("next track") }
    func previous() { viaAdapter ? adapterRun(["send", "5"]) : send("previous track") }

    /// Jump to a point in the song (0…1 of its length).
    func seek(to fraction: Double) {
        guard let t = track, t.duration > 0 else { return }
        seek(toSeconds: t.duration * min(1, max(0, fraction)))
    }

    func seek(toSeconds s: Double) {
        guard var t = track else { return }
        let seconds = t.duration > 0 ? min(t.duration, max(0, s)) : max(0, s)
        if viaAdapter {
            adapterRun(["seek", String(Int(seconds * 1_000_000))])
        } else {
            let app = t.app
            queue.async {
                var error: NSDictionary?
                NSAppleScript(source: "tell application \"\(app)\" to set player position to \(Int(seconds))")?.executeAndReturnError(&error)
            }
        }
        elapsedAt = (seconds, Date())
        t.position = seconds
        track = t
    }

    // ── AppleScript (Spotify / Apple Music only) ──
    private func startAppleScript() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }

    private static func isRunning(_ bundle: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty
    }

    private func poll() {
        if busy { return }
        let spotify = Self.isRunning("com.spotify.client")
        let music = Self.isRunning("com.apple.Music")
        if !spotify && !music {
            if track != nil { DispatchQueue.main.async { self.track = nil } }
            return
        }
        busy = true
        queue.async { [weak self] in
            var found: Track?
            if spotify { found = Self.read(app: "Spotify") }
            if (found == nil || found?.playing == false), music, let m = Self.read(app: "Music"), m.playing || found == nil { found = m }
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                let old = self.track
                if old != found { self.track = found }
                if let t = found, t.playing, old?.title != t.title { self.onTrackChange?(t) }
            }
        }
    }

    private static func read(app: String) -> Track? {
        let artwork = app == "Spotify" ? "(artwork url of t)" : "\"\""
        let duration = app == "Spotify" ? "((duration of t) / 1000)" : "(duration of t)"
        let source = """
        tell application "\(app)"
            if player state is stopped then return ""
            set t to current track
            set s to "0"
            if player state is playing then set s to "1"
            return s & "\u{1F}" & (name of t) & "\u{1F}" & (artist of t) & "\u{1F}" & \(artwork) & "\u{1F}" & (player position as string) & "\u{1F}" & (\(duration) as string)
        end tell
        """
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source),
              let out = script.executeAndReturnError(&error).stringValue, !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\u{1F}")
        guard parts.count >= 6 else { return nil }
        func num(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        return Track(title: parts[1], artist: parts[2], artworkURL: URL(string: parts[3]),
                     playing: parts[0] == "1", position: num(parts[4]), duration: num(parts[5]), app: app)
    }

    private func loadArtwork() {
        guard let url = track?.artworkURL else { artwork = nil; palette = .none; return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data, let img = NSImage(data: data) else { return }
            let colours = Palette.from(img)
            DispatchQueue.main.async {
                guard self?.track?.artworkURL == url else { return }
                self?.artwork = img
                self?.palette = colours
            }
        }.resume()
    }

    private func send(_ command: String) {
        guard let app = track?.app else { return }
        queue.async { [weak self] in
            var error: NSDictionary?
            NSAppleScript(source: "tell application \"\(app)\" to \(command)")?.executeAndReturnError(&error)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self?.poll() }
        }
    }

    /// A web page's title without the site's name and unread count:
    /// "(3) Rhythm - Xưởng làm nhạc | Messenger" → "Rhythm - Xưởng làm nhạc".
    static func tidy(_ title: String) -> String {
        var t = title.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("("), let close = t.firstIndex(of: ")"), t[t.index(after: t.startIndex)..<close].allSatisfy(\.isNumber) {
            t = String(t[t.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        }
        let sites = ["Messenger", "Facebook", "Discord", "YouTube", "YouTube Music", "Instagram", "TikTok", "Zalo", "SoundCloud", "Spotify", "Zing MP3", "NhacCuaTui"]
        for sep in [" | ", " - ", " – ", " · "] {
            for site in sites where t.hasSuffix(sep + site) {
                t = String(t.dropLast(sep.count + site.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return t.isEmpty ? title : t
    }
}
