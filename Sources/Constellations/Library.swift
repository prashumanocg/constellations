import CryptoKit
import Foundation

/// Lyrics kept on this Mac: "cache" holds what was found automatically, "chosen" what you picked yourself.
enum Library {
    static let home = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Constellations")

    static func key(_ track: Track) -> String {
        let song = "\(track.name)|\(track.artist)|\(Int(track.duration.rounded()))"
        return SHA256.hash(data: Data(song.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func file(_ root: URL, _ folder: String, _ key: String) -> URL {
        root.appendingPathComponent(folder).appendingPathComponent(key)
    }

    static func read(_ key: String, in root: URL = home) -> (raw: String, chosen: Bool)? {
        if let raw = try? String(contentsOf: file(root, "chosen", key), encoding: .utf8) { return (raw, true) }
        if let raw = try? String(contentsOf: file(root, "cache", key), encoding: .utf8) { return (raw, false) }
        return nil
    }

    static func write(_ raw: String, _ key: String, chosen: Bool, in root: URL = home) {
        let url = file(root, chosen ? "chosen" : "cache", key)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Failing to cache only means asking the server again next time.
        try? raw.write(to: url, atomically: true, encoding: .utf8)
    }

    static func forget(_ key: String, in root: URL = home) {
        for folder in ["chosen", "cache"] { try? FileManager.default.removeItem(at: file(root, folder, key)) }
    }

    static func selftest() {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("constellations-selftest-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let id = key(Track(id: "x", name: "A/B", artist: "C", cover: "", duration: 200.2))
        precondition(id.count == 64 && read(id, in: root) == nil)
        write("auto", id, chosen: false, in: root)
        precondition(read(id, in: root)! == ("auto", false))
        write("mine", id, chosen: true, in: root)
        write("newer auto", id, chosen: false, in: root)
        precondition(read(id, in: root)! == ("mine", true))
        forget(id, in: root)
        precondition(read(id, in: root) == nil)
    }
}

/// Counts how many times running the same song has been played.
struct Streak {
    private(set) var count = 0
    private var song = "", last = 0.0

    mutating func saw(_ id: String, at position: Double, of duration: Double) -> Int {
        if id != song {
            song = id
            count = 1
        } else if position < 10, last > duration * 0.6 {  // back to the start after most of it played
            count += 1
        }
        last = position
        return count
    }

    static func selftest() {
        var s = Streak()
        precondition(s.saw("a", at: 1, of: 100) == 1 && s.saw("a", at: 90, of: 100) == 1)
        precondition(s.saw("a", at: 0.5, of: 100) == 2 && s.saw("a", at: 30, of: 100) == 2)
        precondition(s.saw("a", at: 2, of: 100) == 2)  // a rewind early on is not another play
        precondition(s.saw("a", at: 70, of: 100) == 2 && s.saw("a", at: 3, of: 100) == 3)
        precondition(s.saw("b", at: 0, of: 100) == 1)
    }
}

enum Updates {
    static let page = URL(string: "https://github.com/prashumanocg/constellations/releases/latest")!

    static func isNewer(_ tag: String, than current: String) -> Bool {
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return version.first?.isNumber == true && version.compare(current, options: .numeric) == .orderedDescending
    }

    /// The newer version on GitHub, if there is one.
    static func check() async -> String? {
        struct Release: Decodable { var tag_name: String }
        guard let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return nil }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/prashumanocg/constellations/releases/latest")!)
        request.setValue("constellations", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let tag = try? JSONDecoder().decode(Release.self, from: data).tag_name,
              isNewer(tag, than: current) else { return nil }
        return tag
    }

    static func selftest() {
        precondition(isNewer("v1.10.0", than: "1.9.0") && isNewer("v1.2.0", than: "1.1.0"))
        precondition(!isNewer("v1.1.0", than: "1.1.0") && !isNewer("v1.0.0", than: "1.1.0") && !isNewer("nightly", than: "1.1.0"))
    }
}
