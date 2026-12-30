import SwiftUI

enum GlowColours: String, CaseIterable { case star = "Star colour", auto = "Auto rainbow", mine = "My colours" }
enum PlayerStatus { case unknown, waiting, connected, denied }
enum Pane: String, CaseIterable { case look = "Look", words = "Words", glow = "Glow", timing = "Timing", general = "General" }

final class Model: ObservableObject {
    var lines: [Line] = []
    @Published var title = "Nothing playing"
    @Published var coverTint: Color?
    @Published var coverImage: CGImage?  // blurred, for the background
    @Published var cover: CGImage?
    @Published var player = PlayerStatus.unknown
    @Published var pane = Pane.look
    @Published var connectRequested = false

    // Choices, remembered between launches by the one model that has a store.
    @Published var background = Background.midnight { didSet { store?.set(background.rawValue, forKey: "background") } }
    @Published var colour = StarColour.cover { didSet { store?.set(colour.rawValue, forKey: "colour") } }
    @Published var lineStyle = LineStyle.mixed { didSet { store?.set(lineStyle.rawValue, forKey: "lines") } }
    @Published var offset = 0.0 { didSet { store?.set(offset, forKey: "offset") } }  // seconds; positive shows lyrics later
    @Published var beatOn = false { didSet { store?.set(beatOn, forKey: "beat") } }
    @Published var glowOn = false { didSet { store?.set(glowOn, forKey: "glowOn") } }
    @Published var glowRotates = true { didSet { store?.set(glowRotates, forKey: "glowRotates") } }
    @Published var glowBeat = false { didSet { store?.set(glowBeat, forKey: "glowBeat") } }
    @Published var glowColours = GlowColours.star { didSet { store?.set(glowColours.rawValue, forKey: "glowColours") } }
    @Published var glowPalette = [0xff5c8a, 0x38bdf8, 0xc084fc] { didSet { store?.set(glowPalette, forKey: "glowPalette") } }
    @Published var glowThickness = 22.0 { didSet { store?.set(glowThickness, forKey: "glowThickness") } }
    @Published var glowSoftness = 0.7 { didSet { store?.set(glowSoftness, forKey: "glowSoftness") } }
    @Published var glowAbove = false { didSet { store?.set(glowAbove, forKey: "glowAbove") } }  // over all apps, not only the desktop
    @Published var traveller = Traveller.light { didSet { store?.set(traveller.rawValue, forKey: "traveller") } }
    @Published var glowSize = 0.45 { didSet { store?.set(glowSize, forKey: "glowSize") } }
    @Published var hideWhenIdle = true { didSet { store?.set(hideWhenIdle, forKey: "hideWhenIdle") } }
    @Published var welcomed = false { didSet { store?.set(welcomed, forKey: "welcomed") } }
    @Published var textSize = 1.0 { didSet { store?.set(textSize, forKey: "textSize") } }
    @Published var typeface = Typeface.serif { didSet { store?.set(typeface.rawValue, forKey: "typeface") } }
    @Published var romanise = false { didSet { store?.set(romanise, forKey: "romanise") } }
    @Published var screen = "" { didSet { store?.set(screen, forKey: "screen") } }  // "" the main one, "*" all, else its name
    @Published var keepNudge = false  // the same song three times running: offer to save its words
    @Published var update: String?  // a newer release's tag
    @Published var skyOn = true
    private var store: UserDefaults?

