import Foundation

struct Word { var text: String; var start: Double; var duration: Double; var latin: String? = nil }
struct Line { var words: [Word]; var estimated = false }

enum Lyrics {
    // MARK: lyricsfile (LRCLIB's YAML with word timings)

    static func unquote(_ raw: String) -> String {
        if raw.count >= 2, raw.hasPrefix("'"), raw.hasSuffix("'") {
            return String(raw.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        // A YAML double-quoted scalar on one line is close enough to a JSON string.
        if raw.hasPrefix("\""), let s = try? JSONDecoder().decode(String.self, from: Data(raw.utf8)) { return s }
        return raw
    }

    static func parseLyricsfile(_ file: String) -> [Line] {
        var lines: [(end: Double?, words: [(String, Double, Double?)])] = []
        var inLines = false, pending: String?
        for row in file.components(separatedBy: .newlines) {
            if row == "lines:" { inLines = true; continue }
            if !inLines { continue }
            if let first = row.first, first != " ", first != "-" { break }  // next top-level key
            if row.hasPrefix("- ") {
                lines.append((nil, [])); pending = nil
            } else if row.hasPrefix("  - text: ") {
                pending = unquote(String(row.dropFirst(10)))
            } else if row.hasPrefix("    start_ms: "), let text = pending, let ms = Double(row.dropFirst(14)) {
                if !lines.isEmpty { lines[lines.count - 1].words.append((text, ms / 1000, nil)) }
                pending = nil
            } else if row.hasPrefix("    end_ms: "), let ms = Double(row.dropFirst(12)), let n = lines.last?.words.count, n > 0 {
                lines[lines.count - 1].words[n - 1].2 = ms / 1000
            } else if row.hasPrefix("  end_ms: "), !lines.isEmpty {
                lines[lines.count - 1].end = Double(row.dropFirst(10)).map { $0 / 1000 }
            }
        }
        let starts = lines.compactMap { $0.words.first?.1 }
        var result: [Line] = []
        for line in lines where !line.words.isEmpty {
            let nextLine = starts.first { $0 > line.words[0].1 }
            let end = line.end ?? nextLine ?? line.words.last!.1 + 1
            let words = line.words.enumerated().compactMap { i, w -> Word? in
                let text = w.0.trimmingCharacters(in: .whitespaces)
                let next = i + 1 < line.words.count ? line.words[i + 1].1 : end
                let stop = min(w.2 ?? next, next)  // a breath before the next word is not part of this one
                return text.isEmpty ? nil : Word(text: text, start: w.1, duration: max(0.05, stop - w.1))
            }
            if !words.isEmpty { result.append(Line(words: words)) }
        }
        return result
    }

    // MARK: LRC (line timings only, so word timings are estimated)

    static func syllables(_ word: String) -> Int {
        let latin = word.lowercased().unicodeScalars.contains { ("a"..."z").contains($0) }
        if !latin { return max(1, word.count) }  // Indic scripts: one grapheme is about one syllable
        let groups = word.lowercased().split { !"aeiouy".contains($0) }.count
        return max(1, groups)
    }

    /// Chinese, Japanese and Thai are written without spaces, so a whole line would be one huge "word".
    static func split(_ text: String) -> [String] {
        text.split(separator: " ").map(String.init).flatMap { token -> [String] in
            let unspaced = token.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) || (0x0E00...0x0E7F).contains($0.value) }
            guard unspaced else { return [token] }
            var parts: [String] = []
            token.enumerateSubstrings(in: token.startIndex..., options: .byWords) { part, _, _, _ in
                if let part { parts.append(part) }
            }
            return parts.isEmpty ? [token] : parts
        }
    }

    static func parseLRC(_ lrc: String) -> [Line] {
        let stamped: [(Double, String)] = lrc.components(separatedBy: .newlines).flatMap { row -> [(Double, String)] in
            var rest = Substring(row), times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {  // a chorus can carry several stamps
                let t = rest[rest.index(after: rest.startIndex)..<close].split(separator: ":")
                guard t.count == 2, let m = Double(t[0]), let s = Double(t[1]) else { break }
                times.append(m * 60 + s)
                rest = rest[rest.index(after: close)...]
            }
            return times.map { ($0, String(rest)) }
        }.sorted { $0.0 < $1.0 }
        return stamped.enumerated().compactMap { i, entry in
            let words = split(entry.1)
            if words.isEmpty { return nil }  // an empty stamp only marks where the previous line ends
            var counts = words.map { Double(syllables($0)) }
            counts[counts.count - 1] += 1  // singers usually hold the last word
            let total = counts.reduce(0, +)
            let gap = i + 1 < stamped.count ? stamped[i + 1].0 - entry.0 : .infinity
            // Fill most of the gap so words do not run ahead of slow singing, capped for instrumental breaks.
            let length = min(gap * 0.95, total * 0.8 + 1)
            var at = entry.0
            return Line(words: zip(words, counts).map { text, n in
                let d = length * n / total
                defer { at += d }
                return Word(text: text, start: at, duration: d)
            }, estimated: true)
        }
    }

    // MARK: LRCLIB

    private struct Hit: Decodable {
        var id: Int?
        var trackName, artistName, albumName: String?
        var duration: Double?
        var syncedLyrics: String?
        var lyricsfile: String?
    }

    /// One recording's timed lyrics.
    struct Choice {
        var id: Int
        var label: String
        var raw: String  // lyricsfile or LRC, whichever parses
        var worded: Bool  // has real word timings
        var off: Double  // seconds longer or shorter than the song playing
    }

    static func lines(_ raw: String) -> [Line] {
        let worded = parseLyricsfile(raw)
        return worded.isEmpty ? parseLRC(raw) : worded
    }

