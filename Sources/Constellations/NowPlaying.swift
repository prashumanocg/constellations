import Foundation

/// Spotify is read with AppleScript (see Spotify.swift). Apple Music and YouTube Music come from
/// macOS's Now Playing info, through the bundled mediaremote-adapter.
enum Players {
    static func poll() async -> PlayerState {
        let spotify = await Spotify.poll()
        if case .playing(_, _, true) = spotify { return spotify }
        // Spotify is taken from Now Playing only when AppleScript could not read it.
        var readSpotify = true
        if case .playing = spotify { readSpotify = false }
        let other = await read(["--no-artwork"]).flatMap { parse($0, now: Date(), spotify: readSpotify) }
        if case .playing(_, _, true)? = other { return other! }
        if case .playing = spotify { return spotify }
        return other ?? spotify
    }

    static func artwork(for track: Track) async -> Data? {
        if let url = URL(string: track.cover), url.scheme == "https" {
            return try? await URLSession.shared.data(from: url).0
        }
        // shortcut: asked once per song, so artwork that a browser publishes late is missed.
        guard let data = await read([]), let info = try? JSONDecoder().decode(Info.self, from: data),
              info.title == track.name else { return nil }
        return info.artworkData.flatMap { Data(base64Encoded: $0) }
    }

    private struct Info: Decodable {
        var bundleIdentifier, parentApplicationBundleIdentifier, title, artist, album, artworkData: String?
        var durationMicros, elapsedTimeMicros, timestampEpochMicros, playbackRate: Double?
        var playing: Bool?
    }

    private static let browsers = [
        "com.apple.Safari", "com.apple.WebKit", "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac",
        "company.thebrowser", "org.mozilla.firefox", "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "app.zen-browser",
    ]

    /// Nil when nothing is playing or it comes from an app Constellations doesn't follow.
    static func parse(_ json: Data, now: Date, spotify: Bool) -> PlayerState? {
        guard let info = try? JSONDecoder().decode(Info.self, from: json),
              let app = info.parentApplicationBundleIdentifier ?? info.bundleIdentifier,
              let title = info.title, let artist = info.artist, !artist.isEmpty,
              let duration = info.durationMicros, duration > 0, let elapsed = info.elapsedTimeMicros else { return nil }
        let music = app == "com.apple.Music" || app == "com.github.th-ch.youtube-music" || (spotify && app == "com.spotify.client")
        // In a browser, songs carry an album name and ordinary videos don't. Skipping the rest
        // keeps the titles of whatever else you watch from being sent to the lyrics site.
        let web = browsers.contains { app.hasPrefix($0) } && info.album?.isEmpty == false
        guard music || web else { return nil }
        let playing = info.playing ?? false
        var position = elapsed / 1e6
        if playing, let stamp = info.timestampEpochMicros {
            position += max(0, now.timeIntervalSince1970 - stamp / 1e6) * (info.playbackRate ?? 1)
        }
        let track = Track(id: "np:\(title)|\(artist)", name: title, artist: artist, cover: "", duration: duration / 1e6)
        return .playing(track, position: position, isPlaying: playing)
    }

    /// Runs off the main thread so a slow reply never stalls the animation.
    private static func read(_ options: [String]) async -> Data? {
        guard let script = Bundle.main.path(forResource: "mediaremote-adapter", ofType: "pl"),
              let framework = Bundle.main.privateFrameworksURL?.appendingPathComponent("MediaRemoteAdapter.framework").path
        else { return nil }
        return await Task.detached { () -> Data? in
            let process = Process(), out = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            process.arguments = [script, framework, "get", "--micros"] + options
            process.standardOutput = out
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            DispatchQueue.global().asyncAfter(deadline: .now() + 10) { if process.isRunning { process.terminate() } }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? data : nil
        }.value
    }

    static func selftest() {
        func state(_ app: String, album: String = "A", spotify: Bool = false) -> PlayerState? {
            let json = """
            {"bundleIdentifier":"\(app)","title":"T","artist":"B","album":"\(album)","playing":true,
             "durationMicros":200000000,"elapsedTimeMicros":10000000,"timestampEpochMicros":1000000000,"playbackRate":1}
            """
            return parse(Data(json.utf8), now: Date(timeIntervalSince1970: 1002), spotify: spotify)
        }
        guard case let .playing(track, position, true)? = state("com.apple.Music") else { preconditionFailure() }
        precondition(position == 12 && track.duration == 200)
        precondition(state("com.google.Chrome.app.abc") != nil && state("com.apple.Safari") != nil)
        precondition(state("com.google.Chrome", album: "") == nil)
        precondition(state("org.videolan.vlc") == nil && state("com.spotify.client") == nil)
        precondition(state("com.spotify.client", spotify: true) != nil)
        precondition(parse(Data("null".utf8), now: Date(), spotify: true) == nil)
    }
}
