import Foundation
import IslandCore

/// Finds lyrics for the playing song: LRCLIB (lrclib.net) synced lyrics first, then NetEase Cloud
/// Music (more Vietnamese songs; unofficial, can be switched off), then LRCLIB's plain lyrics.
/// YouTube titles are cleaned into several guesses first. Only title, artist and length are sent.
/// Port of the Windows LyricsService.
enum LyricsService {
    private static var cache: [String: Lyrics] = [:]
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 8
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh) DynamicIsland/0.2", "Referer": "https://music.163.com/"]
        return URLSession(configuration: c)
    }()

    static func find(title: String, artist: String, duration: Double) async -> Lyrics {
        let key = "\(title)|\(artist)|\(Int(duration))"
        if let c = cache[key] { return c }
        let guesses = LyricsText.guesses(title: title, artist: artist)
        var plain: String?
        var result = Lyrics.none
        for (t, a) in guesses {
            let (s, p) = await lrclib(t, a, duration)
            if plain == nil { plain = p }
            if let s { result = Lyrics(LyricsText.parseLrc(s), synced: true, source: "LRCLIB"); break }
        }
        if result.lines.isEmpty && Store.shared.s.netEaseLyrics {
            for (t, a) in guesses.prefix(4) {
                guard let lrc = await netEase(t, a, duration) else { continue }
                let lines = LyricsText.parseLrc(lrc)
                if lines.count >= 4 { result = Lyrics(lines, synced: true, source: "NetEase"); break }
            }
        }
        if result.lines.isEmpty, let plain, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            result = Lyrics(plain.components(separatedBy: "\n").map { LyricLine(0, $0.trimmingCharacters(in: .whitespaces)) }, synced: false, source: "LRCLIB")
        }
        cache[key] = result
        return result
    }

    private static func get(_ url: String) async -> Any? {
        guard let u = URL(string: url), let (data, resp) = try? await session.data(from: u),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    private static func q(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }

    private static func str(_ o: Any?, _ k: String) -> String? {
        guard let d = o as? [String: Any], let s = d[k] as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return s
    }

    private static func diff(_ o: Any?, _ k: String, _ duration: Double, _ unit: Double) -> Double {
        if duration <= 0 { return 0 }
        guard let d = o as? [String: Any], let n = d[k] as? NSNumber else { return 99 }
        return abs(n.doubleValue / unit - duration)
    }

    private static func lrclib(_ title: String, _ artist: String, _ duration: Double) async -> (String?, String?) {
        var plain: String?
        if !artist.isEmpty {
            let url = "https://lrclib.net/api/get?track_name=\(q(title))&artist_name=\(q(artist))" + (duration > 0 ? "&duration=\(Int(duration))" : "")
            if let o = await get(url) {
                plain = str(o, "plainLyrics")
                if let s = str(o, "syncedLyrics") { return (s, plain) }
            }
        }
        let search = "https://lrclib.net/api/search?track_name=\(q(title))" + (artist.isEmpty ? "" : "&artist_name=\(q(artist))")
        for url in [search, "https://lrclib.net/api/search?q=\(q((title + " " + artist).trimmingCharacters(in: .whitespaces)))"] {
            guard let arr = await get(url) as? [Any] else { continue }
            let items = arr.map { ($0, diff($0, "duration", duration, 1)) }.filter { $0.1 <= 10 }.sorted { $0.1 < $1.1 }.map(\.0)
            if plain == nil { plain = items.lazy.compactMap { str($0, "plainLyrics") }.first }
            if let s = items.lazy.compactMap({ str($0, "syncedLyrics") }).first { return (s, plain) }
        }
        return (nil, plain)
    }

    private static func netEase(_ title: String, _ artist: String, _ duration: Double) async -> String? {
        let s = q((title + " " + artist).trimmingCharacters(in: .whitespaces))
        guard let o = await get("https://music.163.com/api/search/get/web?s=\(s)&type=1&offset=0&limit=10") as? [String: Any],
              let r = o["result"] as? [String: Any], let songs = r["songs"] as? [[String: Any]] else { return nil }
        let want = LyricsText.normalize(title)
        let best = songs.compactMap { s -> (Int64, Double)? in
            guard let id = (s["id"] as? NSNumber)?.int64Value, id != 0 else { return nil }
            let name = LyricsText.normalize(s["name"] as? String ?? "")
            let d = diff(s, "duration", duration, 1000)
            guard d <= 10, name.contains(want) || want.contains(name) else { return nil }
            return (id, d)
        }.min { $0.1 < $1.1 }
        guard let id = best?.0, let l = await get("https://music.163.com/api/song/lyric?id=\(id)&lv=-1&kv=-1&tv=-1") as? [String: Any] else { return nil }
        return str(l["lrc"], "lyric")
    }
}
