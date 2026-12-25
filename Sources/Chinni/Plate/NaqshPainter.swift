import Accelerate
import ChinniCore
import CoreGraphics

/// The paints of a plate. `bare` is the porcelain itself.
enum Ink: Int { case main, second, third, gold, bare }

/// One Mac's ornament as pictures the plate shader puts under its glaze: what is always there, what grows while the Mac stays clean,
/// and when each spot of it appears. Painted once, so that a rich drawing costs nothing afterwards.
struct NaqshArt: Sendable {
    let side: Int
    /// Three inks, and the gold that comes last.
    let base: [UInt8]
    /// Leaves in two inks, where they cover the base, and when the gold begins.
    let leaves: [UInt8]
    /// Flowers in three inks, and where they cover the leaves.
    let flowers: [UInt8]
    /// When leaves appear at each spot (0...1 of the bloom) and when the leaf it belongs to begins, then the same for flowers.
    let birth: [UInt8]
    /// Every moment at which a leaf or a flower begins.
    let starts: [Double]
}

/// Paper with four inks. A new shape covers whatever lay under it, whichever ink that was.
private final class Sheet {
    let side: Int
    let planes: [CGContext]
    /// The planes after these are for other uses.
    let inks: Int

    init(_ side: Int, inks: Int = 3) {
        self.side = side
        self.inks = inks
        planes = (0..<4).map { _ in
            let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            c.setFillColor(gray: 0, alpha: 1)
            c.fill(CGRect(x: 0, y: 0, width: side, height: side))
            // The plate is a circle of radius 1 around the origin, y upwards.
            c.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
            c.scaleBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
            return c
        }
    }

    func paint(_ path: CGPath, _ ink: Ink) {
        for (i, c) in planes.prefix(inks).enumerated() { Self.fill(c, path, i == ink.rawValue ? 1 : 0) }
    }
    static func fill(_ c: CGContext, _ path: CGPath, _ gray: CGFloat) {
        c.setFillColor(gray: gray, alpha: 1)
        c.addPath(path)
        c.fillPath()
    }

    var bytes: [UInt8] {
        var out = [UInt8](repeating: 0, count: side * side * planes.count)
        for (i, c) in planes.enumerated() {
            let from = c.data!.assumingMemoryBound(to: UInt8.self), n = planes.count
            out.withUnsafeMutableBufferPointer { to in
                // Interleaves one plane; vDSP is quick also in a debug build.
                var row = [Float](repeating: 0, count: side)
                for y in 0..<side {
                    vDSP_vfltu8(from + y * side, 1, &row, 1, vDSP_Length(side))
                    vDSP_vfixu8(&row, 1, to.baseAddress! + y * side * n + i, vDSP_Stride(n), vDSP_Length(side))
                }
            }
        }
        return out
    }
}

/// Small differences between one petal and the next, the same every time.
private struct Hand {
    var state: UInt64
    mutating func next() -> CGFloat {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return CGFloat((z ^ (z >> 31)) >> 11) / CGFloat(1 << 53)
    }
    mutating func between(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
}

final class NaqshPainter {
    private let n: Naqsh
    private let base: Sheet, leaves: Sheet, flowers: Sheet, birth: Sheet
    private var hand: Hand
    private var starts: Set<Double> = []
    private let side: Int

    static func paint(_ n: Naqsh, side: Int) -> NaqshArt {
        let p = NaqshPainter(n, side: side)
        p.paintBase()
        p.paintGrowth()
        return NaqshArt(side: side, base: p.base.bytes, leaves: p.leaves.bytes, flowers: p.flowers.bytes, birth: p.birth.bytes, starts: p.starts.sorted())
    }

    private init(_ n: Naqsh, side: Int) {
        self.n = n
        self.side = side
        base = Sheet(side)
        leaves = Sheet(side, inks: 2)
        flowers = Sheet(side)
        birth = Sheet(side)
        hand = Hand(state: n.hand)
    }

    // MARK: Places

    static let well: CGFloat = 0.476
    static let wall = (from: CGFloat(0.514), to: CGFloat(0.688))
    static let rim = (from: CGFloat(0.734), to: CGFloat(0.940))
    private let wallMiddle: CGFloat = 0.601, rimMiddle: CGFloat = 0.837

    /// How many big motifs stand on the rim: enough to be a garland, few enough to be read.
    private var rimCount: Int {
        let wide = n.rim == .paxta || n.rim == .qochqor || n.rim == .atirgul
        return switch n.fold { case 7: 14; case 8: wide ? 12 : 16; case 9: wide ? 12 : 18; case 10: wide ? 14 : 20; case 11: wide ? 11 : 16; default: wide ? 12 : 18 }
    }
    private var wallCount: Int { rimCount }

    // MARK: Shapes

    private typealias P = CGPoint

    private func path(_ make: (CGMutablePath) -> Void) -> CGPath { let p = CGMutablePath(); make(p); return p }

    /// A leaf from the origin to its tip, leaning to one side.
    private func leaf(_ length: CGFloat, _ width: CGFloat, lean: CGFloat = 0) -> CGPath {
        path {
            $0.move(to: .zero)
            $0.addCurve(to: P(x: lean, y: length), control1: P(x: width * 0.72 - lean * 0.15, y: length * 0.22), control2: P(x: width * 0.55 + lean * 0.55, y: length * 0.72))
            $0.addCurve(to: .zero, control1: P(x: -width * 0.55 + lean * 0.55, y: length * 0.72), control2: P(x: -width * 0.72 - lean * 0.15, y: length * 0.22))
            $0.closeSubpath()
        }
    }
    private func dot(_ r: CGFloat, at p: CGPoint = .zero) -> CGPath { CGPath(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r), transform: nil) }

    /// A brush stroke along points, thick or thin as `width` says.
    private func brush(_ points: [CGPoint], _ width: (CGFloat) -> CGFloat) -> CGPath {
        guard points.count > 1 else { return CGMutablePath() }
        var left: [CGPoint] = [], right: [CGPoint] = []
        for (i, p) in points.enumerated() {
            let a = points[max(0, i - 1)], b = points[min(points.count - 1, i + 1)]
            let d = max(1e-6, hypot(b.x - a.x, b.y - a.y)), w = width(CGFloat(i) / CGFloat(points.count - 1)) / 2
            let nx = -(b.y - a.y) / d * w, ny = (b.x - a.x) / d * w
            left.append(P(x: p.x + nx, y: p.y + ny))
            right.append(P(x: p.x - nx, y: p.y - ny))
        }
        return path {
            $0.addLines(between: left + right.reversed())
            $0.closeSubpath()
            for (p, t) in [(points[0], CGFloat(0)), (points[points.count - 1], 1)] where width(t) > 0.002 { $0.addPath(dot(width(t) / 2, at: p)) }
        }
    }
    /// A curl that winds in from `from` towards `centre`.
    private func curl(centre: CGPoint, radius: CGFloat, start: CGFloat, turns: CGFloat, end: CGFloat = 0.16, steps: Int = 40) -> [CGPoint] {
        (0...steps).map { i in
            let t = CGFloat(i) / CGFloat(steps), a = start + turns * 2 * .pi * t, r = radius * (1 - (1 - end) * pow(t, 0.85))
            return P(x: centre.x + r * cos(a), y: centre.y + r * sin(a))
        }
    }
    private func arc(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, steps: Int = 18) -> [CGPoint] {
        (0...steps).map { i in
            let t = CGFloat(i) / CGFloat(steps), s = 1 - t
            return P(x: s * s * a.x + 2 * s * t * c.x + t * t * b.x, y: s * s * a.y + 2 * s * t * c.y + t * t * b.y)
        }
    }