    func load(_ defaults: UserDefaults) {
        background = defaults.string(forKey: "background").flatMap(Background.init) ?? .midnight
        colour = defaults.string(forKey: "colour").flatMap(StarColour.init) ?? .cover
        lineStyle = defaults.string(forKey: "lines").flatMap(LineStyle.init) ?? .mixed
        offset = defaults.double(forKey: "offset")
        beatOn = defaults.bool(forKey: "beat")
        glowOn = defaults.bool(forKey: "glowOn")
        glowRotates = defaults.object(forKey: "glowRotates") as? Bool ?? true
        glowBeat = defaults.bool(forKey: "glowBeat")
        glowColours = defaults.string(forKey: "glowColours").flatMap(GlowColours.init) ?? .star
        glowPalette = defaults.array(forKey: "glowPalette") as? [Int] ?? glowPalette
        glowThickness = defaults.object(forKey: "glowThickness") as? Double ?? 22
        glowSoftness = defaults.object(forKey: "glowSoftness") as? Double ?? 0.7
        glowAbove = defaults.bool(forKey: "glowAbove")
        traveller = defaults.string(forKey: "traveller").flatMap(Traveller.init) ?? .light
        glowSize = defaults.object(forKey: "glowSize") as? Double ?? 0.45
        hideWhenIdle = defaults.object(forKey: "hideWhenIdle") as? Bool ?? true
        textSize = defaults.object(forKey: "textSize") as? Double ?? 1
        typeface = defaults.string(forKey: "typeface").flatMap(Typeface.init) ?? .serif
        romanise = defaults.bool(forKey: "romanise")
        screen = defaults.string(forKey: "screen") ?? ""
        welcomed = defaults.bool(forKey: "welcomed")
        store = defaults
    }
    @Published private(set) var songOffset = 0.0  // on top of `offset`, for one badly timed song
    private var song = ""

    /// True the first time it is asked about a song, so each one is offered only once.
    func firstOffer(_ id: String) -> Bool {
        var asked = store?.stringArray(forKey: "offered") ?? []
        if asked.contains(id) { return false }
        asked.append(id)
        store?.set(asked, forKey: "offered")
        return true
    }

    func play(song id: String) {
        song = id
        songOffset = (store?.dictionary(forKey: "songOffsets") as? [String: Double])?[id] ?? 0
    }

    func nudge(_ step: Double) {
        songOffset = step == 0 ? 0 : ((songOffset + step) * 10).rounded() / 10
        var all = store?.dictionary(forKey: "songOffsets") as? [String: Double] ?? [:]
        all[song] = songOffset == 0 ? nil : songOffset
        store?.set(all, forKey: "songOffsets")
    }

    /// The moment in the lyrics to draw.
    func lyricTime(at date: Date) -> Double { position(at: date) - offset - songOffset }

    var seed: UInt64 = 1  // new for every song, so shapes differ each time
    var boosts: [Int: Double] = [:]
    var beat = 0.0
    private var anchor = 0.0, anchorDate = Date()
    @Published private(set) var isPlaying = false

    var tint: Color { colour.fixed ?? coverTint ?? StarColour.gold.fixed! }

    func sync(position: Double, playing: Bool, at date: Date) {
        let error = position - self.position(at: date)
        if playing != isPlaying || abs(error) > 0.3 {
            anchor = position; anchorDate = date
            if isPlaying != playing { isPlaying = playing }
        } else {
            anchor += error / 2  // ease out small drift so stars do not stutter
        }
    }

    func position(at date: Date) -> Double {
        anchor + (isPlaying ? date.timeIntervalSince(anchorDate) : 0)
    }

    /// Remembers the biggest beat heard while each word was being sung.
    func hear(_ level: Double, at now: Double) {
        beat = isPlaying ? level : 0
        guard isPlaying, level > 0, let i = lines.lastIndex(where: { $0.words[0].start <= now }),
              let n = lines[i].words.lastIndex(where: { $0.start <= now }),
              now <= lines[i].words[n].start + lines[i].words[n].duration else { return }
        boosts[i * 1000 + n] = max(boosts[i * 1000 + n] ?? 0, level)
    }
}

/// Seeded generator: a shape stays still between frames.
struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct Shape {
    var points: [CGPoint]
    var bends: [Double]  // bends[n] curves the line from star n-1 to star n
    var links: [(Int, Int)]  // extra lines back to older stars
}