    /// Line timings only, which is all the common .lrc format holds.
    static func lrc(_ lines: [Line]) -> String {
        lines.map { line in
            let start = Int((line.words[0].start * 100).rounded())
            return String(format: "[%02d:%02d.%02d] ", start / 6000, start / 100 % 60, start % 100)
                + line.words.map(\.text).joined(separator: " ")
        }.joined(separator: "\n") + "\n"
    }

    static func searchURL(track: String, artist: String) -> URL {
        var url = URLComponents(string: "https://lrclib.net/api/search")!
        url.queryItems = [.init(name: "track_name", value: track), .init(name: "artist_name", value: artist)]
        // The server reads a bare "+" as a space.
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return url.url!
    }

    /// Every hit with timed lyrics, closest in length first.
    private static func choices(_ data: Data, duration: Double) throws -> [Choice] {
        try JSONDecoder().decode([Hit].self, from: data).compactMap { hit -> Choice? in
            let file = hit.lyricsfile ?? "", worded = !parseLyricsfile(file).isEmpty
            let raw = worded ? file : hit.syncedLyrics ?? ""
            guard worded || !parseLRC(raw).isEmpty else { return nil }
            let length = hit.duration.map { String(format: "%d:%02d", Int($0) / 60, Int($0) % 60) }
            let name = [hit.trackName, hit.artistName].compactMap { $0 }.joined(separator: " – ")
            let label = [String(name.prefix(48)), hit.albumName.map { String($0.prefix(28)) }, length, worded ? "word timed" : nil]
                .compactMap { $0 }.joined(separator: " · ")
            return Choice(id: hit.id ?? 0, label: label, raw: raw, worded: worded,
                          off: hit.duration.map { abs($0 - duration) } ?? .infinity)
        }.sorted { $0.off < $1.off }
    }

    /// Only same-length recordings are picked automatically, otherwise the timings drift.
    private static func best(_ choices: [Choice]) -> Choice? {
        let same = choices.filter { $0.off <= 2 }
        return same.first(where: \.worded) ?? same.first
    }

    /// No `best` means "no timed lyrics"; a throw means the request failed and is worth retrying.
    static func search(track: String, artist: String, duration: Double) async throws -> (best: Choice?, all: [Choice]) {
        // Players add suffixes such as " - Remastered 2009" or " (feat. X)" that the database often lacks.
        var names = [track]
        for mark in [" - ", " ("] {
            if let cut = track.range(of: mark) { names.append(String(track[..<cut.lowerBound])) }
        }
        var all: [Choice] = []
        for name in names {
            var request = URLRequest(url: searchURL(track: name, artist: artist))
            request.setValue("constellations", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let found = try choices(data, duration: duration)
            all += found.filter { new in !all.contains { $0.id == new.id } }
            if let hit = best(found) { return (hit, all) }
        }
        return (nil, all)
    }

    static func selftest() {
        let yaml = """
        version: '1.0'
        lines:
        - text: it's up
          start_ms: 1000
          end_ms: 3000
          words:
          - text: 'it''s '
            start_ms: 1000
          - text: up
            start_ms: 1500
        plain: it's up
        """
        let a = parseLyricsfile(yaml)
        precondition(a.count == 1 && a[0].words.map(\.text) == ["it's", "up"])
        precondition(a[0].words[0].duration == 0.5 && a[0].words[1].duration == 1.5)
        let gap = parseLyricsfile("lines:\n- text: a b\n  start_ms: 0\n  words:\n  - text: a\n    start_ms: 0\n    end_ms: 200\n  - text: b\n    start_ms: 900\n")
        precondition(gap[0].words[0].duration == 0.2)
        precondition(parseLyricsfile("version: '1.0'\nplain: x").isEmpty)

        let b = parseLRC("[00:10.00] go tomorrow\n[00:12.00]\n[01:00.00] end")
        precondition(b.count == 2 && b[0].words[0].start == 10)
        precondition(abs(b[0].words[0].duration - 0.38) < 0.001 && abs(b[0].words[1].duration - 1.52) < 0.001)
        precondition(b[1].words[0].start == 60 && b[1].words[0].duration < 3 && b[1].estimated)
        precondition(syllables("தமிழ்") == 3 && syllables("the") == 1)
        let c = parseLRC("[00:01.00][00:20.00] la la\n[00:03.00] oh")
        precondition(c.count == 3 && c[2].words.map(\.text) == ["la", "la"] && c[2].words[0].start == 20)
        precondition(split("我爱你我的朋友").count > 1 && split("hello there") == ["hello", "there"])
        precondition(searchURL(track: "A + B", artist: "C").absoluteString.hasSuffix("track_name=A%20%2B%20B&artist_name=C"))
        let hits = #"[{"id":1,"duration":3,"syncedLyrics":"[00:01.00] a"},{"id":2,"syncedLyrics":"[00:01.00] a"},"#
            + #"{"id":3,"duration":1,"syncedLyrics":"[00:01.00] a"},{"id":4,"duration":1},{"id":5,"duration":99,"syncedLyrics":"[00:01.00] a"}]"#
        let found = try! choices(Data(hits.utf8), duration: 1)
        precondition(found.map(\.id) == [3, 1, 5, 2])
        precondition(best(found)?.id == 3 && best(Array(found.dropFirst(2))) == nil)
        precondition(lrc(parseLRC("[01:02.34] go now")) == "[01:02.34] go now\n")
        precondition(lines(yaml)[0].words.map(\.text) == ["it's", "up"] && lines("[00:01.00] a").count == 1)
    }
}
