import AppKit

/// What travels round the screen edge. All of it is drawn here in code: no image files, no brands.
enum Traveller: String, CaseIterable {
    case light = "Just light", sunflower = "Sunflower", laburnum = "Laburnum", lavender = "Lavender"
    case car = "Racing car", guitar = "Red guitar"
    case circle = "Circle", triangle = "Triangle", square = "Square", star = "Star", hexagon = "Hexagon"

    /// Screen size relative to the drawing, so they all come out about as big as each other.
    var scale: CGFloat {
        switch self {
        case .light: return 1
        case .laburnum: return 0.45
        case .sunflower: return 0.7
        case .guitar: return 0.65
        case .lavender, .car: return 0.8
        default: return 0.85
        }
    }

    /// Cars and guitars point where they are going.
    var turns: Bool { self == .car || self == .guitar }

    /// The area `draw` covers. Drawing coordinates have y pointing down.
    var area: CGRect {
        switch self {
        case .laburnum: return CGRect(x: -78, y: -45, width: 156, height: 240)
        case .sunflower: return CGRect(x: -46, y: -46, width: 92, height: 92)
        case .lavender: return CGRect(x: -30, y: -44, width: 60, height: 88)
        case .car: return CGRect(x: -44, y: -26, width: 88, height: 52)
        case .guitar: return CGRect(x: -60, y: -23, width: 120, height: 46)
        default: return CGRect(x: -42, y: -42, width: 84, height: 84)
        }
    }

    /// Set for the plain shapes only.
    var outline: CGPath? {
        func polygon(_ corners: Int, _ radius: CGFloat, inner: CGFloat? = nil) -> CGPath {
            let path = CGMutablePath(), count = inner == nil ? corners : corners * 2
            path.addLines(between: (0..<count).map { i in
                let a = CGFloat(i) * 2 * .pi / CGFloat(count) - .pi / 2, r = i % 2 == 1 ? inner ?? radius : radius
                return CGPoint(x: cos(a) * r, y: sin(a) * r)
            })
            path.closeSubpath()
            return path
        }
        switch self {
        case .circle: return CGPath(ellipseIn: CGRect(x: -29, y: -29, width: 58, height: 58), transform: nil)
        case .triangle: return polygon(3, 34)
        case .square: return CGPath(rect: CGRect(x: -23, y: -23, width: 46, height: 46), transform: nil)
        case .star: return polygon(5, 36, inner: 15)
        case .hexagon: return polygon(6, 32)
        default: return nil
        }
    }

