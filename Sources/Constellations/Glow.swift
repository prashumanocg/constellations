import AppKit

struct GlowStyle: Equatable {
    static let rainbow = [0xff5c8a, 0xffd23f, 0x4ade80, 0x38bdf8, 0xc084fc]

    var rotating = true
    var traveller = Traveller.light
    var size = 0.45
    var thickness = 22.0  // of the light, on a 1300 wide screen
    var softness = 0.7    // 0 is a solid band, 1 is all haze
    var colours = [0xffc866]  // one, or several blended round the screen
}

/// The light round the screen edge and whatever travels along it. The light is a ring of small tiles
/// drawn once; each frame only changes how bright they are and moves the traveller, which the GPU does cheaply.
final class GlowView: NSView {
    var beat: (() -> Double)?  // 0...1 from the audio, nil when the glow ignores it

    private var style = GlowStyle()
    private var built = CGSize.zero
    private var band = CALayer()
    private var tiles: [(layer: CALayer, at: CGFloat)] = []  // `at`: distance round the screen
    private var rider = CALayer()
    private var joints: [[CALayer]] = []  // the three thirds of each laburnum cluster
    private var shape: CAShapeLayer?
    private var lamp: CALayer?  // the glow of "Just light"
    private var petals: CAEmitterLayer?
    private var dots: [Int: CGImage] = [:]  // lamp pictures by place round the screen
    private var link: CADisplayLink?
    private var time = 0.0, head = 0.0, lean = 0.0, level = 1.0, last = 0.0

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private var unit: CGFloat { bounds.width / 1300 }  // everything is sized for a 1300 wide screen, then scaled
    private var sizing: CGFloat { style.size / 0.45 }
    private var depth: CGFloat { max(2, (style.thickness * unit).rounded()) }
    private var perimeter: CGFloat { 2 * (bounds.width + bounds.height) }

    func show(_ new: GlowStyle) {
        guard new != style || bounds.size != built else { return }
        style = new
        rebuild()
    }

    override func layout() {
        super.layout()
        if bounds.size != built { rebuild() }
    }