    private func moved(_ p: CGPath, _ x: CGFloat = 0, _ y: CGFloat = 0, scale: CGFloat = 1, turn: CGFloat = 0, flip: Bool = false) -> CGPath {
        var t = CGAffineTransform(translationX: x, y: y).rotated(by: turn).scaledBy(x: flip ? -scale : scale, y: scale)
        return p.copy(using: &t) ?? p
    }
    private func joined(_ all: [CGPath]) -> CGPath { path { for p in all { $0.addPath(p) } } }
    private func outline(_ p: CGPath, _ width: CGFloat) -> CGPath { p.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 2) }
    /// Never filled as one path: where a shape and its outline run in opposite directions they would cancel out.
    private func swollen(_ p: CGPath, by width: CGFloat) -> CGPath { p.union(outline(p, width * 2)) }

    /// Bends a strip round the plate: x runs along the circle of `radius`, y outwards from it.
    private func bent(_ p: CGPath, turn: CGFloat, radius: CGFloat) -> CGPath {
        func place(_ q: CGPoint) -> CGPoint { let a = turn + q.x / radius, r = radius + q.y; return P(x: sin(a) * r, y: cos(a) * r) }
        let out = CGMutablePath()
        p.applyWithBlock { e in
            let q = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: out.move(to: place(q[0]))
            case .addLineToPoint: out.addLine(to: place(q[0]))
            case .addQuadCurveToPoint: out.addQuadCurve(to: place(q[1]), control: place(q[0]))
            case .addCurveToPoint: out.addCurve(to: place(q[2]), control1: place(q[0]), control2: place(q[1]))
            case .closeSubpath: out.closeSubpath()
            @unknown default: break
            }
        }
        return out
    }
    /// The same shape `count` times round the plate.
    private func round(_ p: CGPath, _ count: Int, radius: CGFloat, shift: CGFloat = 0, mirrored: Bool = false) -> CGPath {
        let other = mirrored ? moved(p, flip: true) : p
        return joined((0..<count).map { bent($0 % 2 == 0 ? p : other, turn: (CGFloat($0) + shift) / CGFloat(count) * 2 * .pi, radius: radius) })
    }
    private func paintRing(_ r: CGFloat, _ width: CGFloat, _ ink: Ink) { base.paint(outline(dot(r), width), ink) }

    // MARK: What is always there

    /// On a painted ground light and dark change places.
    private var isInverse = false
    private func ink(_ i: Ink) -> Ink {
        guard isInverse else { return i }
        return switch i { case .main: .bare; case .bare: .main; case .second: .third; default: i }
    }
    private func put(_ p: CGPath, _ i: Ink) { base.paint(p, ink(i)) }
    private func ground(_ from: CGFloat, _ to: CGFloat) {
        base.paint(outline(dot((from + to) / 2), to - from), .main)
        isInverse = true
    }

    private func paintBase() {
        if n.ground == .well { base.paint(dot(Self.well), .main); isInverse = true }
        paintWell()
        paintHeart()
        isInverse = false
        if n.ground == .wall { ground(Self.wall.from - 0.006, Self.wall.to + 0.006) }
        paintWall()
        isInverse = false
        if n.ground == .rim { ground(Self.rim.from - 0.006, Self.rim.to + 0.006) }
        paintRim()
        isInverse = false
        paintEdges()
    }

    private func paintEdges() {
        paintRing(0.490, 0.0115, .main)
        paintRing(0.505, 0.0034, .main)
        paintRing(0.699, 0.0034, .main)
        paintRing(0.714, 0.0110, .main)
        paintRing(0.951, 0.0042, .main)
        // The lip itself is painted by the shader, which knows its waves.
        let m = rimCount * 6, step = 2 * CGFloat.pi * 0.727 / CGFloat(m)
        let isDark = n.ground == .rim
        isInverse = isDark
        switch n.edge {
        case .line: put(outline(dot(0.7265), 0.0030), .second)
        case .beads: put(round(dot(0.0056), m, radius: 0.7285), .main)
        case .teeth:
            put(round(path { $0.addLines(between: [P(x: -step * 0.36, y: -0.008), P(x: step * 0.36, y: -0.008), P(x: 0, y: 0.010)]); $0.closeSubpath() }, m, radius: 0.729), .main)
            put(round(path { $0.addLines(between: [P(x: -step * 0.36, y: 0.009), P(x: step * 0.36, y: 0.009), P(x: 0, y: -0.009)]); $0.closeSubpath() }, m, radius: 0.940), .main)
        case .scallops:
            let w = 2 * CGFloat.pi * 0.94 / CGFloat(m)
            put(round(brush(arc(P(x: -w / 2, y: 0.008), P(x: 0, y: -0.018), P(x: w / 2, y: 0.008)), { _ in 0.0034 }), m, radius: 0.940), .main)
        }
        isInverse = false
    }

    // MARK: The rim

    private func paintRim() {
        let c = rimCount, r = rimMiddle
        // Room along the rim for one motif and its neighbour's half.
        let room = 2 * CGFloat.pi * r / CGFloat(c)
        let size = min(0.168, room * 0.80)
        for part in rimMotif(size) { put(round(part.path, c, radius: r, mirrored: part.leans), part.ink) }
        for part in betweenMotif(min(0.13, room * 0.42)) { put(round(part.path, c, radius: r, shift: 0.5), part.ink) }
    }

    private struct Part { var path: CGPath, ink: Ink, leans = false }

    /// The motif that gives the plate its name, `s` high, around the origin.
    private func rimMotif(_ s: CGFloat) -> [Part] {
        func at(_ p: CGPath) -> CGPath { moved(p, scale: s) }
        let line: CGFloat = 0.0062 / s
        switch n.rim {
        case .bodom:
            let drop = path {
                $0.move(to: P(x: 0, y: -0.50))
                $0.addCurve(to: P(x: 0.34, y: -0.13), control1: P(x: 0.20, y: -0.50), control2: P(x: 0.34, y: -0.35))
                $0.addCurve(to: P(x: 0.05, y: 0.27), control1: P(x: 0.34, y: 0.06), control2: P(x: 0.12, y: 0.12))
                $0.addCurve(to: P(x: 0.22, y: 0.50), control1: P(x: 0.00, y: 0.40), control2: P(x: 0.08, y: 0.52))
                $0.addCurve(to: P(x: -0.22, y: 0.16), control1: P(x: 0.00, y: 0.55), control2: P(x: -0.17, y: 0.40))
                $0.addCurve(to: P(x: -0.34, y: -0.16), control1: P(x: -0.26, y: 0.02), control2: P(x: -0.34, y: -0.04))
                $0.addCurve(to: P(x: 0, y: -0.50), control1: P(x: -0.34, y: -0.36), control2: P(x: -0.20, y: -0.50))
                $0.closeSubpath()
            }
            let inner = moved(drop, 0, -0.085, scale: 0.60)
            return [Part(path: at(drop), ink: .main, leans: true), Part(path: at(drop.subtracting(outline(drop, line * 2.3))), ink: .bare, leans: true), Part(path: at(inner), ink: .main, leans: true),
                    Part(path: at(moved(leaf(0.34, 0.20), 0, -0.34)), ink: .third, leans: true),
                    Part(path: at(joined([-0.20, 0, 0.20].map { dot(0.030, at: P(x: $0, y: -0.60)) })), ink: .second)]
        case .anor:
            let body = path {
                $0.move(to: P(x: 0.08, y: 0.20))
                $0.addCurve(to: P(x: 0.33, y: -0.12), control1: P(x: 0.23, y: 0.18), control2: P(x: 0.33, y: 0.04))
                $0.addCurve(to: P(x: 0, y: -0.42), control1: P(x: 0.33, y: -0.31), control2: P(x: 0.17, y: -0.42))
                $0.addCurve(to: P(x: -0.33, y: -0.12), control1: P(x: -0.17, y: -0.42), control2: P(x: -0.33, y: -0.31))
                $0.addCurve(to: P(x: -0.08, y: 0.20), control1: P(x: -0.33, y: 0.04), control2: P(x: -0.23, y: 0.18))
                $0.closeSubpath()
            }
            let crown = path {
                $0.move(to: P(x: -0.085, y: 0.17))
                $0.addQuadCurve(to: P(x: -0.20, y: 0.46), control: P(x: -0.10, y: 0.31))
                $0.addQuadCurve(to: P(x: -0.065, y: 0.35), control: P(x: -0.12, y: 0.42))
                $0.addQuadCurve(to: P(x: 0, y: 0.52), control: P(x: -0.03, y: 0.42))
                $0.addQuadCurve(to: P(x: 0.065, y: 0.35), control: P(x: 0.03, y: 0.42))
                $0.addQuadCurve(to: P(x: 0.20, y: 0.46), control: P(x: 0.12, y: 0.42))
                $0.addQuadCurve(to: P(x: 0.085, y: 0.17), control: P(x: 0.10, y: 0.31))
                $0.closeSubpath()
            }
            let window = moved(leaf(0.46, 0.44), 0, -0.36)
            let seeds = joined([(0, -0.27), (-0.075, -0.18), (0.075, -0.18), (0, -0.13), (-0.055, -0.055), (0.055, -0.055), (0, 0.01)].map { dot(0.036, at: P(x: $0.0, y: $0.1)) })
            let leaves = joined([moved(leaf(0.30, 0.17, lean: 0.06), 0.10, -0.44, turn: -1.25), moved(leaf(0.30, 0.17, lean: -0.06), -0.10, -0.44, turn: 1.25)])
            return [Part(path: at(body), ink: .main), Part(path: at(crown), ink: .main), Part(path: at(window), ink: .bare), Part(path: at(seeds), ink: .third), Part(path: at(leaves), ink: .second)]
        case .qalampir:
            let body = path {
                $0.move(to: P(x: -0.16, y: 0.25))
                $0.addCurve(to: P(x: 0.30, y: -0.50), control1: P(x: -0.27, y: -0.12), control2: P(x: 0.00, y: -0.42))
                $0.addCurve(to: P(x: 0.17, y: 0.25), control1: P(x: 0.13, y: -0.26), control2: P(x: 0.26, y: -0.02))
                $0.addQuadCurve(to: P(x: -0.16, y: 0.25), control: P(x: 0.0, y: 0.35))
                $0.closeSubpath()
            }
            let shine = brush(arc(P(x: -0.07, y: 0.16), P(x: -0.13, y: -0.12), P(x: 0.10, y: -0.34)), { 0.055 * sin(.pi * min(1, $0 * 0.9 + 0.08)) })
            let cap = path {
                $0.move(to: P(x: -0.22, y: 0.20))
                $0.addQuadCurve(to: P(x: 0, y: 0.42), control: P(x: -0.15, y: 0.38))
                $0.addQuadCurve(to: P(x: 0.23, y: 0.20), control: P(x: 0.16, y: 0.38))
                $0.addQuadCurve(to: P(x: 0.10, y: 0.27), control: P(x: 0.17, y: 0.27))
                $0.addQuadCurve(to: P(x: 0.0, y: 0.18), control: P(x: 0.04, y: 0.25))
                $0.addQuadCurve(to: P(x: -0.09, y: 0.27), control: P(x: -0.03, y: 0.25))
                $0.addQuadCurve(to: P(x: -0.22, y: 0.20), control: P(x: -0.16, y: 0.27))
                $0.closeSubpath()
            }
            let stem = brush(arc(P(x: 0, y: 0.38), P(x: 0.00, y: 0.50), P(x: -0.13, y: 0.54)), { 0.055 - 0.015 * $0 })
            return [Part(path: at(body), ink: .main, leans: true), Part(path: at(shine), ink: .bare, leans: true), Part(path: at(swollen(cap, by: line * 0.8)), ink: .bare, leans: true),
                    Part(path: at(cap), ink: .second, leans: true), Part(path: at(stem), ink: .second, leans: true)]
        case .lola:
            let outer = path {
                $0.move(to: P(x: 0, y: -0.10))
                $0.addCurve(to: P(x: -0.29, y: 0.47), control1: P(x: -0.33, y: -0.10), control2: P(x: -0.31, y: 0.22))
                $0.addCurve(to: P(x: 0, y: 0.06), control1: P(x: -0.17, y: 0.38), control2: P(x: -0.05, y: 0.26))
                $0.closeSubpath()
            }
            let middle = moved(leaf(0.50, 0.30), 0, 0.01)
            let stem = brush(arc(P(x: 0, y: -0.12), P(x: 0.03, y: -0.30), P(x: 0, y: -0.52)), { _ in 0.045 })
            let leaves = joined([moved(leaf(0.42, 0.17, lean: 0.12), 0.01, -0.50, turn: -0.62), moved(leaf(0.42, 0.17, lean: -0.12), -0.01, -0.50, turn: 0.62)])
            return [Part(path: at(leaves), ink: .second), Part(path: at(stem), ink: .main), Part(path: at(joined([outer, moved(outer, flip: true)])), ink: .main),
                    Part(path: at(swollen(middle, by: line)), ink: .bare), Part(path: at(middle), ink: .third)]
        case .qochqor:
            let horn = brush([P(x: 0, y: -0.50), P(x: 0.005, y: -0.34), P(x: 0.02, y: -0.18), P(x: 0.05, y: -0.04)] + curl(centre: P(x: 0.29, y: 0.12), radius: 0.24, start: .pi * 1.02, turns: -1.28, end: 0.22), { t in 0.115 - 0.060 * t })
            let bud = moved(leaf(0.40, 0.26), 0, 0.14)
            let feet = joined([moved(leaf(0.28, 0.16, lean: 0.05), 0.03, -0.46, turn: -1.05), moved(leaf(0.28, 0.16, lean: -0.05), -0.03, -0.46, turn: 1.05)])
            return [Part(path: at(joined([horn, moved(horn, flip: true)])), ink: .main), Part(path: at(bud), ink: .third), Part(path: at(feet), ink: .second),
                    Part(path: at(joined([dot(0.05, at: P(x: 0.29, y: 0.12)), dot(0.05, at: P(x: -0.29, y: 0.12))])), ink: .third)]
        case .atirgul:
            return rosette(0.47, petals: 8, line: line).map { Part(path: at($0.path), ink: $0.ink) }
        case .paxta:
            let lobes = [P(x: 0, y: 0.21), P(x: -0.20, y: 0.07), P(x: 0.20, y: 0.07), P(x: -0.10, y: -0.11), P(x: 0.10, y: -0.11)]
            let boll = joined(lobes.map { dot(0.165, at: $0) })
            let seams = joined(lobes.map { p in brush(arc(P(x: 0, y: 0.03), P(x: p.x * 0.4 + p.y * 0.18, y: 0.03 + (p.y - 0.03) * 0.4), P(x: p.x * 0.86, y: p.y * 0.86)), { 0.030 * (1 - $0 * 0.7) }) })
            func sepal(_ turn: CGFloat, _ l: CGFloat) -> CGPath { moved(leaf(l, 0.19), 0, -0.26, turn: turn) }
            let cup = joined([sepal(-1.15, 0.42), sepal(1.15, 0.42), sepal(-1.95, 0.24), sepal(1.95, 0.24)])
            let stem = brush([P(x: 0, y: -0.24), P(x: 0, y: -0.38), P(x: 0, y: -0.54)], { _ in 0.055 })
            return [Part(path: at(stem), ink: .main), Part(path: at(swollen(boll, by: line * 1.3)), ink: .main), Part(path: at(boll), ink: .bare), Part(path: at(seams), ink: .main),
                    Part(path: at(dot(0.05, at: P(x: 0, y: 0.03))), ink: .third), Part(path: at(swollen(cup, by: line * 0.8)), ink: .bare), Part(path: at(cup), ink: .second)]
        }
    }

    /// An open flower of radius `r`: broad outer petals, a smaller ring in them, a light heart.
    private func rosette(_ r: CGFloat, petals: Int, line: CGFloat, outer: Ink = .main, inner: Ink = .third) -> [Part] {
        let step = 2 * CGFloat.pi / CGFloat(petals), w = r * sin(step / 2)
        let petal = path {
            $0.move(to: P(x: 0, y: r * 0.18))
            $0.addCurve(to: P(x: w * 0.55, y: r), control1: P(x: w * 0.75, y: r * 0.42), control2: P(x: w * 1.32, y: r * 0.94))
            $0.addQuadCurve(to: P(x: 0, y: r * 0.90), control: P(x: w * 0.18, y: r * 1.02))
            $0.addQuadCurve(to: P(x: -w * 0.55, y: r), control: P(x: -w * 0.18, y: r * 1.02))
            $0.addCurve(to: P(x: 0, y: r * 0.18), control1: P(x: -w * 1.32, y: r * 0.94), control2: P(x: -w * 0.75, y: r * 0.42))
            $0.closeSubpath()
        }
        func all(_ p: CGPath, shift: CGFloat = 0) -> CGPath { joined((0..<petals).map { moved(p, turn: (CGFloat($0) + shift) * step) }) }
        let vein = moved(leaf(r * 0.42, w * 0.55), 0, r * 0.40)
        return [Part(path: all(petal), ink: outer), Part(path: all(vein), ink: .bare), Part(path: all(moved(leaf(r * 0.50, w * 1.15), 0, r * 0.06), shift: 0.5), ink: .bare),
                Part(path: all(moved(leaf(r * 0.40, w * 0.78), 0, r * 0.10), shift: 0.5), ink: inner), Part(path: dot(r * 0.17), ink: .bare), Part(path: dot(r * 0.115), ink: outer)]
    }

    private func betweenMotif(_ s: CGFloat) -> [Part] {
        func at(_ p: CGPath, _ y: CGFloat = 0) -> CGPath { moved(p, 0, y, scale: s) }
        switch n.between {
        case .drop:
            return [Part(path: at(moved(leaf(0.74, 0.35), 0, -0.10)), ink: .main), Part(path: at(joined([dot(0.085, at: P(x: 0, y: -0.33)), dot(0.055, at: P(x: 0, y: -0.58))])), ink: .second)]
        case .sprig:
            let side = moved(leaf(0.52, 0.24, lean: 0.10), 0, -0.36, turn: -0.80)
            return [Part(path: at(joined([side, moved(side, flip: true)])), ink: .second), Part(path: at(moved(leaf(0.80, 0.27), 0, -0.24)), ink: .main), Part(path: at(brush([P(x: 0, y: -0.7), P(x: 0, y: -0.2)], { _ in 0.05 })), ink: .main)]
        case .star:
            let petal = leaf(0.36, 0.26)
            return [Part(path: at(joined((0..<4).map { moved(petal, 0, 0.06, turn: CGFloat($0) * .pi / 2) })), ink: .main), Part(path: at(dot(0.075, at: P(x: 0, y: 0.06))), ink: .bare),
                    Part(path: at(joined([dot(0.06, at: P(x: 0, y: -0.52)), dot(0.06, at: P(x: 0, y: 0.62))])), ink: .second)]
        case .dots:
            return [Part(path: at(joined([P(x: 0, y: 0.34), P(x: -0.17, y: 0.05), P(x: 0.17, y: 0.05)].map { dot(0.105, at: $0) })), ink: .second), Part(path: at(moved(leaf(0.52, 0.20), 0, -0.70)), ink: .main)]
        }
    }

    // MARK: The wall

    private func paintWall() {
        let c = wallCount, r = wallMiddle, w = 2 * CGFloat.pi * r / CGFloat(c), h: CGFloat = 0.132
        func wave(_ amplitude: CGFloat, _ phase: CGFloat = 0, per: CGFloat = 1, steps: Int = 24) -> [CGPoint] {
            (0...steps).map { let t = CGFloat($0) / CGFloat(steps); return P(x: (t - 0.5) * w, y: amplitude * cos(2 * .pi * (t - 0.5) * per + phase)) }
        }
        switch n.wall {
        case .islimi:
            put(round(brush(wave(h * 0.27), { _ in 0.0070 }), c, radius: r), .main)
            // In every hollow a tendril curls back and carries a leaf.
            let up = brush([P(x: -w * 0.27, y: 0)] + curl(centre: P(x: -w * 0.02, y: -h * 0.13), radius: h * 0.24, start: .pi * 0.86, turns: -0.78, end: 0.42), { 0.0062 - 0.0020 * $0 })
            let tip = moved(leaf(h * 0.34, h * 0.23), w * 0.0, -h * 0.17, turn: 2.55)
            put(round(joined([up]), c, radius: r), .main)
            put(round(tip, c, radius: r), .second)
            let down = moved(joined([up]), w * 0.5, 0, turn: .pi)
            put(round(down, c, radius: r), .main)
            put(round(moved(tip, w * 0.5, 0, turn: .pi), c, radius: r), .second)
            put(round(moved(leaf(h * 0.30, h * 0.17, lean: h * 0.05), w * 0.23, h * 0.05, turn: -0.75), c, radius: r), .main)
            put(round(moved(leaf(h * 0.30, h * 0.17, lean: h * 0.05), -w * 0.27, -h * 0.05, turn: .pi - 0.75), c, radius: r), .main)
        case .ilon:
            put(round(brush(wave(h * 0.24), { _ in 0.0170 }), c, radius: r), .main)
            put(round(brush(wave(h * 0.24), { _ in 0.0046 }), c, radius: r), .bare)
            for y in [h * 0.25, -h * 0.25] { put(round(brush(wave(h * 0.24).map { P(x: $0.x, y: $0.y * 0.62 + y) }, { _ in 0.0034 }), c, radius: r), .main) }
            put(round(dot(0.0100, at: P(x: 0, y: -h * 0.20)), c, radius: r), .third)
            put(round(dot(0.0100, at: P(x: 0, y: h * 0.20)), c, radius: r, shift: 0.5), .second)
        case .zanjira:
            let a = wave(h * 0.30), b = wave(h * 0.30, .pi)
            for s in [a, b] {
                put(round(brush(s, { _ in 0.0280 }), c, radius: r), .bare)
                put(round(brush(s, { _ in 0.0190 }), c, radius: r), .main)
                put(round(brush(s, { _ in 0.0070 }), c, radius: r), .bare)
            }
            // The first strand comes back on top at every second crossing.
            let over = Array(a[4...8])
            put(round(brush(over, { _ in 0.0280 }), c, radius: r), .bare)
            put(round(brush(Array(a[2...10]), { _ in 0.0190 }), c, radius: r), .main)
            put(round(brush(Array(a[1...11]), { _ in 0.0070 }), c, radius: r), .bare)
            put(round(dot(0.0120), c, radius: r), .third)
            put(round(dot(0.0120), c, radius: r, shift: 0.5), .second)
        case .tolqin:
            // Each wave climbs out of the line they all share and rolls over.
            let q = min(w * 0.25, h * 0.33), top = P(x: w * 0.08, y: h * 0.10), foot = -h * 0.40
            let climb = arc(P(x: -w * 0.62, y: foot), P(x: top.x - q, y: foot), P(x: top.x - q, y: top.y))
            put(outline(dot(r + foot), 0.0085), .main)
            put(round(brush(climb.dropLast() + curl(centre: top, radius: q, start: .pi, turns: -1.30, end: 0.24), { 0.0085 + 0.0075 * sin(.pi * min(1, $0 * 1.25)) - 0.0020 * $0 }), c, radius: r), .main)
            put(round(moved(leaf(h * 0.36, h * 0.20, lean: -h * 0.07), w * 0.36, foot + h * 0.16, turn: -0.30), c, radius: r), .second)
            put(round(dot(0.0066, at: P(x: w * 0.42, y: h * 0.36)), c, radius: r), .third)
        case .marjon:
            put(outline(dot(r), 0.0040), .main)
            put(round(dot(0.0350), c, radius: r), .bare)
            put(round(outline(dot(0.0310), 0.0058), c, radius: r), .main)
            put(round(dot(0.0190), c, radius: r), .second)
            put(round(dot(0.0070), c, radius: r), .bare)
            let pair = joined([leaf(h * 0.42, h * 0.20), moved(leaf(h * 0.42, h * 0.20), turn: .pi)])
            put(round(pair, c, radius: r, shift: 0.5), .main)
            put(round(joined([dot(0.0062, at: P(x: -w * 0.13, y: 0.030)), dot(0.0062, at: P(x: w * 0.13, y: 0.030)), dot(0.0062, at: P(x: -w * 0.13, y: -0.030)), dot(0.0062, at: P(x: w * 0.13, y: -0.030))]), c, radius: r, shift: 0.5), .third)
        case .panjara:
            let m = c * 2, u = 2 * CGFloat.pi * r / CGFloat(m), top = h * 0.52
            let cross = joined([brush(arc(P(x: -u / 2, y: -top), P(x: 0, y: 0), P(x: u / 2, y: top), steps: 8), { _ in 0.0054 }), brush(arc(P(x: -u / 2, y: top), P(x: 0, y: 0), P(x: u / 2, y: -top), steps: 8), { _ in 0.0054 })])
            put(round(cross, m, radius: r), .main)
            put(round(joined([moved(leaf(top * 0.72, u * 0.34), 0, -top * 0.36)]), m, radius: r, shift: 0.5), .second)
            put(round(dot(0.0080), m, radius: r), .main)
            put(round(joined([dot(0.0062, at: P(x: 0, y: top * 0.74)), dot(0.0062, at: P(x: 0, y: -top * 0.74))]), m, radius: r), .third)
        }
    }

    // MARK: The well

    /// How far the heart may reach, and where the pattern round it begins.
    private var heartRadius: CGFloat { n.well == .quyosh || n.well == .kosagul ? 0.135 : 0.165 }

    private func paintWell() {
        let f = n.fold, R = Self.well - 0.004
        func turned(_ p: CGPath, _ count: Int, shift: CGFloat = 0) -> CGPath { joined((0..<count).map { moved(p, turn: -(CGFloat($0) + shift) / CGFloat(count) * 2 * .pi) }) }
        switch n.well {
        case .girih:
            // Straps from rim to rim of the well, woven over and under.
            let skip = CGFloat(max(2, Int((Double(f) * 0.36).rounded())))
            weave(strands: f, skip: skip, radius: R)
            put(turned(moved(leaf(0.050, 0.030), 0, R - 0.070), f), .second)
            // A bud in every opening between two points of the star.
            let gap = R * sin(.pi / CGFloat(f)), bud = moved(leaf(gap * 0.95, gap * 0.52), 0, R - gap * 1.12)
            put(turned(bud, f, shift: 0.5), .main)
            put(turned(moved(leaf(gap * 0.50, gap * 0.22), 0, R - gap * 0.96), f, shift: 0.5), .third)
            let arm = moved(leaf(gap * 0.62, gap * 0.26, lean: gap * 0.10), 0, R - gap * 1.10, turn: -0.95)
            put(turned(joined([arm, moved(arm, flip: true)]), f, shift: 0.5), .second)
        case .gulbarg:
            let c = f, q = R / 2
            put(turned(joined([moved(dot(q), 0, q)]).copy(strokingWithWidth: 0.0058, lineCap: .round, lineJoin: .round, miterLimit: 2), c), .main)
            put(turned(moved(leaf(0.105, 0.050), 0, 0.352), c), .main)
            put(turned(moved(leaf(0.062, 0.026), 0, 0.372), c), .bare)
            put(turned(moved(leaf(0.070, 0.034), 0, 0.268), c, shift: 0.5), .second)
            put(turned(dot(0.0085, at: P(x: 0, y: 0.436)), c, shift: 0.5), .third)
        case .quyosh:
            let m = f * 2, w = 2 * CGFloat.pi * 0.30 / CGFloat(m)
            let ray = moved(leaf(0.285, w * 0.92), 0, 0.172)
            put(turned(ray, f), .main)
            put(turned(moved(leaf(0.16, w * 0.26), 0, 0.225), f), .bare)
            put(turned(ray, f, shift: 0.5), .main)
            put(turned(moved(leaf(0.255, w * 0.72), 0, 0.188), f, shift: 0.5), .bare)
            put(turned(moved(leaf(0.185, w * 0.48), 0, 0.210), f, shift: 0.5), .second)
            put(turned(dot(0.0080, at: P(x: 0, y: 0.448)), m, shift: 0.5), .third)
            put(outline(dot(0.158), 0.0050), .main)
        case .mehrob:
            let w = 2 * CGFloat.pi * 0.36 / CGFloat(f) / 2
            func ogee(_ k: CGFloat) -> CGPath {
                path {
                    $0.move(to: P(x: -w * k, y: 0.250 + 0.018 * (1 - k) * 6))
                    $0.addCurve(to: P(x: 0, y: 0.250 + 0.212 * k), control1: P(x: -w * 1.22 * k, y: 0.250 + 0.150 * k), control2: P(x: -w * 0.24 * k, y: 0.250 + 0.135 * k))
                    $0.addCurve(to: P(x: w * k, y: 0.250 + 0.018 * (1 - k) * 6), control1: P(x: w * 0.24 * k, y: 0.250 + 0.135 * k), control2: P(x: w * 1.22 * k, y: 0.250 + 0.150 * k))
                }
            }
            put(turned(ogee(1).copy(strokingWithWidth: 0.0095, lineCap: .butt, lineJoin: .miter, miterLimit: 4), f), .main)
            put(turned(ogee(0.80).copy(strokingWithWidth: 0.0036, lineCap: .butt, lineJoin: .miter, miterLimit: 4), f), .main)
            put(outline(dot(0.246), 0.0100), .main)
            put(outline(dot(0.231), 0.0034), .main)
            let bud = moved(leaf(0.088, 0.050), 0, 0.300), arms = moved(leaf(0.058, 0.026, lean: 0.012), 0, 0.282, turn: -0.85)
            put(turned(bud, f), .third)
            put(turned(joined([arms, moved(arms, flip: true)]), f), .second)
            put(turned(moved(leaf(0.066, 0.036), 0, 0.398), f, shift: 0.5), .main)
            put(turned(dot(0.0072, at: P(x: 0, y: 0.378)), f, shift: 0.5), .second)
            put(turned(moved(leaf(0.036, 0.024), 0, 0.186), f * 2), .second)
        case .kosagul:
            let w = 2 * CGFloat.pi * 0.36 / CGFloat(f)
            let wide = path {
                $0.move(to: P(x: 0, y: 0.150))
                $0.addCurve(to: P(x: w * 0.30, y: 0.452), control1: P(x: w * 0.60, y: 0.250), control2: P(x: w * 0.72, y: 0.430))
                $0.addQuadCurve(to: P(x: 0, y: 0.436), control: P(x: w * 0.10, y: 0.462))
                $0.addQuadCurve(to: P(x: -w * 0.30, y: 0.452), control: P(x: -w * 0.10, y: 0.462))
                $0.addCurve(to: P(x: 0, y: 0.150), control1: P(x: -w * 0.72, y: 0.430), control2: P(x: -w * 0.60, y: 0.250))
                $0.closeSubpath()
            }
            put(turned(wide, f), .main)
            put(turned(moved(wide, 0, 0.030, scale: 0.90), f), .bare)
            let veins = joined([-0.42, -0.21, 0, 0.21, 0.42].map { k in brush(arc(P(x: k * w * 0.35, y: 0.30), P(x: k * w * 0.62, y: 0.36), P(x: k * w * 0.80, y: 0.418 - abs(k) * 0.03)), { 0.0052 * (1 - $0 * 0.6) }) })
            put(turned(veins, f), .main)
            put(turned(moved(leaf(0.215, w * 0.66), 0, 0.120), f, shift: 0.5), .bare)
            put(turned(moved(leaf(0.195, w * 0.54), 0, 0.128), f, shift: 0.5), .second)
            put(turned(moved(leaf(0.110, w * 0.20), 0, 0.165), f, shift: 0.5), .bare)
            put(turned(dot(0.0095, at: P(x: 0, y: 0.420)), f, shift: 0.5), .third)
        case .yulduz:
            func star(_ outer: CGFloat, _ inner: CGFloat) -> CGPath {
                path { p in
                    let m = f * 2
                    p.addLines(between: (0..<m).map { i in let a = CGFloat(i) / CGFloat(m) * 2 * .pi, r = i % 2 == 0 ? outer : inner; return P(x: sin(a) * r, y: cos(a) * r) })
                    p.closeSubpath()
                }
            }
            put(star(0.470, 0.300), .main)
            put(star(0.442, 0.284), .bare)
            put(star(0.424, 0.274), .main)
            put(star(0.300, 0.206), .bare)
            put(turned(moved(leaf(0.060, 0.026), 0, 0.322), f), .third)
            put(turned(moved(leaf(0.076, 0.044), 0, 0.376), f, shift: 0.5), .second)
            put(turned(dot(0.0072, at: P(x: 0, y: 0.352)), f, shift: 0.5), .main)
            put(star(0.284, 0.198).copy(strokingWithWidth: 0.0040, lineCap: .round, lineJoin: .miter, miterLimit: 4), .main)
        }
    }

    /// Chords of one circle as double straps that pass over and under one another by turns.
    private func weave(strands f: Int, skip: CGFloat, radius R: CGFloat) {
        let far = R * cos(.pi * skip / CGFloat(f)), half = R * sin(.pi * skip / CGFloat(f))
        func strap(_ j: Int, _ a: CGFloat, _ b: CGFloat, _ w: CGFloat) -> CGPath {
            let t = 2 * CGFloat.pi * (CGFloat(j) + skip / 2) / CGFloat(f)
            return moved(path { $0.addRect(CGRect(x: a, y: far - w / 2, width: b - a, height: w)) }, turn: -t)
        }
        let wide: CGFloat = f > 10 ? 0.0165 : 0.0200, slit = wide * 0.36
        put(joined((0..<f).map { strap($0, -half, half, wide) }), .main)
        put(joined((0..<f).map { strap($0, -half, half, slit) }), .bare)
        // Where strand j meets j ± k, seen along j.
        var meets: [(at: CGFloat, k: Int)] = []
        for k in 1..<f {
            let d = 2 * CGFloat.pi * CGFloat(k) / CGFloat(f)
            guard abs(sin(d)) > 1e-4 else { continue }
            let at = far * (1 - cos(d)) / sin(d)
            if abs(at) < half - 0.002 { meets.append((at, k)) }
        }
        meets.sort { $0.at < $1.at }
        for (i, m) in meets.enumerated() where i % 2 == 0 {
            let d = 2 * CGFloat.pi * CGFloat(m.k) / CGFloat(f), reach = min(0.030, wide * 0.62 / abs(sin(d)) + 0.004)
            put(joined((0..<f).map { strap($0, m.at - reach, m.at + reach, wide + 0.0085) }), .bare)
            put(joined((0..<f).map { strap($0, m.at - reach - 0.003, m.at + reach + 0.003, wide) }), .main)
            put(joined((0..<f).map { strap($0, m.at - reach - 0.006, m.at + reach + 0.006, slit) }), .bare)
        }
    }

    private func paintHeart() {
        let f = n.fold, r = heartRadius, w = 2 * CGFloat.pi * r * 0.62 / CGFloat(f)
        func turned(_ p: CGPath, shift: CGFloat = 0) -> CGPath { joined((0..<f).map { moved(p, turn: -(CGFloat($0) + shift) / CGFloat(f) * 2 * .pi) }) }
        // Nothing of the pattern shows through the rosette.
        switch n.heart {
        case .lens:
            put(turned(moved(leaf(r * 0.86, w * 1.0), 0, r * 0.12)), .main)
            put(turned(moved(leaf(r * 0.34, w * 0.44), 0, r * 0.72), shift: 0.5), .second)
        case .round:
            put(turned(joined([dot(w * 0.52, at: P(x: 0, y: r * 0.78)), moved(leaf(r * 0.80, w * 0.9), 0, r * 0.08)])), .main)
            put(turned(dot(w * 0.20, at: P(x: 0, y: r * 0.80))), .bare)
            put(turned(dot(w * 0.17, at: P(x: 0, y: r * 1.02)), shift: 0.5), .second)
        case .tulip:
            let cup = path {
                $0.move(to: P(x: 0, y: r * 0.14))
                $0.addCurve(to: P(x: w * 0.50, y: r * 1.0), control1: P(x: w * 0.72, y: r * 0.40), control2: P(x: w * 0.60, y: r * 0.80))
                $0.addQuadCurve(to: P(x: 0, y: r * 0.72), control: P(x: w * 0.16, y: r * 0.84))
                $0.addQuadCurve(to: P(x: -w * 0.50, y: r * 1.0), control: P(x: -w * 0.16, y: r * 0.84))
                $0.addCurve(to: P(x: 0, y: r * 0.14), control1: P(x: -w * 0.60, y: r * 0.80), control2: P(x: -w * 0.72, y: r * 0.40))
                $0.closeSubpath()
            }
            put(turned(cup), .main)
            put(turned(moved(leaf(r * 0.30, w * 0.32), 0, r * 0.80)), .third)
        case .swirl:
            put(turned(moved(leaf(r * 0.94, w * 0.95, lean: r * 0.42), 0, r * 0.13)), .main)
            put(turned(moved(leaf(r * 0.50, w * 0.42, lean: r * 0.20), 0, r * 0.52), shift: 0.62), .second)
        }
        put(dot(r * 0.200), .bare)
        put(dot(r * 0.150), .third)
        put(dot(r * 0.055), .bare)
    }

    // MARK: What grows

    /// Bare porcelain left round whatever grows, so it stands clear of the pattern beneath.
    private let halo: CGFloat = 0.0062

    /// Covers what lies under with bare porcelain in the outline of `p`, and says when: from `t.0` at `centre` to `t.1` at the edge.
    private func sprout(_ p: CGPath, _ t: (CGFloat, CGFloat), centre: CGPoint, reach: CGFloat, isFlower: Bool = false) {
        let sheet = isFlower ? flowers : leaves, mask = sheet.planes[isFlower ? 3 : 2], when = birth.planes[isFlower ? 2 : 0], begins = birth.planes[isFlower ? 3 : 1]
        starts.insert(Double(t.0))
        let shades = CGGradient(colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: [t.0, 1, t.1, 1], locations: [0, 1], count: 2)!
        // Wider than the shape itself, so that a smaller copy of the picture does not mix in a neighbour's hour.
        for part in [p] + [2, 4, 8].map({ outline(p, halo * $0) }) {
            when.saveGState()
            when.addPath(part)
            when.clip()
            when.drawRadialGradient(shades, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: reach, options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
            when.restoreGState()
            Sheet.fill(begins, part, t.0)
        }
        for part in [p, outline(p, halo * 2)] {
            sheet.paint(part, .bare)
            Sheet.fill(mask, part, 1)
        }
    }

    private func paintGrowth() {
        growOnWall()
        growOnRim()
        growInWell()
        gild()
    }

    /// The way growth travels round the plate: it starts at the top and runs down both sides.
    private func delay(_ turn: CGFloat) -> CGFloat { let t = abs(turn - turn.rounded()); return t * 2 }

    private func growOnWall() {
        // Small flowers with two leaves, sitting on the band.
        let c = wallCount, r = wallMiddle, k = c > 14 ? c / 2 : c
        for i in 0..<k {
            let turn = (CGFloat(i) + (n.wall == .marjon ? 0.0 : 0.25 * CGFloat(k) / CGFloat(c))) / CGFloat(k), a = turn * 2 * .pi
            let size: CGFloat = 0.047 * hand.between(0.94, 1.06), lean = hand.between(-0.12, 0.12)
            let arm = moved(leaf(size * 1.75, size * 0.80, lean: size * 0.30), size * 0.35, 0, turn: -1.42 + lean)
            let green = joined([arm, moved(arm, flip: true)])
            let centre = P(x: sin(a) * r, y: cos(a) * r), t = 0.05 + 0.16 * delay(turn)
            sprout(bent(green, turn: a, radius: r), (t, t + 0.13), centre: centre, reach: size * 2.2)
            leaves.paint(bent(green, turn: a, radius: r), .second)
            let flower = rosette(size, petals: 5, line: 0, outer: .third, inner: .main)
            let t2 = 0.20 + 0.18 * delay(turn)
            sprout(bent(flower[0].path, turn: a, radius: r), (t2, t2 + 0.14), centre: centre, reach: size, isFlower: true)
            for part in flower { flowers.paint(bent(part.path, turn: a, radius: r), part.ink) }
        }
    }

    private func growOnRim() {
        let c = rimCount, r = rimMiddle, room = 2 * CGFloat.pi * r / CGFloat(c)
        let size = min(0.050, room * 0.21)
        for i in 0..<c {
            let turn = (CGFloat(i) + 0.5) / CGFloat(c), a = turn * 2 * .pi, late = delay(turn)
            func place(_ p: CGPath) -> CGPath { bent(p, turn: a, radius: r) }
            // The stalk climbs from the inner border, then two leaves, then the flower.
            let foot = P(x: 0, y: -0.098), sway = hand.between(-0.010, 0.010), head = P(x: 0, y: 0.030)
            let stalk = brush(arc(foot, P(x: sway * 2, y: -0.045), head), { 0.0072 - 0.0022 * $0 })
            let l = moved(leaf(size * 1.70, size * 0.86, lean: size * 0.34), 0, -0.080, turn: -0.92), q = moved(l, flip: true)
            // The stalk also clears away the small dots it grows over.
            let green = joined([stalk, l, q, brush([P(x: 0, y: -0.070), P(x: 0, y: 0)], { _ in 0.024 })])
            let from = place(dot(0.001, at: foot)).boundingBox, t = 0.10 + 0.24 * late
            sprout(place(green), (t, t + 0.16), centre: P(x: from.midX, y: from.midY), reach: 0.13)
            leaves.paint(place(joined([l, q])), .second)
            leaves.paint(place(stalk), .main)
            let t2 = 0.34 + 0.32 * late, at = place(dot(0.001, at: head)).boundingBox, centre = P(x: at.midX, y: at.midY)
            let flower = bloom(size)
            sprout(place(moved(flower[0].path, 0, head.y)), (t2, t2 + 0.15), centre: centre, reach: size, isFlower: true)
            for part in flower { flowers.paint(place(moved(part.path, 0, head.y)), part.ink) }
        }
    }

    /// The flower that opens between the motifs.
    private func bloom(_ r: CGFloat) -> [Part] {
        switch n.between {
        case .drop: return rosette(r, petals: 5, line: 0, outer: .third, inner: .main)
        case .star: return rosette(r, petals: 6, line: 0, outer: .third, inner: .second)
        case .dots:
            let petals = joined((0..<5).map { moved(dot(r * 0.36, at: P(x: 0, y: r * 0.62)), turn: CGFloat($0) / 5 * 2 * .pi) })
            return [Part(path: joined([petals, dot(r * 0.4)]), ink: .third), Part(path: joined((0..<5).map { moved(moved(leaf(r * 0.46, r * 0.16), 0, r * 0.26), turn: CGFloat($0) / 5 * 2 * .pi) }), ink: .bare), Part(path: dot(r * 0.26), ink: .bare), Part(path: dot(r * 0.18), ink: .main)]
        case .sprig:
            let cup = joined([-0.62, 0.62, 0].map { moved(leaf(r * 1.55, r * 0.92), 0, -r * 0.55, turn: $0) })
            return [Part(path: cup, ink: .third), Part(path: outline(moved(leaf(r * 1.55, r * 0.92), 0, -r * 0.55), r * 0.10), ink: .bare), Part(path: moved(leaf(r * 0.8, r * 0.34), 0, -r * 0.30), ink: .main)]
        }
    }

    private func growInWell() {
        // The rosette in the middle opens into a big flower: leaves on the third day, petals on the seventh, when the stage is called a flower.
        let f = n.fold, open: CGFloat = 0.268
        func turned(_ p: CGPath, _ count: Int, shift: CGFloat = 0) -> CGPath { joined((0..<count).map { moved(p, turn: -(CGFloat($0) + shift) / CGFloat(count) * 2 * .pi) }) }
        let w = 2 * CGFloat.pi * open * 0.70 / CGFloat(f)
        let green = turned(moved(leaf(0.170, w * 0.74), 0, 0.160), f, shift: 0.5)
        sprout(green, (0.47, 0.62), centre: .zero, reach: 0.33)
        leaves.paint(green, .second)
        leaves.paint(turned(brush([P(x: 0, y: 0.20), P(x: 0, y: 0.26), P(x: 0, y: 0.312)], { 0.0050 * (1 - $0 * 0.7) }), f, shift: 0.5), .bare)
        let petal = path {
            // The flower takes after the rosette it opens from.
            $0.move(to: P(x: 0, y: 0.060))
            switch n.heart {
            case .lens:
                $0.addCurve(to: P(x: 0, y: open), control1: P(x: w * 0.95, y: 0.120), control2: P(x: w * 0.62, y: open * 0.90))
                $0.addCurve(to: P(x: 0, y: 0.060), control1: P(x: -w * 0.62, y: open * 0.90), control2: P(x: -w * 0.95, y: 0.120))
            case .round:
                $0.addCurve(to: P(x: 0, y: open), control1: P(x: w * 0.80, y: 0.130), control2: P(x: w * 1.05, y: open * 1.01))
                $0.addCurve(to: P(x: 0, y: 0.060), control1: P(x: -w * 1.05, y: open * 1.01), control2: P(x: -w * 0.80, y: 0.130))
            case .tulip:
                $0.addCurve(to: P(x: w * 0.30, y: open), control1: P(x: w * 0.75, y: 0.120), control2: P(x: w * 0.92, y: open * 0.90))
                $0.addQuadCurve(to: P(x: 0, y: open * 0.915), control: P(x: w * 0.08, y: open * 0.985))
                $0.addQuadCurve(to: P(x: -w * 0.30, y: open), control: P(x: -w * 0.08, y: open * 0.985))
                $0.addCurve(to: P(x: 0, y: 0.060), control1: P(x: -w * 0.92, y: open * 0.90), control2: P(x: -w * 0.75, y: 0.120))
            case .swirl:
                $0.addCurve(to: P(x: w * 0.55, y: open * 0.985), control1: P(x: w * 0.85, y: 0.105), control2: P(x: w * 1.00, y: open * 0.80))
                $0.addCurve(to: P(x: 0, y: 0.060), control1: P(x: -w * 0.35, y: open * 0.96), control2: P(x: -w * 0.85, y: 0.150))
            }
            $0.closeSubpath()
        }
        let petals = turned(petal, f)
        sprout(joined([petals, dot(0.13)]), (0.69, 0.98), centre: .zero, reach: open, isFlower: true)
        flowers.paint(petals, .third)
        flowers.paint(turned(petal, f).copy(strokingWithWidth: 0.0062, lineCap: .round, lineJoin: .round, miterLimit: 2), .main)
        let veins = joined([-0.55, 0, 0.55].map { k in brush(arc(P(x: k * w * 0.12, y: 0.135), P(x: k * w * 0.50, y: 0.180), P(x: k * w * 0.42, y: open * (0.90 - abs(k) * 0.10))), { 0.0050 * (1 - $0 * 0.75) }) })
        flowers.paint(turned(veins, f), .main)
        let inner = turned(moved(leaf(0.120, w * 0.60), 0, 0.034), f, shift: 0.5)
        flowers.paint(swollen(inner, by: 0.0045), .bare)
        flowers.paint(inner, .main)
        flowers.paint(turned(moved(leaf(0.052, w * 0.24), 0, 0.078), f, shift: 0.5), .bare)
        flowers.paint(dot(0.046), .bare)
        flowers.paint(dot(0.036), .second)
        flowers.paint(turned(dot(0.0050, at: P(x: 0, y: 0.024)), max(5, f / 2)), .bare)
    }

    /// Gold comes last, the way it does in the kiln.
    private func gild() {
        let c = rimCount
        func gold(_ p: CGPath, _ begins: CGFloat) {
            starts.insert(Double(begins))
            for part in [p] + [0.008, 0.016, 0.030].map({ outline(p, $0) }) { Sheet.fill(leaves.planes[3], part, begins) }
            Sheet.fill(base.planes[3], p, 1)
        }
        // Rings, one after another. The shader makes each run round the plate.
        for (r, w, t) in [(CGFloat(0.4975), CGFloat(0.0060), CGFloat(0.90)), (0.7065, 0.0060, 0.93), (0.9595, 0.0070, 0.965)] { gold(outline(dot(r), w), t) }
        for i in 0..<c {
            let turn = (CGFloat(i) + 0.5) / CGFloat(c)
            gold(bent(dot(0.0085, at: P(x: 0, y: 0.030)), turn: turn * 2 * .pi, radius: rimMiddle), 0.73 + 0.09 * delay(turn))
            // A spark on either side of every flower.
            for s in [-1.0, 1.0] as [CGFloat] { gold(bent(dot(0.0052, at: P(x: s * 0.030, y: 0.090)), turn: turn * 2 * .pi, radius: rimMiddle), 0.83 + 0.06 * delay(turn)) }
        }
        for i in 0..<n.fold { gold(moved(dot(0.0068, at: P(x: 0, y: 0.352)), turn: -(CGFloat(i) + 0.5) / CGFloat(n.fold) * 2 * .pi), 0.87) }
        gold(outline(dot(0.0405), 0.0052), 0.80)
    }
}