/// A random walk across the sky that keeps word labels apart.
func shape(seed: UInt64, count: Int, in size: CGSize, style: LineStyle) -> Shape {
    var rng = Seeded(state: seed)
    let box = CGRect(x: size.width * 0.1, y: size.height * 0.16, width: size.width * 0.8, height: size.height * 0.62)
    func anywhere() -> CGPoint {
        CGPoint(x: .random(in: box.minX...box.maxX, using: &rng), y: .random(in: box.minY...box.maxY, using: &rng))
    }
    var points = [anywhere()]
    var heading = Double.random(in: 0..<(2 * .pi), using: &rng)
    while points.count < count {
        let last = points[points.count - 1]
        var best: (point: CGPoint, clearance: CGFloat)?
        for _ in 0..<40 {
            let angle = heading + .random(in: -2.2...2.2, using: &rng)
            let distance = Double.random(in: 170...420, using: &rng)
            let p = CGPoint(x: last.x + cos(angle) * distance, y: last.y + sin(angle) * distance)
            if !box.contains(p) { continue }
            let clearance = points.map { hypot((p.x - $0.x) / 180, (p.y - $0.y) / 100) }.min()!
            if clearance > best?.clearance ?? 0 { best = (p, clearance) }
            if clearance >= 1 { break }
        }
        let next = best?.point ?? anywhere()
        heading = atan2(next.y - last.y, next.x - last.x)
        points.append(next)
    }

    let straight = style == .straight || (style == .mixed && Bool.random(using: &rng))
    let bends = (0..<count).map { _ -> Double in
        let bend = Double.random(in: 0.08...0.35, using: &rng) * (Bool.random(using: &rng) ? 1 : -1)
        return straight && style != .curved ? 0 : bend
    }
    var links: [(Int, Int)] = []
    let chance = style == .web ? 0.8 : style == .mixed ? 0.25 : 0
    for n in stride(from: 2, to: count, by: 1) where Double.random(in: 0..<1, using: &rng) < chance {
        links.append((Int.random(in: 0..<(n - 1), using: &rng), n))
    }
    return Shape(points: points, bends: bends, links: links)
}

/// 0 for a clipped word, 1 for one held about 1.3 s or longer.
private func weight(_ word: Word) -> Double { min(1, max(0, (word.duration - 0.15) / 1.15)) }

private func control(_ a: CGPoint, _ b: CGPoint, _ bend: Double) -> CGPoint {
    CGPoint(x: (a.x + b.x) / 2 - (b.y - a.y) * bend, y: (a.y + b.y) / 2 + (b.x - a.x) * bend)
}

private func along(_ a: CGPoint, _ b: CGPoint, _ bend: Double, _ t: Double) -> CGPoint {
    let c = control(a, b, bend), u = 1 - t
    return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x, y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
}

private func glow(_ g: GraphicsContext, _ p: CGPoint, _ r: Double, _ color: Color) {
    g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
           with: .radialGradient(Gradient(colors: [color, color.opacity(0)]), center: p, startRadius: 0, endRadius: r))
}

private func star(_ g: GraphicsContext, _ p: CGPoint, weight w: Double, boost: Double, tint: Color, variety: UInt64) {
    let r = (3 + 12 * w) * (1 + 0.8 * boost)
    glow(g, p, r * 4.5, tint.opacity(0.25 + 0.4 * max(w, boost)))
    var rng = Seeded(state: variety)
    let points = [4, 5, 6, 8].randomElement(using: &rng)!
    let turn = Double.random(in: 0..<(.pi), using: &rng)
    var rays = Path()
    for i in 0..<points {
        let angle = Double(i) * 2 * .pi / Double(points) + turn
        rays.move(to: p)
        rays.addLine(to: CGPoint(x: p.x + cos(angle) * r * 2, y: p.y + sin(angle) * r * 2))
    }
    g.stroke(rays, with: .color(tint.opacity(0.5 + 0.4 * w)), lineWidth: 1)
    glow(g, p, r, .white)
}

