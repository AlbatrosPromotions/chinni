import Foundation
import simd

/// What the cube in the panel of the menu bar has to show. Every page has a cube of its own: the pressed piece flies out and is cut again.
struct BarCube: Equatable {
    typealias Spot = InsideFacts.Spot
    struct Part: Equatable {
        var id: String
        var sign: CubeSign?
        /// How far its halves stand apart, 0...1. A piece with nothing in it is shut.
        var gap: Float
        /// The sentence above, or the button below, is about this one.
        var isLit = false
    }
    /// Another page, another cube.
    var page = ""
    /// The piece of the last cube that this one was.
    var from: Spot?
    /// The first stands lower left, then lower right, upper left, upper right. Up to three stand side by side.
    var parts: [Part] = []
    /// The blue pillar in front, and how full it is.
    var tank: Float?
    /// The pillar at the back has a name.
    var hasBack = false
    /// The middle of the cube from the top of its picture, and how wide it is there, in points.
    var y: CGFloat = 196, width: CGFloat = 206

    var key: String { page + " " + parts.map(\.id).joined(separator: " ") }
    static func height(_ gap: Float) -> Float { gap > 0 ? 0.04 + 0.4 * min(1, gap) : 0 }
    /// Never so high that a name would meet the words above or below.
    var opens: [Float] {
        let all = parts.map { Self.height($0.gap) }, s = InsideBody.sums(all), squeeze = min(1, (parts.count > 3 ? 0.72 : 0.5) / max(0.001, s.low + s.top))
        return all.map { $0 * squeeze }
    }
}

/// How that cube stands at this moment.
@MainActor final class BarBody {
    typealias Spot = InsideFacts.Spot
    typealias Stand = InsideBody.Stand
    typealias Frame = InsideBody.Frame

    var facts = BarCube() { didSet { if facts != oldValue { take(oldValue) } } }
    var hover: Spot?
    /// Where the pointer is, -1...1 across the picture and down it.
    var pointer = SIMD2<Float>()
    /// Whoever asked macOS for less motion gets a still picture of every state.
    var isStill = false
    /// Breathing costs a little, so it goes to sleep when nobody has touched anything for a while.
    var isAsleep = false
    var size = CGSize(width: 400, height: 410)
    /// How full the pillar in front is drawn.
    private(set) var level: Float = 0
    private(set) var breath: Float = 0
    private(set) var stands: [Stand] = []

    private var out: Float = 1, speed: Float = 0, since: Float = 0, opens: [Float] = [], acts: [Float] = [], near: [Spot: Float] = [:]
    private var seed = Frame(), aim = Frame(), lean = SIMD2<Float>(), phase: Float = 0, depth: Float = 0

    private func take(_ old: BarCube) {
        guard facts.key != old.key else { return }
        // The pressed piece is what the new cube grows out of; without one it comes from the middle.
        let was = place
        if let from = facts.from, let s = stands.first(where: { $0.spot == from }) {
            let p = was.matrix * SIMD4(s.middle, 1)
            seed = Frame(p: [p.x, p.y, p.z], q: was.q, size: was.size * 0.5)
        } else { seed = Frame(p: was.p, q: was.q, size: was.size * 0.6) }
        out = stands.isEmpty ? 1 : 0
        (speed, since) = (0, 0)
        opens = facts.parts.map { _ in 0 }
        acts = opens
        near = [:]
        hover = nil
        if old.tank == nil || facts.page != old.page { level = facts.tank ?? 0 }
    }

    // MARK: Moving

    func step(_ dt: Float, snap: Bool = false) {
        func ease(_ rate: Float) -> Float { snap ? 1 : 1 - exp(-dt * rate) }
        phase += dt * 6.283 * 0.12
        if phase > 6.283 { phase -= 6.283 }
        depth += ((isAsleep || isStill ? 0 : 1) - depth) * ease(0.9)
        breath = isStill ? 0 : sin(phase) * depth
        lean += ((isStill ? .zero : pointer) - lean) * ease(5)
        speed += ((1 - out) * 60 - 15 * speed) * dt
        out = snap ? 1 : min(1, max(0, out + speed * dt))
        if snap { speed = 0 }
        since = snap ? 9 : since + dt
        if opens.count != facts.parts.count { opens = facts.parts.map { _ in 0 }; acts = opens }
        let goals = facts.opens
        for i in opens.indices {
            opens[i] += ((since > 0.16 ? goals[i] : 0) - opens[i]) * ease(6)
            acts[i] += (light(i) - acts[i]) * ease(9)
        }
        for s in spots { near[s, default: 0] += ((hover == s ? 1 : 0) - near[s, default: 0]) * ease(9) }
        level += ((facts.tank ?? 0) - level) * ease(4)
        stands = stand()
        aim = goal()
    }
    private func light(_ i: Int) -> Float { facts.parts[i].gap <= 0 ? 0 : facts.parts[i].isLit ? 1.3 : hover == .part(i) ? 1 : 0.6 }
    private var spots: [Spot] { facts.parts.indices.map(Spot.part) + (facts.tank == nil ? [] : [.tank]) + (facts.hasBack ? [.rest] : []) }

    var place: Frame {
        let t = out * out * (3 - 2 * out)
        return Frame(p: simd_mix(seed.p, aim.p, SIMD3(repeating: t)), q: simd_slerp(seed.q, aim.q, t), size: seed.size + (aim.size - seed.size) * t)
    }
    var opening: CubeOpening { CubeOpening(stands: stands, place: place, out: out) }

