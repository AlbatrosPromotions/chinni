import Foundation
import simd

/// The Mac as one cube in seven pieces, one for each section, and a plain eighth at the back that is never seen whole.
/// A piece is two heavy halves; what does not belong there shines out of the slit it keeps open.
enum CubePart: Int, CaseIterable {
    case back, ice, disk, apps, junk, agents, large, developer

    /// Those with a slit.
    static let mouths: [CubePart] = [.junk, .large, .agents, .developer]
    var isMouth: Bool { Self.mouths.contains(self) }

    /// Which corner of the cube: right and left of the front edge, below and above.
    var seat: SIMD3<Float> {
        switch self {
        case .back: [0, 0, 0]
        case .ice: [0, 1, 0]
        case .disk: [1, 1, 1]
        case .apps: [1, 0, 1]
        case .junk: [0, 1, 1]
        case .agents: [1, 1, 0]
        case .large: [0, 0, 1]
        case .developer: [1, 0, 0]
        }
    }
    /// Whose turn it is to come home, from the ground up.
    var turn: Float {
        switch self { case .developer: 1; case .apps: 2; case .junk: 3; case .agents: 4; case .ice: 5; default: 0 }
    }
    /// The sign cut into its outer faces.
    var sign: CubeSign? {
        switch self { case .junk: .crossed; case .agents: .spark; case .large: .large; case .developer: .code; case .ice: .flake; default: nil }
    }
}

/// What the cube has to show. The figures of the Mac go in here and nothing else does.
struct CubeFacts: Equatable {
    /// One strip of light: gigabytes, and how long nobody needed them, 0 for today and 1 for a year and more.
    struct Strip: Equatable { var gb: Float, age: Float = 0 }
    struct Tile: Equatable { var share: Float, isTicked = false }

    /// The largest first.
    var strips: [CubePart: [Strip]] = [:]
    /// Lit though nothing in them is ticked: signs say where something is, light says what goes.
    var holding: Set<CubePart> = []
    /// How much of the large files is ticked, 0...1.
    var ticked: Float = 0
    var apps: [Tile] = []
    /// Of the disk, 0...1.
    var full: Float = 0
    /// Gigabytes still taking room: ticked, on their way out or in the Trash.
    var waiting: Float = 0
    /// Read at least once. Before that the pieces stand a little apart, and nothing shines.
    var isChecked = false
    /// The room is free again: the cube heals and turns once.
    var isFree = false
    /// Being looked through now, one after another.
    var looking: [CubePart] = []
    /// Sections this Mac does not show. Their pieces are there, without a sign.
    var hidden: Set<CubePart> = []
    /// Where it stands in the window.
    enum Stand {
        case middle
        /// In the right half, beside words such as the greeting.
        case aside
        /// Small at the left edge, beside a list.
        case beside
    }
    var stand = Stand.middle
    /// Out of sight, because something else is shown in its room.
    var isGone = false

    /// For somebody who has not looked for anything yet: how it is going to look, without a single figure.
    static let greeting = CubeFacts(strips: [.junk: [.init(gb: 6), .init(gb: 2.4, age: 0.3)], .agents: [.init(gb: 4), .init(gb: 1.4, age: 0.5)], .large: [.init(gb: 12)], .developer: [.init(gb: 5, age: 0.2)]],
                                    holding: [.junk, .agents, .large, .developer], full: 0.62, isChecked: true, stand: .aside)

    func sum(_ p: CubePart) -> Float { (strips[p] ?? []).reduce(0) { $0 + $1.gb } }

    /// How high a gap so many gigabytes keep open, where a piece is 1 high.
    static func height(_ gb: Float) -> Float { gb > 0 ? 0.055 * pow(gb, 0.42) : 0 }
    /// A disk full of films must not push the cube out of its window: beyond this all gaps give way alike.
    var squeeze: Float {
        let h = { Self.height(self.sum($0)) }
        return min(1, 0.72 / max(0.001, max(h(.large), h(.developer)) + max(h(.junk), h(.agents))))
    }
}

