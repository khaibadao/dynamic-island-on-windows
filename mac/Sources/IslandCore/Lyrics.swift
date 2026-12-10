import Foundation

/// One line of lyrics (time in seconds).
public struct LyricLine: Equatable {
    public let time: Double
    public let text: String
    public init(_ time: Double, _ text: String) { self.time = time; self.text = text }
}

/// Lyrics for a song: time-synced (highlight as it plays) or plain text.
public struct Lyrics: Equatable {
    public let lines: [LyricLine]
    public let synced: Bool
    public let source: String
    public init(_ lines: [LyricLine], synced: Bool, source: String) { self.lines = lines; self.synced = synced; self.source = source }
    public static let none = Lyrics([], synced: false, source: "")
}

/// The parts of the Windows LyricsService that don't touch the network: cleaning YouTube titles
/// into title/artist guesses, reading .lrc, comparing names.
public enum LyricsText {
    static let noise = Rx.ci(#"[\(\[【][^\)\]】]*(official|mv|m/v|lyric|lyrics|audio|video|visuali[sz]er|music|live|karaoke|prod|remix|ver\.?|version|4k|hd|teaser)[^\)\]】]*[\)\]】]"#)
    static let feat = Rx.ci(#"\s+(\(|\[)?(ft\.?|feat\.?|featuring)\s+[^\)\]|\-]+(\)|\])?"#)
    static let junk = Rx.ci(#"\b(official\s+(music\s+)?video|official\s+mv|lyrics?\s+video|audio|mv)\b"#)

    static func tidy(_ s: String) -> String {
        Rx(#"\s{2,}"#).replace(junk.replace(noise.replace(s, ""), ""), " ").trim(" -|｜·\"“”")
    }

    static func split(_ s: String, _ pattern: String) -> [String] {
        let ms = Rx.ci(pattern).matches(s)
        var out: [String] = [], last = 0
        for m in ms { out.append(s.utf16Slice(last, m.index)); last = m.index + m.length }
        out.append(s.utf16Suffix(from: last))
        return out
    }

    /// Title / artist guesses, best first ("JACK - J97 | LƯU NIÊN | Album … (Official MV)" → several).
    public static func guesses(title: String, artist: String) -> [(String, String)] {
        var mainArtist = split(artist, #"\s*[/,&]\s*|\s+x\s+|\s+ft\.?\s+"#).first?.trimmingCharacters(in: .whitespaces) ?? ""
        if mainArtist.lowercased().hasSuffix(" - topic") { mainArtist = String(mainArtist.dropLast(8)) }
        var raw: [(String, String)] = []
        let clean = tidy(title)
        raw.append((clean, mainArtist))
        raw.append((tidy(feat.replace(clean, "")), mainArtist))
        let parts = split(clean, #"\s+[-–—]\s+"#).map(tidy).filter { !$0.isEmpty }
        if parts.count >= 2 {
            raw.append((tidy(feat.replace(parts[1], "")), parts[0]))
            raw.append((tidy(feat.replace(parts[0], "")), parts[1]))
        }
        let bars = clean.components(separatedBy: CharacterSet(charactersIn: "|｜")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map(tidy)
        if bars.count >= 2 {
            let who = split(bars[0], #"\s+[-–—]\s+"#).last ?? ""
            for b in bars.dropFirst() where !b.lowercased().hasPrefix("album") && !b.lowercased().hasPrefix("track") {
                raw.append((tidy(feat.replace(b, "")), mainArtist.isEmpty ? who : mainArtist))
            }
            raw.append((tidy(feat.replace(bars[0], "")), mainArtist))
        }
        var seen = Set<String>(), out: [(String, String)] = []
        for (t, a) in raw where !t.isEmpty && seen.insert((t + "|" + a).lowercased()).inserted { out.append((t, a)) }
        return out
    }

    static let credit = Rx.ci(#"^(作词|作曲|编曲|制作|混音|母带|演唱|词|曲|lyrics?|composer|arranger|producer)\s*[:：]"#)

    /// Parses "[mm:ss.xx] text" lines (a line may carry several time tags).
    public static func parseLrc(_ lrc: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in lrc.components(separatedBy: "\n") {
            let tags = Rx(#"\[(\d+):(\d+(?:[\.:]\d+)?)\]"#).matches(raw)
            if tags.isEmpty { continue }
            let text = Rx(#"\[[^\]]*\]"#).replace(raw, "").trimmingCharacters(in: .whitespacesAndNewlines)
            if credit.isMatch(text) { continue }
            for m in tags {
                let mins = Double(m.group(1) ?? "0") ?? 0
                let secs = Double((m.group(2) ?? "0").replacingOccurrences(of: ":", with: ".")) ?? 0
                lines.append(LyricLine(mins * 60 + secs, text.isEmpty ? "♪" : text))
            }
        }
        return lines.enumerated().sorted { $0.element.time != $1.element.time ? $0.element.time < $1.element.time : $0.offset < $1.offset }.map(\.element)
    }

    /// Lower case, no accents, letters and digits only ("Lưu Niên" → "luunien").
    public static func normalize(_ s: String) -> String {
        let folded = s.lowercased().folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US")).replacingOccurrences(of: "đ", with: "d")
        return String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }
}