    /// Nothing but the breath is left to move.
    var isResting: Bool {
        guard out > 0.999, abs(speed) < 0.002, since > 0.2, simd_distance(lean, isStill ? .zero : pointer) < 0.002, abs(level - (facts.tank ?? 0)) < 0.001 else { return false }
        let goals = facts.opens
        return opens.indices.allSatisfy { abs(opens[$0] - goals[$0]) < 0.001 && abs(acts[$0] - light($0)) < 0.01 } && spots.allSatisfy { abs(near[$0, default: 0] - (hover == $0 ? 1 : 0)) < 0.01 }
    }
    /// Fast asleep: the next picture would be the same as this one.
    var isStanding: Bool { isResting && (isStill || depth < 0.004) }

    // MARK: Standing

    /// Corners by how many pieces there are. In front stands the blue pillar where there is one; a cube is never seen with a hole at its sides.
    private static func seats(_ n: Int, hasTank: Bool) -> [SIMD3<Float>] {
        switch n {
        case 1 where !hasTank: [[1, 0, 1]]
        case ...2: [[0, 0, 1], [1, 0, 0]]
        case 3 where !hasTank: [[1, 0, 1], [0, 0, 1], [1, 0, 0]]
        default: [[0, 0, 1], [1, 0, 0], [0, 1, 1], [1, 1, 0]]
        }
    }
    private func stand() -> [Stand] {
        let n = facts.parts.count, hasTank = facts.tank != nil, seats = Self.seats(n, hasTank: hasTank), isQuarter = seats.count > 3, air = InsideBody.air
        let sums = isQuarter ? (max(opens[0], opens[1]), max(opens[2], n > 3 ? opens[3] : 0)) : (opens.max() ?? 0, 0), all = sums.0 + sums.1
        func lift(_ s: Spot) -> Float { near[s, default: 0] * InsideBody.raised }
        var out = facts.parts.indices.map { i in
            let p = facts.parts[i]
            return Stand.halves(.part(i), seat: seats[i], open: opens[i], all: all, air: air, lift: lift(.part(i)), isQuarter: isQuarter, act: acts[i], sign: p.sign, isBright: p.gap > 0)
        }
        // A place nothing takes stays a plain piece, shut.
        if n == 3, isQuarter { out.append(Stand.halves(.layer(0), seat: seats[3], open: 0, all: all, air: air, lift: 0, isQuarter: true, act: 0, sign: nil, isBright: false)) }
        for seat in [SIMD3<Float>(0, 0, 1), [1, 0, 0]] where !isQuarter && !seats.prefix(n).contains(seat) { out.append(Stand.post(nil, seat: seat, all: all, air: air)) }
        if hasTank { out.append(Stand.post(.tank, seat: [1, 0, 1], all: all, air: air, lift: lift(.tank))) }
        out.append(Stand.post(facts.hasBack ? .rest : nil, seat: [0, 0, 0], all: all, air: air, lift: lift(.rest)))
        return out
    }

    private var pose: simd_quatf { simd_quatf(angle: lean.x * 0.14, axis: [0, 1, 0]) * simd_quatf(angle: lean.y * 0.05, axis: simd_normalize([1, 0, -1])) }
    private func goal() -> Frame {
        let camera = CubeCamera(size: size, isMini: true)
        // From the left corner to the right one the cube is so wide in its own measure.
        let across = (1 + InsideBody.air) * Float(2).squareRoot()
        return Frame(p: camera.place(at: CGPoint(x: size.width / 2, y: facts.y)), q: pose, size: Float(facts.width) * camera.step / across)
    }

    // MARK: Pointing and naming

    func spot(at p: CGPoint) -> Spot? {
        guard out > 0.6 else { return nil }
        let camera = CubeCamera(size: size, isMini: true), found = stands.spot(in: place.matrix, from: camera.eye, along: camera.ray(at: p))
        if case .layer? = found { return nil }
        return found
    }

    /// Where every name stands. A name keeps its place while the figures change, so it is reckoned from halves that stand open like any other.
    static func labels(_ facts: BarCube, size: CGSize) -> [InsideBody.Label] {
        var usual = facts
        for i in usual.parts.indices { usual.parts[i].gap = 0.3 }
        let body = rest(usual, size: size), camera = CubeCamera(size: size, isMini: true), root = body.place.matrix
        return body.stands.compactMap { s in
            guard let spot = s.spot else { return nil }
            let r = s.reach(in: root, camera)
            switch spot {
            case .tank:
                // The front edge is this much of its whole height, the rest is the top. The words never lie across the surface.
                let edge = r.height * 0.785, surface = r.maxY - edge * CGFloat(facts.tank ?? 0), isDeep = r.maxY - surface > 76
                return .init(spot: spot, at: CGPoint(x: r.midX, y: isDeep ? min(surface + 32, r.maxY - 54) : surface - 36), side: isDeep ? .upon : .clear)
            case .rest: return .init(spot: spot, at: CGPoint(x: r.midX, y: r.minY - 6), side: .above)
            case .part where s.seat.x == s.seat.z: return .init(spot: spot, at: CGPoint(x: r.midX, y: r.maxY + 6), side: .below)
            case .part: return s.seat.x < s.seat.z ? .init(spot: spot, at: CGPoint(x: r.minX - 10, y: r.midY), side: .left) : .init(spot: spot, at: CGPoint(x: r.maxX + 10, y: r.midY), side: .right)
            case .ice, .layer: return nil
            }
        }
    }
    static func rest(_ facts: BarCube, size: CGSize) -> BarBody {
        let body = BarBody()
        body.isStill = true
        body.size = size
        body.facts = facts
        body.step(0, snap: true)
        return body
    }
}