struct SkyCanvas: View {
    let model: Model
    let date: Date
    var scale = 1.0  // below 1 draws a miniature of the desktop sky

    var body: some View {
        Canvas { context, actual in
            var g = context
            g.scaleBy(x: scale, y: scale)
            let size = CGSize(width: actual.width / scale, height: actual.height / scale)
            backdrop(g, size)
            draw(g, size, at: model.lyricTime(at: date))
        }
    }

    private func backdrop(_ g: GraphicsContext, _ size: CGSize) {
        let all = Path(CGRect(origin: .zero, size: size))
        let time = date.timeIntervalSinceReferenceDate
        switch model.background {
        case .wallpaper:
            if scale < 1 {  // a stand-in picture for the user's wallpaper in the settings window
                g.fill(all, with: .linearGradient(Gradient(colors: [Color(red: 0.23, green: 0.2, blue: 0.42), Color(red: 0.93, green: 0.55, blue: 0.42)]),
                                                  startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            }
            g.fill(all, with: .color(.black.opacity(0.35)))
            return  // no painted stars over a real photo
        case .black:
            g.fill(all, with: .color(.black))
        case .midnight:
            g.fill(all, with: .color(Color(red: 0.02, green: 0.025, blue: 0.06)))
        case .nebula:
            g.fill(all, with: .color(Color(red: 0.03, green: 0.015, blue: 0.07)))
            for (i, hue) in [0.78, 0.9, 0.58, 0.7].enumerated() {
                let phase = time / (23 + Double(i) * 7) + Double(i) * 1.7
                let centre = CGPoint(x: size.width * (0.5 + 0.34 * cos(phase)), y: size.height * (0.5 + 0.3 * sin(phase * 1.3)))
                glow(g, centre, size.width * 0.34, Color(hue: hue, saturation: 0.8, brightness: 0.55).opacity(0.45))
            }
        case .aurora:
            g.fill(all, with: .color(Color(red: 0.01, green: 0.03, blue: 0.07)))
            for (i, hue) in [0.38, 0.48, 0.75].enumerated() {
                let base = size.height * (0.25 + 0.09 * Double(i)), tall = size.height * 0.28
                var ribbon = Path()
                let xs = Array(stride(from: 0.0, through: size.width + 40, by: 40))
                let top = { (x: Double) in base + sin(x / 260 + time / (5 + Double(i)) + Double(i) * 2) * 60 }
                ribbon.move(to: CGPoint(x: 0, y: top(0)))
                for x in xs { ribbon.addLine(to: CGPoint(x: x, y: top(x))) }
                for x in xs.reversed() { ribbon.addLine(to: CGPoint(x: x, y: top(x) + tall)) }
                let colour = Color(hue: hue, saturation: 0.75, brightness: 0.8)
                g.fill(ribbon, with: .linearGradient(Gradient(colors: [colour.opacity(0), colour.opacity(0.22), colour.opacity(0)]),
                                                     startPoint: CGPoint(x: 0, y: base - 40), endPoint: CGPoint(x: 0, y: base + tall + 40)))
            }
        case .cover:
            g.fill(all, with: .color(.black))
            if let cover = model.coverImage {
                let side = max(size.width, size.height)
                g.draw(Image(decorative: cover, scale: 1),
                       in: CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side))
                g.fill(all, with: .color(.black.opacity(0.6)))
            } else if scale < 1 {
                g.fill(all, with: .linearGradient(Gradient(colors: [Color(red: 0.36, green: 0.14, blue: 0.3), Color(red: 0.1, green: 0.16, blue: 0.3)]),
                                                  startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            }
        }
        var rng = Seeded(state: 7)
        for _ in 0..<220 {
            let p = CGPoint(x: Double.random(in: 0...size.width, using: &rng), y: Double.random(in: 0...size.height, using: &rng))
            let r = Double.random(in: 0.4...1.4, using: &rng) * (1 + model.beat)
            g.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: r, height: r)), with: .color(.white.opacity(0.35)))
        }
    }