/// How the cube stands at this moment, and how it moves.
@MainActor final class CubeBody {
    struct Piece {
        /// From the middle of the cube.
        var gap: Float = 0.035
        var speed: Float = 0
        var rest: Float = 0
        var isShut = false
        /// Between its halves.
        var open: Float = 0
        var openSpeed: Float = 0
        /// Towards whoever points at it.
        var lift: Float = 0
        var glow: Float = 0
        var sign: Float = 0
        var at = SIMD3<Float>()
    }

    var facts = CubeFacts()
    var hover: CubePart?
    /// Where the pointer is, -1...1 across the window and down it.
    var pointer = SIMD2<Float>()
    /// Whoever asked macOS for less motion gets a still picture of every state.
    var isStill = false
    /// Breathing costs a little, so it goes to sleep when nobody has touched anything for a while.
    var isAsleep = false

    private(set) var pieces = [Piece](repeating: Piece(), count: CubePart.allCases.count)
    private(set) var breath: Float = 0
    private(set) var spring: Float = 0
    /// How high the disk stands on what still takes room.
    private(set) var wait: Float = 0
    private(set) var turning: Float = 0
    private(set) var full: Float = 0
    private(set) var sink: Float = 0
    /// How far it has gone aside, how far beside a list, and how far out of sight, 0...1.
    private(set) var aside: Float = 0, beside: Float = 0, gone: Float = 0
    private var lean = SIMD2<Float>(), phase: Float = 0, depth: Float = 0, speed: Float = 0, fall: Float = 0, isUp = false, clock: Float = 0

    /// Width and depth of the light in a slit.
    nonisolated static let wide: Float = 0.88
    private static let raised: Float = 0.09

    subscript(p: CubePart) -> Piece {
        get { pieces[p.rawValue] }
        set { pieces[p.rawValue] = newValue }
    }

    private func height(_ p: CubePart) -> Float { CubeFacts.height(facts.sum(p)) * facts.squeeze }
    private var rise: Float { min(0.34, CubeFacts.height(facts.waiting)) }
    /// The piece that leans out: the one pointed at, or while the Mac is being read each in its turn.
    private var forward: CubePart? {
        if let hover { return hover }
        return facts.looking.isEmpty ? nil : facts.looking[Int(clock / 1.1) % facts.looking.count]
    }

    /// Nothing but the breath is left to move.
    var isResting: Bool {
        guard facts.looking.isEmpty, turning == 0, abs(speed) < 0.002, abs(spring) < 0.0005, simd_distance(lean, isStill ? .zero : pointer) < 0.002, abs(wait - rise) < 0.001, abs(full - facts.full) < 0.001, abs(aside - (facts.stand == .aside ? 1 : 0)) < 0.001, abs(beside - (facts.stand == .beside ? 1 : 0)) < 0.001, gone == (facts.isGone ? 1 : 0) else { return false }
        return CubePart.allCases.allSatisfy { p in
            let g = self[p]
            return abs(g.lift - (forward == p ? Self.raised : 0)) < 0.001 && (spread > 0 ? abs(g.gap - spread) < 0.0005 : g.isShut)
                && (!p.isMouth || abs(g.open - height(p)) < 0.001 && abs(g.sign - (isLit(p) ? 1 : 0)) < 0.01)
        }
    }
    /// Fast asleep: the next picture would be the same as this one.
    var isStanding: Bool { isResting && (isStill || depth < 0.004) }

    private func isLit(_ p: CubePart) -> Bool { facts.holding.contains(p) }
    private var spread: Float { CubePart.mouths.contains { facts.sum($0) > 0 } ? 0.13 : facts.isChecked ? 0 : 0.035 }