    func draw(_ c: CGContext, colour: CGColor) {
        switch self {
        case .light:
            c.dot(0, 0, 26, 26, colour.copy(alpha: 0.3)!)
            c.dot(0, 0, 14, 14, colour)
            c.dot(0, 0, 8, 8, hex(0xffffff))
        case .sunflower:
            for i in 0..<16 {
                let a = CGFloat(i) * .pi / 8
                c.dot(cos(a) * 27, sin(a) * 27, 17, 7, hex(i % 2 == 1 ? 0xf6b91c : 0xffd23f), angle: a)
            }
            c.dot(0, 0, 18, 18, hex(0x5a3416))
            for i in 0..<20 {
                let a = CGFloat(i) * 2.4, r = CGFloat(i).squareRoot() * 3.4
                c.dot(cos(a) * r, sin(a) * r, 1.8, 1.8, hex(0x8a5a2b))
            }
        case .laburnum:
            Laburnum.top(c)
            for raceme in Laburnum.racemes {
                for part in (0..<3).reversed() {
                    c.saveGState()
                    c.translateBy(x: raceme.origin.x, y: raceme.origin.y + CGFloat(part) * raceme.length / 3)
                    Laburnum.draw(c, raceme, part: part)
                    c.restoreGState()
                }
            }
        case .lavender:
            for d in [-1.0, 0, 1] as [CGFloat] {
                c.curve((0, 40), (d * 8, 12), (d * 20, -32 + abs(d) * 6), hex(0x6f8f5a), 3)
                for i in 0..<7 {
                    let x = d * (20 - 2 * CGFloat(i)), y = -34 + abs(d) * 6 + CGFloat(i) * 6
                    c.dot(x - 3, y, 4, 5, hex(0xa98be0), angle: -0.5)
                    c.dot(x + 3, y + 2, 4, 5, hex(0x8a68cc), angle: 0.5)
                }
            }
        case .car:
            let red = hex(0xe0201b)
            for (x, y) in [(-30, -23), (-30, 13), (14, -21), (14, 11)] as [(CGFloat, CGFloat)] {
                c.box(x, y, 17, 10, 3, hex(0x2b2b30))
            }
            c.box(-42, -18, 8, 36, 2, red)
            c.box(34, -20, 8, 40, 2, red)
            c.setFillColor(red)
            c.addLines(between: [(-36, -7), (-18, -12), (6, -11), (16, -4), (42, -2), (42, 2), (16, 4), (6, 11), (-18, 12), (-36, 7)]
                .map { CGPoint(x: $0.0, y: $0.1) })
            c.fillPath()
            c.dot(-2, 0, 9, 5, hex(0x111111))
            c.dot(-4, 0, 3.5, 3.5, hex(0xf2f2f2))
            c.box(-34, -1.5, 20, 3, 1, hex(0xffffff))
        case .guitar: ElectricGuitar.draw(c)
        default:
            guard let outline else { return }
            c.addPath(outline)
            c.setFillColor(colour.copy(alpha: 0.25)!)
            c.fillPath()
            c.addPath(outline)
            c.setStrokeColor(colour)
            c.setLineWidth(6)
            c.strokePath()
        }
    }

    /// A small picture for the settings window.
    var thumbnail: CGImage {
        picture(area, pixels: 112 / max(area.width, area.height)) { draw($0, colour: hex(0xffd27a)) }
    }
}

