import Foundation

struct Word { var text: String; var start: Double; var duration: Double }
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
        var lines: [(end: Double?, words: [(String, Double)])] = []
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
                if !lines.isEmpty { lines[lines.count - 1].words.append((text, ms / 1000)) }
                pending = nil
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
                let stop = i + 1 < line.words.count ? line.words[i + 1].1 : end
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

    static func parseLRC(_ lrc: String) -> [Line] {
        let stamped: [(Double, String)] = lrc.components(separatedBy: .newlines).compactMap { row in
            guard row.hasPrefix("["), let close = row.firstIndex(of: "]") else { return nil }
            let t = row[row.index(after: row.startIndex)..<close].split(separator: ":")
            guard t.count == 2, let m = Double(t[0]), let s = Double(t[1]) else { return nil }
            return (m * 60 + s, String(row[row.index(after: close)...]))
        }
        return stamped.enumerated().compactMap { i, entry in
            let words = entry.1.split(separator: " ").map(String.init)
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
        var duration: Double?
        var syncedLyrics: String?
        var lyricsfile: String?
    }

    /// Empty result means "no timed lyrics"; a throw means the request failed and is worth retrying.
    static func fetch(track: String, artist: String, duration: Double) async throws -> [Line] {
        // Players add suffixes such as " - Remastered 2009" or " (feat. X)" that the database often lacks.
        var names = [track]
        for mark in [" - ", " ("] {
            if let cut = track.range(of: mark) { names.append(String(track[..<cut.lowerBound])) }
        }
        for name in names {
            var url = URLComponents(string: "https://lrclib.net/api/search")!
            url.queryItems = [.init(name: "track_name", value: name), .init(name: "artist_name", value: artist)]
            var request = URLRequest(url: url.url!)
            request.setValue("constellations", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            // Only same-length recordings, otherwise the timings drift.
            let hits = try JSONDecoder().decode([Hit].self, from: data)
                .filter { abs(($0.duration ?? 0) - duration) <= 2 }
                .sorted { abs($0.duration! - duration) < abs($1.duration! - duration) }
            for hit in hits {
                let lines = parseLyricsfile(hit.lyricsfile ?? "")
                if !lines.isEmpty { return lines }
            }
            for hit in hits {
                let lines = parseLRC(hit.syncedLyrics ?? "")
                if !lines.isEmpty { return lines }
            }
        }
        return []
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
        precondition(parseLyricsfile("version: '1.0'\nplain: x").isEmpty)

        let b = parseLRC("[00:10.00] go tomorrow\n[00:12.00]\n[01:00.00] end")
        precondition(b.count == 2 && b[0].words[0].start == 10)
        precondition(abs(b[0].words[0].duration - 0.38) < 0.001 && abs(b[0].words[1].duration - 1.52) < 0.001)
        precondition(b[1].words[0].start == 60 && b[1].words[0].duration < 3 && b[1].estimated)
        precondition(syllables("தமிழ்") == 3 && syllables("the") == 1)
        print("selftest ok")
    }
}
