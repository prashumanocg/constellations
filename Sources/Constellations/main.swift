import AppKit
import ServiceManagement
import SwiftUI

let arguments = CommandLine.arguments

if arguments.contains("--selftest") {
    Lyrics.selftest()
    BeatListener.selftest()
    Players.selftest()
    Romanise.selftest()
    Library.selftest()
    Streak.selftest()
    Updates.selftest()
    MainActor.assumeIsolated { GlowView.selftest() }
    let size = CGSize(width: 1440, height: 900)
    for seed in 1...200 as ClosedRange<UInt64> {
        let s = shape(seed: seed, count: 14, in: size, style: .web)
        precondition(s.points.count == 14 && s.bends.count == 14)
        precondition(s.points.allSatisfy { CGRect(origin: .zero, size: size).contains($0) })
        precondition(s.links.allSatisfy { $0.0 < $0.1 && $0.1 < 14 })
    }
    print("selftest ok")
    exit(0)
}

// --refresh-login-item: after the app moves, point "Open at login" at this copy, only if it is already on.
if arguments.contains("--refresh-login-item") {
    if SMAppService.mainApp.status == .enabled {
        try? SMAppService.mainApp.unregister()
        do { try SMAppService.mainApp.register() } catch { print(error.localizedDescription) }
    }
    print(SMAppService.mainApp.status == .enabled ? "open at login: on" : "open at login: off")
    exit(0)
}

MainActor.assumeIsolated {
    func write(_ rep: NSBitmapImageRep, to path: String) {
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    // --snapshot <file.png> <seconds> [background] [colour] [typeface]: draw made-up lyrics to an image, no Spotify needed.
    if arguments.count >= 4, arguments[1] == "--snapshot", let seconds = Double(arguments[3]) {
        let model = Model()
        model.lines = Lyrics.parseLRC("[00:01.00] paper lanterns drift above the quiet harbor\n[00:07.00] carry me until the morning")
        model.title = "Snapshot"
        if arguments.count > 4 { model.background = Background(rawValue: arguments[4]) ?? .midnight }
        if arguments.count > 5 { model.colour = StarColour(rawValue: arguments[5]) ?? .gold }
        if arguments.count > 6 { model.typeface = Typeface(rawValue: arguments[6]) ?? .serif }
        model.boosts[5] = 1  // show what a word sung on a drop looks like
        model.sync(position: seconds, playing: false, at: Date())
        let renderer = ImageRenderer(content: SkyCanvas(model: model, date: Date()).frame(width: 1440, height: 900))
        write(NSBitmapImageRep(cgImage: renderer.cgImage!), to: arguments[2])
        exit(0)
    }

    // --glow-snapshot <file.png> <traveller> [multi]: draw the edge glow to an image.
    if arguments.count >= 4, arguments[1] == "--glow-snapshot" {
        let view = GlowView(frame: NSRect(x: 0, y: 0, width: 1440, height: 900))
        view.show(GlowStyle(traveller: Traveller(rawValue: arguments[3]) ?? .light,
                            colours: arguments.count > 4 ? GlowStyle.rainbow : [0xffc866]))
        for _ in 0..<110 { view.step(0.1) }
        let c = canvas(1440, 900)
        c.setFillColor(hex(0x080b16))
        c.fill(view.bounds)
        view.layer!.render(in: c)
        write(NSBitmapImageRep(cgImage: c.makeImage()!), to: arguments[2])
        exit(0)
    }

    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)

    // --ui-snapshot <file.png> welcome|Look|Words|Glow|Timing|General: draw the settings window to an image.
    if arguments.count == 4, arguments[1] == "--ui-snapshot" {
        let model = Model()
        model.welcomed = arguments[3] != "welcome"
        model.pane = Pane(rawValue: arguments[3]) ?? .look
        let view = NSHostingView(rootView: RootView(model: model, listener: BeatListener()))
        let window = NSWindow(contentRect: NSRect(x: -3000, y: 0, width: 880, height: 640),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        write(rep, to: arguments[2])
        exit(0)
    }

    let controller = AppController()
    app.delegate = controller
    app.run()
}