/// A red solid-body electric: two horns, pickguard, three pickups, long fretted neck. Head points right.
enum ElectricGuitar {
    static func draw(_ c: CGContext) {
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: -2, y: 0)  // centres the whole length on the origin
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func shape(_ start: CGPoint, _ curves: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)]) -> CGPath {
            let path = CGMutablePath()
            path.move(to: start)
            for (ax, ay, bx, by, x, y) in curves { path.addCurve(to: point(x, y), control1: point(ax, ay), control2: point(bx, by)) }
            path.closeSubpath()
            return path
        }
        func outline(_ path: CGPath, _ colour: CGColor, _ width: CGFloat) {
            c.addPath(path)
            c.setStrokeColor(colour)
            c.setLineWidth(width)
            c.strokePath()
        }
        func line(_ a: CGPoint, _ b: CGPoint, _ colour: CGColor, _ width: CGFloat) {
            c.setStrokeColor(colour)
            c.setLineWidth(width)
            c.strokeLineSegments(between: [a, b])
        }
        let red = [hex(0xff4a3d), hex(0xd5121b), hex(0x7d060d)], chrome = hex(0xd9dee6), dark = hex(0x17171b)

        let body = shape(point(-56, 0), [
            (-56, -13, -52, -20, -43, -19), (-36, -18, -36, -12, -30, -12), (-25, -12, -24, -16, -18, -16),
            (-12, -16, -9, -20, -2, -20), (-3, -13, -13, -13, -14, -6), (-14, -2, -14, 3, -14, 7),
            (-13, 11, -10, 13, -7, 15), (-12, 19, -18, 14, -23, 13), (-27, 13, -29, 13, -32, 14),
            (-36, 15, -38, 21, -45, 20), (-53, 19, -56, 12, -56, 0)])
        c.shade(body, red, from: point(-40, -20), to: point(-28, 21))
        outline(body, hex(0x4a0308), 1.2)
        c.curve((-52, -9), (-49, -17), (-40, -16.5), hex(0xffffff, 0.55), 1.6)  // gloss

        let guardPlate = shape(point(-15, -7), [
            (-21, -11, -27, -8, -33, -9), (-40, -10, -41, -5, -40, 1), (-39, 8, -34, 7, -28, 9),
            (-22, 11, -15, 10, -11, 13), (-14, 9, -15, 8, -15, 6), (-15, 2, -15, -3, -15, -7)])
        c.addPath(guardPlate)
        c.setFillColor(hex(0xf6f1e4))
        c.fillPath()

        // neck and fingerboard, then frets spaced as on a real one
        c.box(-20, -3.6, 61, 7.2, 1, hex(0xdcab6a))
        let nut: CGFloat = 40, bridge: CGFloat = -43
        func fret(_ n: Int) -> CGFloat { nut - (nut - bridge) * (1 - pow(2, -CGFloat(n) / 12)) }
        for n in 1...21 { line(point(fret(n), -3.6), point(fret(n), 3.6), hex(0x8d929c), 0.7) }
        for n in [3, 5, 7, 9, 12, 15] { c.dot((fret(n) + fret(n - 1)) / 2, 0, 0.9, 0.9, hex(0x3a2412)) }

        for x in [-33, -26.5, -20] as [CGFloat] {
            c.box(x - 1.7, -6.5, 3.4, 13, 1.7, dark)
            for i in 0..<6 { c.dot(x, -3.5 + CGFloat(i) * 1.4, 0.55, 0.55, chrome) }
        }
        c.box(-45, -6, 4.5, 12, 1.2, chrome)
        c.curve((-42, 5), (-34, 7), (-23, 8.5), chrome, 1.1)  // whammy bar
        for (x, y) in [(-41, 13), (-34.5, 11.5)] as [(CGFloat, CGFloat)] {
            c.dot(x, y, 2.3, 2.3, dark)
            c.dot(x, y, 1.4, 1.4, chrome)
        }

        let head = shape(point(40, -3.6), [
            (44, -4, 47, -6, 51, -7.5), (56, -10, 62, -11, 62, -7), (62, -4, 58, -3, 54, -1),
            (50, 1, 49, 4.5, 45, 4.5), (43, 4.5, 41, 3.8, 40, 3.6), (40, 1, 40, -1, 40, -3.6)])
        for i in 0..<6 {  // tuners in a row along the top
            let x = 43 + CGFloat(i) * 3.3, y = -4.6 - CGFloat(i) * 0.9
            line(point(x, y), point(x - 0.6, y - 4), chrome, 1)
            c.dot(x - 0.7, y - 4.6, 1.5, 2, chrome)
        }
        c.shade(head, red, from: point(44, -10), to: point(52, 5))
        outline(head, hex(0x4a0308), 0.9)
        c.box(39.4, -3.7, 1.4, 7.4, 0, hex(0xfaf6ea))

        for i in 0..<6 {
            let t = CGFloat(i) / 5 - 0.5
            line(point(bridge, t * 7), point(nut, t * 5.4), hex(0xeef1f6, 0.85), 0.35)
            let peg = 5 - i
            line(point(nut, t * 5.4), point(43 + CGFloat(peg) * 3.3, -4.6 - CGFloat(peg) * 0.9), hex(0xeef1f6, 0.85), 0.35)
        }
    }
}

/// Indian laburnum: three hanging clusters, each drawn in thirds so it can bend as it sways.
enum Laburnum {
    struct Flower { let u, side, size, turn, tilt, spin: CGFloat, back: Bool }
    struct Raceme { let origin: CGPoint, length, phase: CGFloat, flowers: [Flower], buds: [(u: CGFloat, side: CGFloat, r: CGFloat)] }