    /// `snap` goes straight to where everything ends.
    func step(_ dt: Float, snap: Bool = false) {
        func ease(_ rate: Float) -> Float { snap ? 1 : 1 - exp(-dt * rate) }
        clock = facts.looking.isEmpty ? 0 : clock + dt
        phase += dt * 6.283 * 0.12
        if phase > 6.283 { phase -= 6.283 }
        depth += ((isAsleep || isStill ? 0 : 1) - depth) * ease(0.9)
        breath = isStill ? 0 : sin(phase) * depth
        lean += ((isStill ? .zero : pointer) - lean) * ease(4)

        let spread = spread
        for p in CubePart.allCases {
            if p.isMouth { jaw(p, height(p), dt, snap) }
            move(p, spread, dt, snap)
            self[p].lift += ((forward == p && turning == 0 ? Self.raised : 0) - self[p].lift) * ease(9)
        }
        hold(dt, snap)
        speed += (-150 * spring - 11 * speed) * dt
        spring += speed * dt
        if snap { speed = 0; spring = 0 }
        turning = facts.isFree && !snap ? max(0, turning - dt) : 0
        full += (facts.full - full) * ease(4)
        aside += ((facts.stand == .aside ? 1 : 0) - aside) * ease(5)
        beside += ((facts.stand == .beside ? 1 : 0) - beside) * ease(6)
        gone = snap ? (facts.isGone ? 1 : 0) : min(1, max(0, gone + (facts.isGone ? 1 : -1) * dt / 0.3))
        stand(ease)
    }

    /// The disk stands on the light of what still takes room. Only when that is gone does it drop.
    private func hold(_ dt: Float, _ snap: Bool) {
        if rise > 0 {
            wait += (rise - wait) * (snap ? 1 : 1 - exp(-dt * 4))
            fall = 0
            isUp = true
        } else if isUp {
            if snap { wait = 0 }
            fall += 9 * dt
            wait -= fall * dt
            if wait <= 0 {
                wait = 0
                isUp = false
                speed -= 1.15
                if !snap, !isStill, facts.isFree { turning = 5.4 }
            }
        }
    }

    private func stand(_ ease: (Float) -> Float) {
        let low = max(self[.large].open, self[.developer].open), top = max(self[.junk].open, self[.agents].open)
        sink = (low + top) * 0.42
        for p in CubePart.allCases {
            // The outline is the same on the left and on the right: any difference is taken up between the rows.
            let base: Float = switch p {
            case .junk, .agents: low + top - self[p].open
            case .ice: low + top * 0.5
            case .disk: low + top * 0.5 + wait
            default: 0
            }
            let isAlone = self[p].isShut && self[p].open == 0 && base < 0.0001
            self[p].at = (p.seat - 0.5) * (1 + self[p].gap + self[p].lift + (isAlone ? 0 : breath * 0.014)) + [0, base, 0]
            guard p.isMouth else { continue }
            let strips = facts.strips[p] ?? [], all = max(0.0001, facts.sum(p))
            let act = p == .large ? largeGlow : strips.reduce(0) { $0 + Self.act($1) * $1.gb / all }
            self[p].glow = min(1, self[p].open * 26) * min(1.2, act)
            self[p].sign += ((isLit(p) ? 1 : 0) - self[p].sign) * ease(6)
        }
    }
    /// What nobody has needed for long shines less.
    static func act(_ s: CubeFacts.Strip) -> Float { 1.05 - 0.4 * s.age }
    /// One light for all large files, brighter with every tick.
    var largeGlow: Float { 0.62 + 0.5 * min(1, sqrt(max(0, facts.ticked)) * 1.4) }

