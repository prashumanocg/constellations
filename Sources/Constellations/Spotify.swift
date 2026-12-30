import AppKit

struct Track: Equatable {
    var id, name, artist, cover: String
    var duration: Double
}

enum PlayerState {
    case playing(Track, position: Double, isPlaying: Bool)
    case idle
    case denied
}

enum Spotify {
    private static let script = """
    if application "Spotify" is not running then return ""
    tell application "Spotify"
        if player state is stopped then return ""
        set t to current track
        return (id of t) & linefeed & (name of t) & linefeed & (artist of t) & linefeed & (artwork url of t) ¬
            & linefeed & (duration of t) & linefeed & ((player position * 1000) as integer) & linefeed & (player state as text)
    end tell
    """

    /// Runs off the main thread so a slow reply never stalls the animation.
    static func poll() async -> PlayerState {
        // Also keeps osascript from asking "Where is Spotify?" on Macs that don't have it.
        if NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").isEmpty { return .idle }
        return await Task.detached { () -> PlayerState in
            let process = Process(), out = Pipe(), err = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = out
            process.standardError = err
            guard (try? process.run()) != nil else { return .idle }
            // A hung Spotify must not stall polling for ever. Long enough to answer the permission prompt.
            DispatchQueue.global().asyncAfter(deadline: .now() + 60) { if process.isRunning { process.terminate() } }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            let error = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            if error.contains("-1743") { return .denied }
            let f = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines).components(separatedBy: "\n")
            guard f.count == 7, let ms = Double(f[4]), let position = Double(f[5]) else { return .idle }
            let track = Track(id: f[0], name: f[1], artist: f[2], cover: f[3], duration: ms / 1000)
            return .playing(track, position: position / 1000, isPlaying: f[6] == "playing")
        }.value
    }
}