    func animate(_ on: Bool) {
        if on, link == nil {
            let link = displayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        } else if !on {
            link?.invalidate()
            link = nil
            last = 0
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        step(last == 0 ? 0 : min(0.05, link.timestamp - last))
        last = link.timestamp
    }

    func step(_ seconds: Double) {
        time += seconds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        place(seconds)
        CATransaction.commit()
    }

    private func rebuild() {
        built = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
        tiles = []; joints = []; dots = [:]; shape = nil; lamp = nil; petals = nil
        guard bounds.width > 0, bounds.height > 0 else { return }
        buildBand()
        if style.rotating {
            if style.traveller == .laburnum { buildPetals() }
            buildRider()
        }
        place(0)
    }

    /// The colour `fraction` of the way round, blending from each chosen colour to the next.
    static func blend(_ colours: [Int], at fraction: CGFloat) -> CGColor {
        let x = fraction * CGFloat(colours.count), i = Int(x) % colours.count, f = x - x.rounded(.down)
        let a = colours[i], b = colours[(i + 1) % colours.count]
        func mix(_ shift: Int) -> CGFloat {
            let from = CGFloat(a >> shift & 255), to = CGFloat(b >> shift & 255)
            return (from + (to - from) * f) / 255
        }
        return CGColor(srgbRed: mix(16), green: mix(8), blue: mix(0), alpha: 1)
    }

    /// A picture of the light, where `inward` says how far into the band a pixel is, 0 at the screen edge.
    private func glowImage(_ width: Int, _ height: Int, _ colour: CGColor, _ inward: (CGFloat, CGFloat) -> CGFloat) -> CGImage {
        let c = canvas(CGFloat(width), CGFloat(height)), solid = 1 - style.softness
        for x in 0..<width {
            for y in 0..<height {
                let d = inward((CGFloat(x) + 0.5) / CGFloat(width), (CGFloat(y) + 0.5) / CGFloat(height))
                let alpha = d <= solid ? 1 : pow(max(0, 1 - (d - solid) / (1 - solid)), 2)
                c.setFillColor(colour.copy(alpha: alpha)!)
                c.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        return c.makeImage()!
    }

    /// Four sides cut into short tiles, plus four corners. Nothing overlaps, so solid light stays even.
    private func buildBand() {
        band = CALayer()
        layer?.addSublayer(band)
        let w = bounds.width, h = bounds.height, t = depth
        var made: [String: CGImage] = [:]
        // In `inward`, x runs left to right and y bottom to top, both 0...1.
        func add(_ frame: CGRect, at distance: CGFloat, side: String, _ pixels: (Int, Int), _ inward: (CGFloat, CGFloat) -> CGFloat) {
            let colour = Self.blend(style.colours, at: distance / perimeter)
            let key = "\(side)\(colour.components!)"
            let image = made[key] ?? glowImage(pixels.0, pixels.1, colour, inward)
            made[key] = image
            let tile = CALayer()
            tile.frame = frame
            tile.contents = image
            band.addSublayer(tile)
            tiles.append((tile, distance))
        }
        /// The stretch of a side between its two corners, in whole points so no seams show.
        func pieces(_ length: CGFloat) -> [(CGFloat, CGFloat)] {
            let span = length - 2 * t, count = max(1, Int((span / 6).rounded(.up)))
            func cut(_ i: Int) -> CGFloat { (t + span * CGFloat(i) / CGFloat(count)).rounded() }
            return (0..<count).map { (cut($0), cut($0 + 1)) }
        }
        for (a, z) in pieces(w) {
            add(CGRect(x: a, y: h - t, width: z - a, height: t), at: (a + z) / 2, side: "top", (1, 48)) { _, y in 1 - y }
            add(CGRect(x: w - z, y: 0, width: z - a, height: t), at: w + h + (a + z) / 2, side: "bottom", (1, 48)) { _, y in y }
        }
        for (a, z) in pieces(h) {
            add(CGRect(x: w - t, y: h - z, width: t, height: z - a), at: w + (a + z) / 2, side: "right", (48, 1)) { x, _ in 1 - x }
            add(CGRect(x: 0, y: a, width: t, height: z - a), at: 2 * w + h + (a + z) / 2, side: "left", (48, 1)) { x, _ in x }
        }
        // Corners are cut into wedges around their inner point, so the fade turns them without a square block.
        // `turn` is 0 where a corner meets the side before it and 1 where it meets the side after.
        let wedges = min(8, max(2, Int((t / 3).rounded(.up)))), pixels = Int(t * (window?.backingScaleFactor ?? 2))  // one to one, or the joins show
        func corner(_ origin: CGPoint, at distance: CGFloat, _ name: String, _ turn: @escaping (CGFloat, CGFloat) -> CGFloat,
                    _ inward: @escaping (CGFloat, CGFloat) -> CGFloat) {
            for i in 0..<wedges {
                let middle = (CGFloat(i) + 0.5) / CGFloat(wedges)
                add(CGRect(origin: origin, size: CGSize(width: t, height: t)), at: distance + (middle * 2 - 1) * t,
                    side: "\(name)\(i)", (pixels, pixels)) { x, y in
                    min(wedges - 1, Int(turn(x, y) / (.pi / 2) * CGFloat(wedges))) == i ? inward(x, y) : 2
                }
            }
        }
        corner(CGPoint(x: w - t, y: h - t), at: w, "ne", { atan2($0, $1) }) { min(1 - $0, 1 - $1) }
        corner(CGPoint(x: w - t, y: 0), at: w + h, "se", { atan2(1 - $1, $0) }) { min(1 - $0, $1) }
        corner(CGPoint(x: 0, y: 0), at: 2 * w + h, "sw", { atan2(1 - $0, 1 - $1) }) { min($0, $1) }
        corner(CGPoint(x: 0, y: h - t), at: 0, "nw", { atan2($1, 1 - $0) }) { min($0, 1 - $1) }
    }

    private func buildPetals() {
        let pixels = unit * sizing * 0.72 * 2
        let cell = CAEmitterCell()
        cell.contents = picture(CGRect(x: 0, y: -6, width: 15, height: 12), pixels: pixels) {
            $0.shade(Laburnum.petal(14, 11), [hex(0xf0a400), hex(0xffe445)], from: .zero, to: CGPoint(x: 14, y: 0))
        }
        cell.scale = 0.5
        cell.birthRate = 5
        cell.lifetime = 3.5
        cell.velocity = 18 * unit
        cell.emissionLongitude = -.pi / 2
        cell.emissionRange = 0.6
        cell.yAcceleration = -6 * unit
        cell.spin = 0.8
        cell.spinRange = 2
        cell.alphaSpeed = -0.28
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: 40 * unit * sizing, height: 0)
        emitter.beginTime = CACurrentMediaTime()  // start empty rather than with a burst
        emitter.emitterCells = [cell]
        petals = emitter
        layer?.addSublayer(emitter)
    }

    /// A layer holding `image` of `area`, which is given with y pointing down.
    private func sprite(_ area: CGRect, _ image: CGImage) -> CALayer {
        let sprite = CALayer()
        sprite.frame = CGRect(x: area.minX, y: -area.maxY, width: area.width, height: area.height)
        sprite.contents = image
        return sprite
    }

    private func buildRider() {
        let traveller = style.traveller
        let pixels = unit * traveller.scale * sizing * (window?.backingScaleFactor ?? 2)
        let colour = Self.blend(style.colours, at: 0)
        rider = CALayer()
        layer?.addSublayer(rider)
        if traveller == .laburnum {
            let cluster = CALayer()
            cluster.position = CGPoint(x: 0, y: 70)  // its middle, not the twig, follows the path
            rider.addSublayer(cluster)
            let top = CGRect(x: -78, y: -45, width: 156, height: 90)
            cluster.addSublayer(sprite(top, picture(top, pixels: pixels, Laburnum.top)))
            for raceme in Laburnum.racemes {
                let third = raceme.length / 3
                var parent = cluster, position = CGPoint(x: raceme.origin.x, y: -raceme.origin.y)
                joints.append((0..<3).map { part in
                    let joint = CALayer()
                    joint.position = position
                    let area = CGRect(x: -48, y: -20, width: 96, height: third + 48)
                    joint.addSublayer(sprite(area, picture(area, pixels: pixels) { Laburnum.draw($0, raceme, part: part) }))
                    // Clusters go over the leaves; lower thirds sit behind upper ones.
                    if part == 0 { parent.addSublayer(joint) } else { parent.insertSublayer(joint, at: 0) }
                    parent = joint
                    position = CGPoint(x: 0, y: -third)
                    return joint
                })
            }
        } else if let outline = traveller.outline {
            var flip = CGAffineTransform(scaleX: 1, y: -1)
            let line = CAShapeLayer()
            line.path = outline.copy(using: &flip)
            line.lineWidth = 6
            line.lineJoin = .round
            line.strokeColor = colour
            line.fillColor = colour.copy(alpha: 0.25)
            line.shadowColor = colour
            line.shadowOpacity = 1
            line.shadowRadius = 8
            line.shadowOffset = .zero
            shape = line
            rider.addSublayer(line)
        } else if traveller == .light {
            let wide = max(26, style.thickness * 2.4)
            let glow = sprite(CGRect(x: -wide / 2, y: -wide / 2, width: wide, height: wide), dot(at: 0))
            lamp = glow
            rider.addSublayer(glow)
            let core = CGRect(x: -wide / 8, y: -wide / 8, width: wide / 4, height: wide / 4)
            rider.addSublayer(sprite(core, picture(core, pixels: pixels) { $0.dot(0, 0, wide / 9, wide / 9, hex(0xffffff)) }))
        } else {
            rider.addSublayer(sprite(traveller.area, picture(traveller.area, pixels: pixels) { traveller.draw($0, colour: colour) }))
        }
    }

    /// A soft round light in the colour found `fraction` of the way round.
    private func dot(at fraction: CGFloat) -> CGImage {
        let step = style.colours.count > 1 ? Int(fraction * 48) % 48 : 0
        if let made = dots[step] { return made }
        let colour = Self.blend(style.colours, at: CGFloat(step) / 48), c = canvas(64, 64)
        let shades = [colour, colour.copy(alpha: 0.5)!, colour.copy(alpha: 0)!] as CFArray
        c.drawRadialGradient(CGGradient(colorsSpace: nil, colors: shades, locations: [0, 0.4, 1])!,
                             startCenter: CGPoint(x: 32, y: 32), startRadius: 0, endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        let made = c.makeImage()!
        dots[step] = made
        return made
    }

    private func wrap(_ distance: CGFloat) -> CGFloat {
        let d = distance.truncatingRemainder(dividingBy: perimeter)
        return d < 0 ? d + perimeter : d
    }

    /// Where the traveller is once it has gone `distance` round, keeping `inset` from each edge.
    /// It reaches each corner exactly when the light does.
    private func along(_ distance: CGFloat, _ inset: NSEdgeInsets) -> CGPoint {
        let w = bounds.width, h = bounds.height, d = wrap(distance)
        let left = inset.left, right = w - inset.right, bottom = inset.bottom, top = h - inset.top
        if d < w { return CGPoint(x: left + (right - left) * d / w, y: top) }
        if d < w + h { return CGPoint(x: right, y: top - (top - bottom) * (d - w) / h) }
        if d < 2 * w + h { return CGPoint(x: right - (right - left) * (d - w - h) / w, y: bottom) }
        return CGPoint(x: left, y: bottom + (top - bottom) * (d - 2 * w - h) / h)
    }

    var riderPosition: CGPoint { rider.position }

    private func place(_ seconds: Double) {
        let target = beat?() ?? 1
        level += (target - level) * (target > level ? 0.4 : 0.15)  // swell, not flash
        band.opacity = Float(beat == nil ? 1 : 0.35 + 0.65 * level)
        guard style.rotating else { return }  // a still ring stays lit

        head += seconds * 120 * unit
        // Light swells up gently from just ahead of the traveller, then fades out behind it.
        let tail = perimeter * 0.22, lead = max(40 * unit, depth), rise = 180 * unit
        for tile in tiles {
            let into = wrap(head + lead - tile.at)  // how far behind the front of the light
            let up = min(1, into / rise), down = max(0, 1 - max(0, into - rise) / tail)
            let light = Float(up * up * (3 - 2 * up) * pow(down, 1.8))
            if tile.layer.opacity != light { tile.layer.opacity = light }
        }

        let traveller = style.traveller
        let gap = traveller == .light ? 0 : 20 * unit * sizing  // the rest of it sinks past the edge
        var inset = NSEdgeInsets(top: gap, left: gap, bottom: gap, right: gap)
        var angle: CGFloat = 0
        if traveller.turns {
            let ahead = along(head + 30 * unit, inset), behind = along(head - 30 * unit, inset)
            angle = atan2(ahead.y - behind.y, ahead.x - behind.x)
        } else if traveller == .sunflower {
            angle = -time * 0.6
        } else if traveller == .lavender {
            angle = sin(time * 1.3) * 0.1
        } else if shape != nil {
            angle = -time * 1.1
        }
        let scale = unit * traveller.scale * sizing * (beat == nil ? 1 : 0.94 + 0.12 * level)

        // A plain shape stays wholly on screen and touches the edge however it is turned.
        if let path = shape?.path {
            var turned = CGAffineTransform(rotationAngle: angle).scaledBy(x: scale, y: scale)
            if let box = path.copy(using: &turned)?.boundingBoxOfPath {
                let line = 3 * scale
                inset = NSEdgeInsets(top: box.maxY + line, left: line - box.minX, bottom: line - box.minY, right: box.maxX + line)
            }
        }
        let here = along(head, inset)
        rider.position = here
        rider.transform = CATransform3DRotate(CATransform3DMakeScale(scale, scale, 1), angle, 0, 0, 1)
        petals?.emitterPosition = here

        if style.colours.count > 1 {
            let fraction = wrap(head) / perimeter
            lamp?.contents = dot(at: fraction)
            if let shape {
                let colour = Self.blend(style.colours, at: fraction)
                shape.strokeColor = colour
                shape.shadowColor = colour
                shape.fillColor = colour.copy(alpha: 0.25)
            }
        }

        if !joints.isEmpty {
            // The clusters trail a little behind the way they are heading.
            let drift = (along(head + 6 * unit, inset).x - along(head - 6 * unit, inset).x) / unit
            lean += (drift * 0.008 - lean) * min(1, seconds * 1.2)
            for (raceme, chain) in zip(Laburnum.racemes, joints) {
                func bend(_ u: CGFloat) -> CGFloat { lean * u + sin(time * 1.4 + raceme.phase - u * 2) * 0.11 * u }
                for (i, joint) in chain.enumerated() {
                    joint.setAffineTransform(CGAffineTransform(rotationAngle: bend(CGFloat(i) / 3) - bend(CGFloat(i + 1) / 3)))
                }
            }
        }
    }

    static func selftest() {
        precondition(blend([0xff0000, 0x0000ff], at: 0.25).components! == [0.5, 0, 0.5, 1])
        let view = GlowView(frame: NSRect(x: 0, y: 0, width: 1440, height: 900))
        for traveller in Traveller.allCases {
            view.show(GlowStyle(traveller: traveller))
            for _ in 0..<400 {
                view.step(0.1)
                precondition(view.bounds.insetBy(dx: -1, dy: -1).contains(view.riderPosition))
            }
            precondition(view.tiles.contains { $0.layer.opacity == 0 })  // not lit all the way round
            let round = view.tiles.sorted { view.wrap($0.at) < view.wrap($1.at) }.map(\.layer.opacity)
            precondition(zip(round, round.dropFirst() + [round[0]]).allSatisfy { abs($0 - $1) < 0.1 })  // no visible steps
            _ = traveller.thumbnail
        }
        view.show(GlowStyle(rotating: false))
        precondition(view.tiles.allSatisfy { $0.layer.opacity == 1 })
    }
}