    private func shape(_ i: Int, _ size: CGSize) -> Shape {
        Constellations.shape(seed: model.seed &+ UInt64(i) &* 0x1234_5677, count: model.lines[i].words.count,
                            in: size, style: model.lineStyle)
    }

    private func tint(_ i: Int, _ n: Int) -> Color {
        model.colour == .rainbow
            ? Color(hue: (Double(i) * 0.21 + Double(n) * 0.09).truncatingRemainder(dividingBy: 1), saturation: 0.6, brightness: 1)
            : model.tint
    }

    private func draw(_ g: GraphicsContext, _ size: CGSize, at now: Double) {
        g.draw(Text(model.title).font(.system(size: 14, design: .serif)).foregroundColor(.white.opacity(0.45)),
               at: CGPoint(x: size.width / 2, y: size.height - 90))
        if model.keepNudge {
            g.draw(Text("✦ Three times in a row. Clearly it's serious. Keep its words? ✦ in the menu bar")
                .font(.system(size: 12, design: .serif)).italic().foregroundColor(model.tint.opacity(0.75)),
                   at: CGPoint(x: size.width / 2, y: size.height - 111))
        }

        let lines = model.lines
        // A line that has been silent for a few seconds fades away.
        func silence(_ i: Int) -> Double {
            let last = lines[i].words.last!
            return 1 - (now - last.start - last.duration - 3) / 1.5
        }
        if let i = lines.lastIndex(where: { $0.words[0].start - Self.lead <= now }) {
            // The finished line gets out of the way quickly, and never comes back once it has faded.
            if i > 0 { draw(line: i - 1, in: g, size, at: now, opacity: min(silence(i - 1), 1 - (now - lines[i].words[0].start + Self.lead) / 0.5)) }
            draw(line: i, in: g, size, at: now, opacity: silence(i))
        }
        interlude(g, size, at: now)
        if let i = lines.lastIndex(where: { $0.words[0].start <= now }) { comet(g, size, at: now, line: i) }
    }

    /// Words start arriving this long before they are sung, so they are readable on the beat.
    private static let lead = 0.12

    private func draw(line i: Int, in context: GraphicsContext, _ size: CGSize, at now: Double, opacity: Double) {
        if opacity <= 0 { return }
        var g = context
        g.opacity = min(1, opacity)
        let words = model.lines[i].words
        let shape = shape(i, size)
        let points = shape.points

        if model.lineStyle != .none {
            for (a, b) in shape.links where words[b].start - Self.lead <= now {
                var path = Path()
                path.move(to: points[a])
                path.addLine(to: points[b])
                g.stroke(path, with: .color(tint(i, b).opacity(0.22)), lineWidth: 0.7)
            }
        }
        // Stars still to be sung show faintly, so the eye knows where to go next.
        for (n, word) in words.enumerated() where word.start - Self.lead > now {
            glow(g, points[n], 5, tint(i, n).opacity(0.3))
        }
        for (n, word) in words.enumerated() where word.start - Self.lead <= now {
            // Fades and grows in with a slight overshoot.
            let t = min(1, (now - word.start + Self.lead) / 0.22)
            let arrive = 1 + 2.7 * pow(t - 1, 3) + 1.7 * pow(t - 1, 2)
            let p = points[n], colour = tint(i, n)
            if n > 0, model.lineStyle != .none {
                var path = Path()
                path.move(to: points[n - 1])
                path.addQuadCurve(to: p, control: control(points[n - 1], p, shape.bends[n]))
                g.stroke(path, with: .color(colour.opacity(0.4)), lineWidth: 1)
            }
            // 1 while the word is being sung, easing to 0 afterwards.
            let focus = 1 - min(1, max(0, (now - word.start - word.duration) / 0.35))
            let boost = model.boosts[i * 1000 + n] ?? 0
            star(g, p, weight: weight(word) * (0.6 + 0.4 * focus), boost: boost * (0.5 + 0.5 * focus), tint: colour,
                 variety: model.seed &+ UInt64(i * 1000 + n))
            var text = g
            text.opacity = min(1, opacity) * min(1, t * 1.6)
            text.addFilter(.shadow(color: colour.opacity(max(focus, boost)), radius: 10 + 14 * boost))
            // A word sung on a drop grows, and stays a bit larger than its neighbours.
            let fontSize = (17 + focus * (17 + 14 * weight(word))) * (1 + boost * (0.35 + 0.65 * focus)) * (0.55 + 0.45 * arrive) * model.textSize
            let shown = model.romanise ? word.latin ?? word.text : word.text
            let label = text.resolve(Text(shown).font(model.typeface.font(fontSize, heavy: boost > 0.5))
                .foregroundColor(.white.opacity(0.6 + 0.4 * focus)))
            let half = min(label.measure(in: size).width / 2 + 8, size.width / 2)  // long words stay on screen
            text.draw(label, at: CGPoint(x: min(max(p.x, half), size.width - half), y: p.y + 22 + fontSize / 2))
        }
    }