    /// Something new between two heavy halves shoves them up. When it goes, the upper one falls on what is left, or shuts.
    private func jaw(_ p: CubePart, _ want: Float, _ dt: Float, _ snap: Bool) {
        var g = self[p]
        defer { self[p] = g }
        if snap { g.open = want; g.openSpeed = 0; return }
        if want > g.open + 0.001 {
            g.openSpeed = (g.openSpeed + (want - g.open) * 210 * dt) * max(0, 1 - 19 * dt)
            g.open += g.openSpeed * dt
            return
        }
        if g.open <= want { g.open = want; g.openSpeed = 0; return }
        g.openSpeed = min(0, g.openSpeed) - 7.5 * dt
        g.open += g.openSpeed * dt
        guard g.open <= want else { return }
        let hit = -g.openSpeed
        g.open = want
        g.openSpeed = 0
        if hit > 0.3 { speed -= hit * 0.22 }
    }

    /// Out is a soft push. Home is a fall: the piece meets the others, and the whole cube feels it.
    private func move(_ p: CubePart, _ want: Float, _ dt: Float, _ snap: Bool) {
        var g = self[p]
        defer { self[p] = g }
        if snap { g.gap = want; g.isShut = want == 0; g.speed = 0; return }
        if want > 0 {
            g.gap += (want - g.gap) * (1 - exp(-dt * 6))
            g.speed = 0; g.rest = 0; g.isShut = false
            return
        }
        guard !g.isShut else { return }
        g.rest += dt
        guard g.rest > 0.25 + p.turn * 0.13 else { return }
        g.speed += 4.2 * dt
        g.gap -= g.speed * dt
        guard g.gap <= 0 else { return }
        g.gap = 0
        g.isShut = true
        if p != .back, p != .disk { speed -= 0.14 }
    }

    func camera(_ size: CGSize) -> CubeCamera { CubeCamera(size: size, aside: aside, beside: beside) }

    /// Follows the pointer a little. After a clean-up one slow turn, so that every side can be seen to be clean.
    var pose: simd_quatf {
        let q = simd_quatf(angle: lean.x * 0.16, axis: [0, 1, 0]) * simd_quatf(angle: lean.y * 0.06, axis: simd_normalize([1, 0, -1]))
        let t = min(1, max(0, 1 - turning / 5))
        guard turning > 0, t > 0 else { return q }
        return q * simd_quatf(angle: -2 * .pi * (t * t * t * (t * (t * 6 - 15) + 10)), axis: [0, 1, 0])
    }
    /// From the cube's own frame to the world.
    var root: float4x4 {
        var m = float4x4(pose)
        m.columns.3 = [0, spring - sink, 0, 1]
        return m
    }

    /// The piece on that line of sight, the nearest one.
    func part(from eye: SIMD3<Float>, along ray: SIMD3<Float>) -> CubePart? {
        let back = root.inverse, o4 = back * SIMD4(eye, 1), d4 = back * SIMD4(ray, 0)
        let o = SIMD3(o4.x, o4.y, o4.z), d = SIMD3(d4.x, d4.y, d4.z)
        var best: (CubePart, Float)?
        for p in CubePart.allCases {
            let g = self[p], tall = SIMD3<Float>(0, g.open / 2, 0), half = SIMD3<Float>(repeating: p == .apps ? 0.56 : 0.5) + tall, middle = g.at + tall
            let a = (middle - half - o) / d, b = (middle + half - o) / d, near = simd_min(a, b).max(), far = simd_max(a, b).min()
            if near <= far, far > 0, near < best?.1 ?? .infinity { best = (p, near) }
        }
        return best?.0 == .back ? nil : best?.0
    }

    /// Where the name of a piece belongs, in the cube's own frame.
    func label(_ p: CubePart) -> SIMD3<Float> {
        let g = self[p]
        // Of the two in a row the name stands at the same height, whichever is open wider.
        func middle(_ other: CubePart) -> Float { max(g.open, self[other].open) / 2 }
        switch p {
        // Upon the blue of the disk, or above it where there is little of it.
        case .disk: return g.at + [0.5, (full < 0.4 ? max(0.5, full + 0.15) : min(0.5, full - 0.13)) - 0.5, 0.5]
        case .ice, .back: return g.at + [-0.5, 0.5, -0.5]
        case .apps: return g.at + [0.5, -0.5, 0.5]
        case .junk: return g.at + [-0.5, g.open - middle(.agents), 0.5]
        case .agents: return g.at + [0.5, g.open - middle(.junk), -0.5]
        case .large: return g.at + [-0.5, middle(.developer), 0.5]
        case .developer: return g.at + [0.5, middle(.large), -0.5]
        }
    }