    static let racemes: [Raceme] = {
        var seed = 7
        func random() -> CGFloat {
            seed = seed * 16807 % 2147483647
            return CGFloat(seed) / 2147483647
        }
        func cluster(_ x: CGFloat, _ y: CGFloat, _ length: CGFloat, _ count: Int) -> Raceme {
            let flowers = (0..<count).map { i -> Flower in
                let u = pow((CGFloat(i) + random() * 0.6) / CGFloat(count), 0.95) * 0.82
                return Flower(u: u, side: (i % 2 == 1 ? 1 : -1) * (0.3 + random() * 0.7),
                              size: (0.34 - 0.17 * u) * (0.85 + random() * 0.3), turn: (random() - 0.5) * 1.4,
                              tilt: 0.65 + random() * 0.35, spin: random() * 2 * .pi, back: i % 3 == 2)
            }
            var buds: [(u: CGFloat, side: CGFloat, r: CGFloat)] = []
            for i in 0..<14 {
                let step = CGFloat(i) / 14
                let side: CGFloat = i % 2 == 1 ? 1 : -1
                buds.append((u: 0.8 + step * 0.2, side: side * (0.5 + random() * 0.5), r: 0.34 - 0.2 * step))
            }
            return Raceme(origin: CGPoint(x: x, y: y), length: length, phase: random() * 6, flowers: flowers, buds: buds)
        }
        return [cluster(-30, 8, 112, 24), cluster(34, 4, 128, 28), cluster(2, 12, 170, 40)]
    }()

    /// The leaves and the twig the clusters hang from.
    static func top(_ c: CGContext) {
        let leaves: [(CGFloat, CGFloat, CGFloat, CGFloat)] =
            [(-6, 2, 2.75, 0.5), (-4, -2, 3.5, 0.42), (6, 0, 0.35, 0.52), (4, -4, -0.4, 0.4), (-2, -4, -1.9, 0.32)]
        for (x, y, angle, size) in leaves {
            c.saveGState()
            c.translateBy(x: x, y: y)
            c.rotate(by: angle)
            c.scaleBy(x: size, y: size)
            let leaf = CGMutablePath()
            leaf.move(to: .zero)
            leaf.addCurve(to: CGPoint(x: 120, y: 0), control1: CGPoint(x: 28, y: -34), control2: CGPoint(x: 86, y: -30))
            leaf.addCurve(to: .zero, control1: CGPoint(x: 86, y: 30), control2: CGPoint(x: 28, y: 34))
            c.shade(leaf, [hex(0x86bf52), hex(0x2f6a2c)], from: CGPoint(x: 0, y: -28), to: CGPoint(x: 60, y: 28))
            c.curve((0, 0), (60, -3), (116, 0), hex(0xd2eba0, 0.55), 1.3)
            c.restoreGState()
        }
        c.curve((-34, 8), (-4, -16), (38, 4), hex(0x6d7d33), 3.4)
    }

    /// One third of a cluster, with the top of that third at the origin.
    static func draw(_ c: CGContext, _ raceme: Raceme, part: Int) {
        let third = raceme.length / 3
        func height(_ u: CGFloat) -> CGFloat { u * raceme.length - CGFloat(part) * third }
        func belongs(_ u: CGFloat) -> Bool { min(2, Int(u * 3)) == part }
        c.curve((0, 0), (0, third / 2), (0, third), hex(0x8a9a3e), 2.6 - 0.8 * CGFloat(part))

        let flowers = raceme.flowers.filter { belongs($0.u) }
        for f in flowers.filter(\.back) + flowers.filter({ !$0.back }).reversed() {
            c.saveGState()
            c.translateBy(x: (25 - 17 * f.u) * f.side * (f.back ? 0.7 : 1), y: height(f.u) + 7 + abs(f.side) * 3)
            c.rotate(by: f.turn)
            c.scaleBy(x: f.size, y: f.size * f.tilt)
            flower(c, spin: f.spin, back: f.back)
            c.restoreGState()
        }
        for bud in raceme.buds where belongs(bud.u) {
            let x = bud.side * 21 * (1.15 - bud.u), y = height(bud.u) + 4
            c.dot(x, y, 11 * bud.r, 13 * bud.r, hex(0xc9b020))
            c.dot(x - 3 * bud.r, y - 3 * bud.r, 5 * bud.r, 6 * bud.r, hex(0xfff09a))
        }
    }

