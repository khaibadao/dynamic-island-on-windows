import AppKit

struct Track: Equatable {
    var title: String
    var artist: String
    var artworkURL: URL?
    var playing: Bool
    var position: Double
    var duration: Double
    var app: String          // "Spotify" or "Music"
    var appName: String { app == "Music" ? "Apple Music" : app }
}

/// What's playing in Spotify or Apple Music, read with AppleScript (macOS asks once for
/// permission). Only asks an app that is already open, so it never starts one.
final class MusicService: ObservableObject {
    @Published var track: Track? { didSet { if oldValue?.artworkURL != track?.artworkURL { loadArtwork() } } }
    /// The album art, and the two colours taken from it for the panel's wash.
    @Published var artwork: NSImage?
    @Published var palette: Palette = .none
    var onTrackChange: ((Track) -> Void)?

    private var timer: Timer?
    private let queue = DispatchQueue(label: "music.applescript")
    private var busy = false

    func start() {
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

    // ── Controls ──
    func playPause() { send("playpause") }
    func next() { send("next track") }
    func previous() { send("previous track") }

    private func send(_ command: String) {
        guard let app = track?.app else { return }
        queue.async { [weak self] in
            var error: NSDictionary?
            NSAppleScript(source: "tell application \"\(app)\" to \(command)")?.executeAndReturnError(&error)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self?.poll() }
        }
    }
}