    /// Every label of a cube that has come to rest with these facts.
    static func labels(_ facts: CubeFacts, in camera: CubeCamera) -> [CubePart: CGPoint] {
        let body = CubeBody()
        body.facts = facts
        body.isStill = true
        body.step(0, snap: true)
        let root = body.root
        return Dictionary(uniqueKeysWithValues: CubePart.allCases.map { p in
            let w = root * SIMD4(body.label(p), 1)
            return (p, camera.point(of: SIMD3(w.x, w.y, w.z)))
        })
    }
}

/// From which side the cube is seen, and where on the window it stands.
struct CubeCamera {
    let size: CGSize
    /// World to clip.
    let view: float4x4
    let eye: SIMD3<Float>
    /// Half of the angle of view.
    private static let lens: Float = 12 * .pi / 180
    /// How far aside is, in halves of the window.
    static let right: Float = 0.48
    /// How wide a piece is beside a list, in points.
    static let small: Float = 62

    /// `aside` moves the picture to the right half and `beside` to its place at the left of a list, as it is, without turning anything.
    init(size: CGSize, isMini: Bool = false, aside: Float = 0, beside: Float = 0) {
        self.size = size
        let w = Float(max(1, size.width)), h = Float(max(1, size.height))
        // Moved up a little, because the button below weighs more than the title above.
        let up: Float = isMini ? 0 : 2 * (h < 700 ? 12 : 14) / h
        // In a wide or a narrow window the cube is as large as its shorter side allows.
        let far = (isMini ? 4.7 : 6.9) / 2 / tan(Self.lens) * max(1, 1.24 / (w / h))
        let e = simd_normalize(SIMD3<Float>(1, 0.8, 1)), at = e * far
        let x = simd_normalize(simd_cross([0, 1, 0], e)), y = simd_cross(e, x), near = max(1, far - 5), end = far + 5, k = 1 / tan(Self.lens)
        let look = float4x4(rows: [SIMD4(x, -simd_dot(x, at)), SIMD4(y, -simd_dot(y, at)), SIMD4(e, -simd_dot(e, at)), [0, 0, 0, 1]])
        // Beside a list: at the place where an opened piece stands beside its own.
        let zoom = 1 + (Self.small * 2 * far * tan(Self.lens) / h - 1) * beside
        let right = Self.right * aside + (2 * Float(InsideBody.side.x) / w - 1) * beside, above = up * (1 - beside) + (1 - 2 * Float(InsideBody.side.y)) * beside
        let lens = float4x4(rows: [[k * h / w * zoom, 0, -right, 0], [0, k * zoom, -above, 0], [0, 0, end / (near - end), end * near / (near - end)], [0, 0, -1, 0]])
        view = lens * look
        eye = at
    }

    func point(of world: SIMD3<Float>) -> CGPoint {
        let c = view * SIMD4(world, 1)
        return CGPoint(x: CGFloat(c.x / c.w * 0.5 + 0.5) * size.width, y: CGFloat(0.5 - c.y / c.w * 0.5) * size.height)
    }
    /// The direction in which the eye looks at a point of the window.
    func ray(at p: CGPoint) -> SIMD3<Float> {
        let clip = SIMD4<Float>(Float(p.x / size.width) * 2 - 1, 1 - Float(p.y / size.height) * 2, 0.5, 1), w = view.inverse * clip
        return simd_normalize(SIMD3(w.x, w.y, w.z) / w.w - eye)
    }
}
