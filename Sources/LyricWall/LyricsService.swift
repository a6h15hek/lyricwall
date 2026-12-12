import Foundation

struct SongQuery {
    let videoTitle: String
    let title: String
    let artist: String
    let channel: String
    let duration: Double
    let isMusic: Bool
    let cacheKey: String
}

struct LyricsResult: Codable {
    var synced: String?
    var plain: String?
    var track: String?
    var artist: String?
    var instrumental: Bool
    var notFound: Bool
    var fetchedAt: Date

    static func missing(instrumental: Bool) -> LyricsResult {
        LyricsResult(synced: nil, plain: nil, track: nil, artist: nil,
                     instrumental: instrumental, notFound: true, fetchedAt: Date())
    }
}

/// A record from https://lrclib.net (free, no API key).
struct LrcRecord: Decodable {
    let id: Int?
    let trackName: String?
    let artistName: String?
    let albumName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?

    /// Some LRCLIB uploads put plain text in the synced field; only real [mm:ss] timestamps count.
    var hasSynced: Bool {
        guard let s = syncedLyrics else { return false }
        return s.range(of: #"\[\d{1,3}:\d{1,2}([.:]\d{1,3})?\]"#, options: .regularExpression) != nil
    }
    var hasPlain: Bool { !(plainLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// Turns messy YouTube titles into something a lyrics search understands.
enum TitleCleaner {
    /// "Full Video: Raanjhan …" -> "Raanjhan …"
    static func stripPrefix(_ s: String) -> String {
        s.replacingOccurrences(
            of: #"(?i)^\s*(official\s+)?(full\s+)?(music\s+)?(video|song|audio|lyrical|lyric\s+video|lyrics)\s*[:：\-–—]\s*"#,
            with: "", options: .regularExpression)
    }

    static func clean(_ s: String) -> String {
        var t = stripPrefix(s)
        // (Official Video), [4K], 【MV】, 「…」
        t = t.replacingOccurrences(of: #"[\(\[【「][^\)\]】」]*[\)\]】」]"#, with: " ", options: .regularExpression)
        // "Song | Movie | Actor" -> "Song"
        if let r = t.range(of: #"\s*[|｜]\s*|\s+//\s+"#, options: .regularExpression) {
            t = String(t[..<r.lowerBound])
        }
        // feat. / ft. part (stops at a dash so "A ft. B - Song" keeps "Song")
        t = t.replacingOccurrences(of: #"(?i)\s+(ft\.?|feat\.?|featuring)\s+[^\-–—]*"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(
            of: #"(?i)\b(official\s+)?(music\s+video|lyric(al)?\s+video|lyrics|video\s+song|full\s+video|full\s+song|audio\s+song|official\s+video|official\s+audio|visuali[sz]er|4k|hd)\b"#,
            with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"["“”]"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: CharacterSet(charactersIn: " -–—:,.").union(.whitespacesAndNewlines))
    }

    /// Removes brackets and filler words but keeps every part of the title.
    static func stripNoise(_ s: String) -> String {
        var t = stripPrefix(s)
        t = t.replacingOccurrences(of: #"[\(\[【「][^\)\]】」]*[\)\]】」]"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(
            of: #"(?i)\b(official\s+)?(music\s+video|lyric(al)?\s+video|lyrics|video\s+song|full\s+video|full\s+song|audio\s+song|official\s+video|official\s+audio|visuali[sz]er|4k|hd)\b"#,
            with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"["“”]"#, with: "", options: .regularExpression)
        return t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    /// "Ishq I Amir Ameer | Faheem Abdullah | Rauhan Malik I Love Song 2024"
    ///   -> ["Ishq", "Amir Ameer", "Faheem Abdullah", "Rauhan Malik"]
    /// Many uploads separate parts with " | ", a capital " I ", " x " or " - "; the first part is usually the song.
    static func segments(_ s: String) -> [String] {
        let sep = "\u{1F}"
        let marked = stripNoise(s).replacingOccurrences(
            of: #"\s+([|｜/]|I|x|X|×|[-–—])\s+|,\s*"#, with: sep, options: .regularExpression)
        return marked.components(separatedBy: sep)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " -–—:.").union(.whitespacesAndNewlines)) }
            .filter { seg in
                guard !seg.isEmpty, seg.count <= 60 else { return false }
                return seg.range(of: #"(?i)\b(song|songs|19\d\d|20\d\d|new|latest|hindi|punjabi|movie|film|feat|ft)\b"#,
                                 options: .regularExpression) == nil
            }
    }

    static func cleanChannel(_ s: String) -> String {
        var t = s
        t = t.replacingOccurrences(of: #"(?i)\s*-\s*topic$"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?i)vevo$"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?i)\s+official$"#, with: "", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "Artist - Title" -> (Artist, Title)
    static func split(_ s: String) -> (String, String)? {
        guard let r = s.range(of: #"\s+[-–—]\s+"#, options: .regularExpression) else { return nil }
        let a = String(s[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
        let b = String(s[r.upperBound...]).trimmingCharacters(in: .whitespaces)
        guard !a.isEmpty, !b.isEmpty else { return nil }
        return (a, b)
    }

    static func norm(_ s: String) -> String {
        let folded = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        var out = ""
        for scalar in folded.unicodeScalars {
            out.unicodeScalars.append(CharacterSet.alphanumerics.contains(scalar) ? scalar : " ")
        }
        return out.split(separator: " ").joined(separator: " ")
    }
}

actor LyricsService {
    private var cache: [String: LyricsResult]
    private let cacheURL: URL
    private let userAgent = "LyricWall/1.0 (https://github.com/a6h15hek/lyricwall)"

    init() {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/LyricWall", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("lyrics-cache-v3.json")
        var loaded: [String: LyricsResult] = [:]
        if let data = try? Data(contentsOf: url),
           let c = try? JSONDecoder().decode([String: LyricsResult].self, from: data) {
            loaded = c
        }
        cacheURL = url
        cache = loaded
    }

    func forget(_ key: String) {
        cache.removeValue(forKey: key)
        save()
    }

    func find(_ q: SongQuery) async -> LyricsResult {
        if let c = cache[q.cacheKey] {
            // Found lyrics are kept; "not found" is retried after 20 minutes.
            if !c.notFound || Date().timeIntervalSince(c.fetchedAt) < 20 * 60 { return c }
        }

        var pool: [LrcRecord] = []
        var seen = Set<Int>()
        func add(_ recs: [LrcRecord]?) {
            for r in recs ?? [] {
                let id = r.id ?? Int.random(in: Int.min..<0)
                if seen.insert(id).inserted { pool.append(r) }
            }
        }

        for c in Self.candidates(q) {
            if Task.isCancelled { return .missing(instrumental: false) }
            let recs = await search(["track_name": c.1, "artist_name": c.0])
            add(recs)
            if let b = Self.best(pool, q), b.score < 12 { return remember(b.record, q) }
        }
        for text in Self.freeQueries(q) {
            if Task.isCancelled { return .missing(instrumental: false) }
            let recs = await search(["q": text])
            add(recs)
            if let b = Self.best(pool, q), b.score < 12 { return remember(b.record, q) }
        }
        if let b = Self.best(pool, q), b.score < 55 { return remember(b.record, q) }

        if Task.isCancelled { return .missing(instrumental: false) }
        let instrumental = pool.contains { ($0.instrumental ?? false) }
        let none = LyricsResult.missing(instrumental: instrumental)
        NSLog("LyricWall: no lyrics for \(q.videoTitle) (\(pool.count) candidates seen)")
        store(none, q.cacheKey)
        return none
    }

    // MARK: - search plan

    static func candidates(_ q: SongQuery) -> [(String, String)] {
        var out: [(String, String)] = []
        func add(_ artist: String, _ track: String) {
            let a = artist.trimmingCharacters(in: .whitespaces)
            let t = track.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty else { return }
            if !out.contains(where: { $0.0 == a && $0.1 == t }) { out.append((a, t)) }
        }
        let channel = TitleCleaner.cleanChannel(q.channel)
        let artist = TitleCleaner.cleanChannel(q.artist)
        if q.isMusic || q.channel.lowercased().hasSuffix(" - topic") {
            add(artist.isEmpty ? channel : artist, TitleCleaner.clean(q.title))
        }
        let cleaned = TitleCleaner.clean(q.videoTitle.isEmpty ? q.title : q.videoTitle)
        if let p = TitleCleaner.split(cleaned) {
            add(p.0, p.1)
            add(p.1, p.0)
        }
        let segs = TitleCleaner.segments(q.videoTitle.isEmpty ? q.title : q.videoTitle)
        if segs.count >= 2 {
            for other in segs.dropFirst().prefix(3) { add(other, segs[0]) }
        }
        if !channel.isEmpty { add(channel, cleaned) }
        return Array(out.prefix(6))
    }

    static func freeQueries(_ q: SongQuery) -> [String] {
        let cleaned = TitleCleaner.clean(q.videoTitle.isEmpty ? q.title : q.videoTitle)
        var qs: [String] = []
        if !cleaned.isEmpty { qs.append(cleaned) }
        let channel = TitleCleaner.cleanChannel(q.channel)
        let segs = TitleCleaner.segments(q.videoTitle.isEmpty ? q.title : q.videoTitle)
        if segs.count >= 2 {
            for other in segs.dropFirst().prefix(2) { qs.append(segs[0] + " " + other) }
        }
        if TitleCleaner.split(cleaned) == nil, !channel.isEmpty, !cleaned.isEmpty {
            qs.append(cleaned + " " + channel)
        }
        if let first = segs.first { qs.append(first) }
        var seen = Set<String>()
        return qs.filter { seen.insert($0.lowercased()).inserted }
    }

    static func score(_ r: LrcRecord, _ q: SongQuery) -> Double? {
        if !r.hasSynced && !r.hasPlain { return nil }
        var s = 0.0
        if !r.hasSynced { s += 25 }
        if q.duration > 0, let d = r.duration, d > 0 {
            s += min(abs(d - q.duration), 60)
        } else {
            s += 10
        }
        let hay = " " + TitleCleaner.norm([q.videoTitle, q.title, q.artist, q.channel].joined(separator: " ")) + " "
        let track = TitleCleaner.norm(r.trackName ?? "")
        if !track.isEmpty && hay.contains(" " + track + " ") { s -= 5 } else { s += 20 }
        let artist = TitleCleaner.norm(r.artistName ?? "")
        if let first = artist.split(separator: " ").first, hay.contains(" " + first + " ") { s -= 3 } else { s += 8 }
        return s
    }

    static func best(_ pool: [LrcRecord], _ q: SongQuery) -> (record: LrcRecord, score: Double)? {
        var out: (record: LrcRecord, score: Double)?
        for r in pool {
            if let s = score(r, q), s < (out?.score ?? .infinity) { out = (r, s) }
        }
        return out
    }

    // MARK: - network + cache

    private func search(_ params: [String: String]) async -> [LrcRecord]? {
        guard var comps = URLComponents(string: "https://lrclib.net/api/search") else { return nil }
        comps.queryItems = params.filter { !$0.value.isEmpty }.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = comps.url else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else {
                NSLog("LyricWall: lrclib \(params) -> HTTP \(code)")
                return nil
            }
            let recs = try JSONDecoder().decode([LrcRecord].self, from: data)
            NSLog("LyricWall: lrclib \(params) -> \(recs.count) results")
            return recs
        } catch {
            NSLog("LyricWall: lrclib search failed: \(error.localizedDescription)")
            return nil
        }
    }

    private func remember(_ r: LrcRecord, _ q: SongQuery) -> LyricsResult {
        NSLog("LyricWall: picked \(r.trackName ?? "?") by \(r.artistName ?? "?") (\(Int(r.duration ?? 0)) s, synced: \(r.hasSynced))")
        let res = LyricsResult(
            synced: r.hasSynced ? r.syncedLyrics : nil,
            plain: r.hasPlain ? r.plainLyrics : nil,
            track: r.trackName, artist: r.artistName,
            instrumental: false, notFound: false, fetchedAt: Date())
        store(res, q.cacheKey)
        return res
    }

    private func store(_ r: LyricsResult, _ key: String) {
        cache[key] = r
        if cache.count > 800 {
            let oldest = cache.sorted { $0.value.fetchedAt < $1.value.fetchedAt }.prefix(200)
            for (k, _) in oldest { cache.removeValue(forKey: k) }
        }
        save()
    }

    private func save() {
        let enc = JSONEncoder()
        if let data = try? enc.encode(cache) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }
}
