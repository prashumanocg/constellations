import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

/// Owns the desktop sky, the settings window, the menu bar item and the player polling.
@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let model = Model()
    private let listener = BeatListener()
    private var skies: [NSWindow] = []  // one per chosen screen
    private var glows: [(window: NSWindow, view: GlowView, screen: NSScreen)] = []
    private var placed = ""  // the screen choice those windows were made for
    private var settings: NSWindow?
    private var status: NSStatusItem!
    private var watching = Set<AnyCancellable>()
    private var nap: Task<Void, Error>?  // the wait between polls
    private var loaded: Track?  // the song on screen
    private var words: Task<Void, Never>?
    private var choices: [Lyrics.Choice] = []  // other recordings' lyrics for this song
    private var shown: String?  // the raw lyrics on screen
    private var streak = Streak()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.load(.standard)
        makeWindows()
        makeMenus()
        HotKeys.register([  // S, G, [ and ]
            (1, { [unowned self] in toggleSky() }),
            (5, { [unowned self] in model.glowOn.toggle() }),
            (33, { [unowned self] in if !model.lines.isEmpty { delayWords() } }),
            (30, { [unowned self] in if !model.lines.isEmpty { hurryWords() } }),
        ])
        // The audio tap stops the Mac idle-sleeping, so it only runs while a song is on screen.
        let glowHears = model.$glowOn.combineLatest(model.$glowBeat).map { $0 && $1 }
        Publishers.CombineLatest4(model.$beatOn, model.$skyOn, model.$isPlaying, glowHears)
            .map { beat, sky, playing, glow in playing && sky && (beat || glow) }
            .removeDuplicates().sink { [unowned self] on in
                if on { _ = listener.start() } else { listener.stop() }
            }.store(in: &watching)
        // Both players announce play, pause and track changes, so those show at once instead of on the next poll.
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo"] {
            DistributedNotificationCenter.default().addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.nap?.cancel() }
            }
        }
        // Delivered on the next turn of the run loop, so the model already holds the new values.
        model.objectWillChange.receive(on: DispatchQueue.main).sink { [unowned self] in update() }.store(in: &watching)
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.makeWindows(); self?.update() }
        }
        // Turning "Reduce motion" on or off takes effect at once.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        update()
        Task { await follow() }
        Task {
            while true {
                if let tag = await Updates.check() { model.update = tag }
                try await Task.sleep(for: .seconds(24 * 60 * 60))
            }
        }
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

    private var targets: [NSScreen] {
        let all = NSScreen.screens
        if model.screen == "*" { return all }
        let named = all.first { $0.localizedName == model.screen } ?? all.first
        return named.map { [$0] } ?? []
    }

    private func overlay(_ screen: NSScreen, _ content: NSView) -> NSWindow {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrame(screen.frame, display: false)
        window.ignoresMouseEvents = true
        window.isOpaque = false  // lets the "My wallpaper" background show through
        window.backgroundColor = .clear
        window.contentView = content
        return window
    }

    private func makeWindows() {
        for window in skies { window.orderOut(nil); window.contentView = nil }
        for glow in glows { glow.view.animate(false); glow.window.orderOut(nil); glow.window.contentView = nil }
        placed = model.screen
        skies = targets.map { screen in
            let sky = overlay(screen, NSHostingView(rootView: SkyView(model: model, listener: listener)))
            sky.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)))
            sky.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            return sky
        }
        glows = targets.map { screen in
            let view = GlowView(frame: .zero)
            let window = overlay(screen, view)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            window.hasShadow = false
            return (window, view, screen)
        }
    }

    private func update() {
        if model.screen != placed { makeWindows() }
        let show = model.skyOn && (!model.hideWhenIdle || model.player == .connected)
        for sky in skies {
            if !show { sky.orderOut(nil) } else if !sky.isVisible { sky.orderFront(nil) }
        }
        updateGlow()
    }

    /// The glow shows only while a song plays.
    private func updateGlow() {
        guard model.glowOn, model.skyOn, model.isPlaying else {
            for glow in glows { glow.view.animate(false); glow.window.orderOut(nil) }
            return
        }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let hears = model.glowBeat && !still
        let tint = NSColor(model.tint).usingColorSpace(.sRGB) ?? .orange
        let star = Int(tint.redComponent * 255) << 16 | Int(tint.greenComponent * 255) << 8 | Int(tint.blueComponent * 255)
        let colours: [Int]
        switch model.glowColours {
        case .star: colours = model.colour == .rainbow ? GlowStyle.rainbow : [star]
        case .auto: colours = GlowStyle.rainbow
        case .mine: colours = model.glowPalette.isEmpty ? [star] : model.glowPalette
        }
        let style = GlowStyle(rotating: model.glowRotates && !still, traveller: model.traveller, size: model.glowSize,
                              thickness: model.glowThickness, softness: model.glowSoftness, colours: colours)
        // Desktop level sits just over the sky; status bar level floats over every app.
        let level = model.glowAbove ? .statusBar : NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        for (window, view, screen) in glows {
            // The menu bar covers the desktop, so there the top run goes just under it.
            var frame = screen.frame
            if !model.glowAbove { frame.size.height = screen.visibleFrame.maxY - frame.minY }
            if window.frame != frame { window.setFrame(frame, display: true) }
            view.beat = hears ? { [listener] in listener.hasAudio ? listener.pulse : 1 } : nil  // full until audio arrives
            view.show(style)
            if window.level != level || !window.isVisible {
                window.level = level
                window.orderFrontRegardless()
            }
            view.animate(hears || (model.glowRotates && !still))
            view.step(0)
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
        // The icon doubles as a quiet hint, so nothing has to pop up.
        model.$keepNudge.removeDuplicates().sink { [unowned self] nudge in
            status.button?.image = NSImage(systemSymbolName: nudge ? "star.circle.fill" : "sparkles", accessibilityDescription: "Constellations")
        }.store(in: &watching)
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        /// Shows the global shortcut next to the item that does the same.
        func shortcut(_ item: NSMenuItem, _ key: String) {
            item.target = self
            item.keyEquivalent = key
            item.keyEquivalentModifierMask = [.control, .option, .command]
        }
        if model.keepNudge {
            menu.addItem(withTitle: "✦ It's serious: keep these words…", action: #selector(keepWords), keyEquivalent: "").target = self
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        shortcut(menu.addItem(withTitle: model.skyOn ? "Hide sky" : "Show sky", action: #selector(toggleSky), keyEquivalent: ""), "s")
        let edge = NSMenu(), shapes = NSMenu()
        @discardableResult func add(_ name: String, to menu: NSMenu, _ action: Selector, _ value: Any, on: Bool) -> NSMenuItem {
            let item = menu.addItem(withTitle: name, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.state = on ? .on : .off
            return item
        }
        let switches: [(String, ReferenceWritableKeyPath<Model, Bool>)] = [
            ("On", \.glowOn), ("Rotating", \.glowRotates), ("Pulse with beat", \.glowBeat), ("Above all apps", \.glowAbove),
        ]
        for (name, key) in switches {
            let item = add(name, to: edge, #selector(flip(_:)), key, on: model[keyPath: key])
            if key == \Model.glowOn { shortcut(item, "g") }
        }
        edge.addItem(.separator())
        for colours in GlowColours.allCases {
            add(colours.rawValue, to: edge, #selector(chooseColours(_:)), colours.rawValue, on: model.glowColours == colours)
        }
        edge.addItem(.separator())
        for traveller in Traveller.allCases {
            add(traveller.rawValue, to: traveller.outline == nil ? edge : shapes, #selector(chooseTraveller(_:)),
                traveller.rawValue, on: model.traveller == traveller)
        }
        let group = edge.addItem(withTitle: "Shapes", action: nil, keyEquivalent: "")
        group.submenu = shapes
        group.state = model.traveller.outline == nil ? .off : .on
        menu.addItem(withTitle: "Edge glow", action: nil, keyEquivalent: "").submenu = edge
        if NSScreen.screens.count > 1 {
            let screens = NSMenu()
            for (name, value) in Screens.choices {
                add(name, to: screens, #selector(chooseScreen(_:)), value, on: model.screen == value)
            }
            menu.addItem(withTitle: "Screen", action: nil, keyEquivalent: "").submenu = screens
        }
        if loaded != nil {
            menu.addItem(.separator())
            let lyrics = NSMenu()
            for choice in choices.prefix(8) {
                add(choice.label, to: lyrics, #selector(chooseLyrics(_:)), choice.id, on: choice.raw == shown)
            }
            if !choices.isEmpty { lyrics.addItem(.separator()) }
            lyrics.addItem(withTitle: "Load an .lrc file…", action: #selector(loadFile), keyEquivalent: "").target = self
            if !model.lines.isEmpty {
                lyrics.addItem(withTitle: "Save these words…", action: #selector(keepWords), keyEquivalent: "").target = self
            }
            lyrics.addItem(withTitle: "Back to automatic", action: #selector(automaticLyrics), keyEquivalent: "").target = self
            menu.addItem(withTitle: "Wrong lyrics?", action: nil, keyEquivalent: "").submenu = lyrics
        }
        if !model.lines.isEmpty {
            menu.addItem(withTitle: String(format: "This song's timing: %+.1f s", model.songOffset), action: nil, keyEquivalent: "")
            shortcut(menu.addItem(withTitle: "Words are early: delay them", action: #selector(delayWords), keyEquivalent: ""), "[")
            shortcut(menu.addItem(withTitle: "Words are late: hurry them", action: #selector(hurryWords), keyEquivalent: ""), "]")
            if model.songOffset != 0 {
                menu.addItem(withTitle: "Reset this song", action: #selector(resetWords), keyEquivalent: "").target = self
            }
        }
        menu.addItem(.separator())
        if let tag = model.update {
            menu.addItem(withTitle: "Update available: \(tag)", action: #selector(openUpdate), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Quit Constellations", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    @objc private func toggleSky() { model.skyOn.toggle() }
    @objc private func flip(_ item: NSMenuItem) {
        if let key = item.representedObject as? ReferenceWritableKeyPath<Model, Bool> { model[keyPath: key].toggle() }
    }
    @objc private func chooseColours(_ item: NSMenuItem) {
        if let colours = (item.representedObject as? String).flatMap(GlowColours.init) { model.glowColours = colours }
    }
    @objc private func chooseTraveller(_ item: NSMenuItem) {
        guard let traveller = (item.representedObject as? String).flatMap(Traveller.init) else { return }
        model.traveller = traveller
        model.glowOn = true
        model.glowRotates = true
    }
    @objc private func delayWords() { model.nudge(0.1) }
    @objc private func hurryWords() { model.nudge(-0.1) }
    @objc private func resetWords() { model.nudge(0) }
    @objc private func openUpdate() { NSWorkspace.shared.open(Updates.page) }
    @objc private func chooseScreen(_ item: NSMenuItem) {
        if let screen = item.representedObject as? String { model.screen = screen }
    }

    @objc private func chooseLyrics(_ item: NSMenuItem) {
        guard let track = loaded, let choice = choices.first(where: { $0.id == item.representedObject as? Int }) else { return }
        Library.write(choice.raw, Library.key(track), chosen: true)
        show(choice.raw, for: track)
    }

    @objc private func automaticLyrics() {
        guard let track = loaded else { return }
        Library.forget(Library.key(track))
        reload(track)
    }

    @objc private func loadFile() {
        guard let track = loaded else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "lrc") ?? .plainText]
        panel.message = "Lyrics for \(track.name)"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? .max
        guard size < 1_000_000, let raw = try? String(contentsOf: url, encoding: .utf8), !Lyrics.lines(raw).isEmpty else {
            let alert = NSAlert()
            alert.messageText = "No timed lyrics in that file"
            alert.informativeText = "It needs to be a text file with lines like [01:23.45] words."
            alert.runModal()
            return
        }
        Library.write(raw, Library.key(track), chosen: true)
        if loaded?.id == track.id { show(raw, for: track) }
    }

    @objc private func keepWords() {
        guard let track = loaded, let shown, !model.lines.isEmpty else { return }
        let text = Lyrics.parseLyricsfile(shown).isEmpty ? shown : Lyrics.lrc(model.lines)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(track.artist) - \(track.name).lrc".replacingOccurrences(of: "/", with: "-")
        panel.message = "Somewhere safe for these words."
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            model.keepNudge = false
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func show(_ raw: String?, for track: Track) {
        shown = raw
        model.lines = Romanise.add(raw.map(Lyrics.lines) ?? [])
        model.boosts = [:]
        var title = "\(track.name) · \(track.artist)"
        if model.lines.isEmpty { title += " · no timed lyrics" }
        if model.lines.first?.estimated == true { title += " · word timing estimated" }
        model.title = title
    }

    private func reload(_ track: Track) {
        words?.cancel()
        choices = []
        shown = nil
        model.lines = []
        model.title = "\(track.name) · \(track.artist)"
        words = loadLyrics(track)
    }

    private func follow() async {
        var misses = 0
        while true {
            // Before the welcome screen is done, macOS only asks for permission once "Connect" is pressed.
            guard model.welcomed || model.connectRequested else {
                try? await Task.sleep(for: .milliseconds(300))
                continue
            }
            var wait = 1.0
            switch await Players.poll() {
            case let .playing(track, position, isPlaying):
                misses = 0
                // Most of the round trip is osascript starting up, so the position was read just before it returned.
                model.sync(position: position, playing: isPlaying, at: Date().addingTimeInterval(-0.02))
                if model.player != .connected { model.player = .connected }
                if track.id != loaded?.id {
                    loaded = track
                    model.keepNudge = false
                    model.boosts = [:]
                    model.play(song: track.id)
                    model.seed = .random(in: 1...UInt64.max)
                    model.coverTint = nil
                    model.coverImage = nil
                    model.cover = nil
                    reload(track)
                    Task {
                        let art = await coverArt(Players.artwork(for: track))
                        if loaded?.id == track.id { (model.coverTint, model.coverImage, model.cover) = art }
                    }
                } else if let known = loaded, abs(known.duration - track.duration) > 2 {
                    // A browser can publish the new title before the new length, which rejects every match.
                    loaded = track
                    reload(track)
                }
                if streak.saw(track.id, at: position, of: track.duration) >= 3, !model.lines.isEmpty,
                   !model.keepNudge, model.firstOffer(Library.key(track)) {
                    model.keepNudge = true
                }
            case let state:
                misses += 1
                // One failed read is not the song ending.
                if case .idle = state, loaded != nil, misses < 3 { break }
                loaded = nil
                model.keepNudge = false
                words?.cancel()
                model.lines = []
                model.sync(position: 0, playing: false, at: Date())
                let now: PlayerStatus
                if case .denied = state { now = .denied } else { now = .waiting }
                if model.player != now {
                    model.player = now
                    model.cover = nil
                    model.title = "Nothing playing"
                }
                wait = 3
            }
            let pause = wait
            nap = Task { try await Task.sleep(for: .seconds(pause)) }
            _ = await nap?.result
        }
    }

    /// Shows the copy on this Mac at once, then asks the lyrics site for it and for other versions,
    /// waiting longer each time the network or the site is down.
    private func loadLyrics(_ track: Track) -> Task<Void, Never> {
        Task {
            // A song already skipped past must not put its words up.
            if Task.isCancelled || track.id.hasPrefix("spotify:ad:") || track.id.hasPrefix("spotify:episode:") { return }
            let key = Library.key(track)
            let saved = Library.read(key)
            if let saved { show(saved.raw, for: track) }
            var backoff = 5.0
            while !Task.isCancelled {
                do {
                    let found = try await Lyrics.search(track: track.name, artist: track.artist, duration: track.duration)
                    if Task.isCancelled { return }
                    choices = found.all
                    if let best = found.best { Library.write(best.raw, key, chosen: false) }
                    if shown == nil { show(found.best?.raw, for: track) }
                    return
                } catch {
                    try? await Task.sleep(for: .seconds(backoff))
                    backoff = min(60, backoff * 2)
                }
            }
        }
    }
}

/// The screen choices offered in the menu and in settings.
@MainActor
enum Screens {
    static var choices: [(String, String)] {
        [("Main screen", "")] + NSScreen.screens.map { ($0.localizedName, $0.localizedName) } + [("All screens", "*")]
    }
}