    static func petal(_ length: CGFloat, _ width: CGFloat) -> CGPath {
        let p = CGMutablePath(), l = length, w = width
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: l * 0.8, y: -w * 0.52), control1: CGPoint(x: l * 0.25, y: -w * 0.12), control2: CGPoint(x: l * 0.45, y: -w * 0.7))
        p.addCurve(to: CGPoint(x: l * 0.82, y: w * 0.5), control1: CGPoint(x: l * 1.1, y: -w * 0.34), control2: CGPoint(x: l * 1.04, y: w * 0.34))
        p.addCurve(to: .zero, control1: CGPoint(x: l * 0.45, y: w * 0.7), control2: CGPoint(x: l * 0.25, y: w * 0.12))
        p.closeSubpath()
        return p
    }

    private static func flower(_ c: CGContext, spin: CGFloat, back: Bool) {
        let colours = back ? [hex(0xa86500), hex(0xd79c05), hex(0xe8bd1c)]
            : [hex(0xe08a00), hex(0xffcd10), hex(0xffe445), hex(0xfff185)]
        for i in 0..<5 {
            let length: CGFloat = (i == 0 ? 30 : 38) + CGFloat((i * 3) % 8), width: CGFloat = 30 + CGFloat((i * 5) % 7)
            c.saveGState()
            c.rotate(by: spin + CGFloat(i) * 2 * .pi / 5)
            let path = petal(length, width)
            c.shade(path, colours, from: .zero, to: CGPoint(x: length, y: 0))
            c.addPath(path)
            c.setStrokeColor(hex(0xa06400, 0.35))
            c.setLineWidth(0.8)
            c.strokePath()
            c.restoreGState()
        }
        for i in 0..<3 {  // the long curled stamens
            let x = CGFloat(i - 1) * 9, end = CGPoint(x: x + 24, y: 26 + CGFloat(i) * 4)
            c.move(to: .zero)
            c.addCurve(to: end, control1: CGPoint(x: x, y: 18), control2: CGPoint(x: x + 16, y: 40))
            c.setStrokeColor(hex(0xd9a514))
            c.setLineWidth(1.8)
            c.strokePath()
            c.dot(end.x, end.y, 3.6, 2, hex(0x8a5a06), angle: -0.6)
        }
    }
}

func hex(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: alpha)
}

/// A clear bitmap, `width` by `height` pixels.
func canvas(_ width: CGFloat, _ height: CGFloat) -> CGContext {
    CGContext(data: nil, width: max(1, Int(width.rounded(.up))), height: max(1, Int(height.rounded(.up))), bitsPerComponent: 8,
              bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

/// An image of `area`, drawn with y pointing down, at `pixels` to a unit.
func picture(_ area: CGRect, pixels: CGFloat, _ draw: (CGContext) -> Void) -> CGImage {
    let c = canvas(area.width * pixels, area.height * pixels)
    c.translateBy(x: 0, y: CGFloat(c.height))
    c.scaleBy(x: pixels, y: -pixels)
    c.translateBy(x: -area.minX, y: -area.minY)
    draw(c)
    return c.makeImage()!
}

extension CGContext {
    func dot(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ colour: CGColor, angle: CGFloat = 0) {
        saveGState()
        translateBy(x: x, y: y)
        rotate(by: angle)
        setFillColor(colour)
        fillEllipse(in: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2))
        restoreGState()
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ corner: CGFloat, _ colour: CGColor) {
        setFillColor(colour)
        addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: corner, cornerHeight: corner, transform: nil))
        fillPath()
    }

    func curve(_ from: (CGFloat, CGFloat), _ control: (CGFloat, CGFloat), _ to: (CGFloat, CGFloat), _ colour: CGColor, _ width: CGFloat) {
        setStrokeColor(colour)
        setLineWidth(width)
        setLineCap(.round)
        move(to: CGPoint(x: from.0, y: from.1))
        addQuadCurve(to: CGPoint(x: to.0, y: to.1), control: CGPoint(x: control.0, y: control.1))
        strokePath()
    }

    func shade(_ path: CGPath, _ colours: [CGColor], from: CGPoint, to: CGPoint) {
        saveGState()
        addPath(path)
        clip()
        drawLinearGradient(CGGradient(colorsSpace: nil, colors: colours as CFArray, locations: nil)!,
                           start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        restoreGState()
    }
}
