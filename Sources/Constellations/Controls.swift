import AppKit
import Combine
import SwiftUI

/// Owns the desktop sky, the settings window, the menu bar item and the player polling.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let model = Model()
    private let listener = BeatListener()
    private var sky: NSWindow!
    private var settings: NSWindow?
    private var status: NSStatusItem!
    private var watching = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.load(.standard)
        makeSky()
        makeMenus()
        model.$beatOn.removeDuplicates().sink { [unowned self] on in
            if on { _ = listener.start() } else { listener.stop() }
        }.store(in: &watching)
        Publishers.CombineLatest3(model.$skyOn, model.$hideWhenIdle, model.$player).sink { [unowned self] on, hide, player in
            if on && (!hide || player == .connected) { sky.orderFront(nil) } else { sky.orderOut(nil) }
        }.store(in: &watching)
        Task { await follow() }
        // Opening the app yourself shows the window; starting at login stays quiet.
        let event = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if !model.welcomed || !atLogin { showSettings() }
    }

    /// Opening the app again from Finder brings up the settings.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func makeSky() {
        // shortcut: main screen only, one window per screen if a second monitor matters.
        sky = NSWindow(contentRect: NSScreen.main!.frame, styleMask: .borderless, backing: .buffered, defer: false)
        sky.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)))
        sky.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        sky.ignoresMouseEvents = true
        sky.isOpaque = false  // lets the "My wallpaper" background show through
        sky.backgroundColor = .clear
        sky.contentView = NSHostingView(rootView: SkyView(model: model, listener: listener))
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak sky] _ in
            MainActor.assumeIsolated {
                if let screen = NSScreen.main { sky?.setFrame(screen.frame, display: true) }
            }
        }
    }

    @objc private func showSettings() {
        if settings == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 640),
                                  styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.title = "Constellations"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: RootView(model: model, listener: listener))
            window.center()
            settings = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settings?.makeKeyAndOrderFront(nil)
    }

    /// Dropping the window stops its preview animating while it is closed.
    func windowWillClose(_ notification: Notification) {
        settings = nil
    }

    private func makeMenus() {
        // Never visible for a menu bar app, but it is what makes Cmd+W and Cmd+Q work in the settings window.
        let main = NSMenu(), holder = NSMenuItem(), keys = NSMenu()
        keys.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        keys.addItem(withTitle: "Quit Constellations", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        holder.submenu = keys
        main.addItem(holder)
        NSApp.mainMenu = main

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Constellations")
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: model.skyOn ? "Hide sky" : "Show sky", action: #selector(toggleSky), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Constellations", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func toggleSky() { model.skyOn.toggle() }

    private func follow() async {
        var loaded: String?  // track whose lyrics are loaded or loading
        var retryAfter = Date.distantPast
        while true {
            // Before the welcome screen is done, macOS only asks for permission once "Connect" is pressed.
            guard model.welcomed || model.connectRequested else {
                try? await Task.sleep(for: .milliseconds(300))
                continue
            }
            switch await Players.poll() {
            case let .playing(track, position, isPlaying):
                // Most of the round trip is osascript starting up, so the position was read just before it returned.
                model.sync(position: position, playing: isPlaying, at: Date().addingTimeInterval(-0.02))
                if model.player != .connected { model.player = .connected }
                if track.id != loaded, Date() >= retryAfter {
                    loaded = track.id
                    model.lines = []
                    model.boosts = [:]
                    model.seed = .random(in: 1...UInt64.max)
                    model.coverTint = nil
                    model.coverImage = nil
                    model.cover = nil
                    model.title = "\(track.name) · \(track.artist)"
                    Task {
                        let art = await coverArt(Players.artwork(for: track))
                        if loaded == track.id { (model.coverTint, model.coverImage, model.cover) = art }
                    }
                    Task {
                        if track.id.hasPrefix("spotify:ad:") { return }
                        do {
                            let lines = try await Lyrics.fetch(track: track.name, artist: track.artist, duration: track.duration)
                            guard loaded == track.id else { return }
                            model.lines = lines
                            if lines.isEmpty { model.title += " · no timed lyrics" }
                            if lines.first?.estimated == true { model.title += " · word timing estimated" }
                        } catch {
                            guard loaded == track.id else { return }
                            loaded = nil
                            retryAfter = Date().addingTimeInterval(10)
                        }
                    }
                }
            case let state:
                loaded = nil
                model.lines = []
                model.sync(position: 0, playing: false, at: Date())
                let now: PlayerStatus
                if case .denied = state { now = .denied } else { now = .waiting }
                if model.player != now {
                    model.player = now
                    model.cover = nil
                    model.title = "Nothing playing"
                }
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }
}