    /// Three dots that fill up while nobody sings for a long stretch.
    private func interlude(_ g: GraphicsContext, _ size: CGSize, at now: Double) {
        let lines = model.lines
        guard let next = lines.first(where: { $0.words[0].start > now }) else { return }
        let from = lines.last { $0.words[0].start <= now }.map { $0.words.last!.start + $0.words.last!.duration } ?? 0
        let gap = next.words[0].start - from
        guard gap >= 7, now > from else { return }
        for k in 0..<3 {
            let lit = min(1, max(0, (now - from) / gap * 3 - Double(k)))
            let p = CGPoint(x: size.width / 2 + Double(k - 1) * 26, y: size.height - 130)
            glow(g, p, 4 + 6 * lit, model.tint.opacity(0.25 + 0.75 * lit))
        }
    }

    /// Flies from the current star to the next and lands exactly when that word starts.
    private func comet(_ g: GraphicsContext, _ size: CGSize, at now: Double, line i: Int) {
        let lines = model.lines
        let words = lines[i].words
        let from = words.lastIndex { $0.start <= now }!
        let here = shape(i, size)
        let next: (start: Double, point: CGPoint, bend: Double)
        if from + 1 < words.count {
            next = (words[from + 1].start, here.points[from + 1], here.bends[from + 1])
        } else if i + 1 < lines.count {
            next = (lines[i + 1].words[0].start, shape(i + 1, size).points[0], 0.15)
        } else { return }
        let flight = min(0.45, next.start - words[from].start)
        let t = (now - (next.start - flight)) / flight
        guard t > 0, t < 1 else { return }
        for k in 0..<40 {
            let tail = t - Double(k) * 0.009
            if tail < 0 { break }
            let fade = 1 - Double(k) / 40
            glow(g, along(here.points[from], next.point, next.bend, tail * tail * (3 - 2 * tail)), 3 + 9 * fade,
                 (k == 0 ? Color.white : tint(i, from)).opacity(fade))
        }
    }
}

struct SkyView: View {
    @ObservedObject var model: Model
    let listener: BeatListener

    var body: some View {
        // Paused, only the moving backgrounds still need frames.
        let drifting = model.background == .nebula || model.background == .aurora
        TimelineView(.animation(minimumInterval: model.isPlaying ? 1.0 / 30 : drifting ? 0.1 : 0.5)) { context in
            let _ = model.hear(model.beatOn ? listener.level : 0, at: model.lyricTime(at: context.date))
            SkyCanvas(model: model, date: context.date)
        }
        .ignoresSafeArea()
    }
}
