import CoreGraphics
import MetalKit
import simd

/// Window frost: plumes of ice that start at the edge, curl inward and throw off barbs on both sides, longest near the root like those of a feather.
/// A needle stops where another one already is, which is what makes the plumes fit into each other. Every piece knows when it froze,
/// so the same drawing can be shown at any stage, and backwards while it melts.
struct Frost: Sendable {
    struct Needle: Sendable { var from: SIMD2<Float>, to: SIMD2<Float>, birth: Float, width: Float }
    private(set) var needles: [Needle] = []

    /// A plate of radius 1 around zero.
    static func plate(seed: UInt64 = 4) -> Frost {
        var dice = Dice(state: seed), starts: [Tip] = [], turn = Float(0), n = 0
        while turn < 2 * .pi - 0.05 {
            // A long plume, then a short one: a rim of equal feathers would look combed.
            let isLong = n % 2 == 0, way: Float = dice.next() < 0.5 ? -1 : 1
            starts.append(Tip(at: SIMD2(cos(turn), sin(turn)) * 0.962, heading: turn + .pi - way * dice.between(0.15, 0.55), bend: way * dice.between(0.012, 0.030),
                              wait: Int(dice.between(0, isLong ? 8 : 22)), whole: Int(isLong ? dice.between(48, 84) : dice.between(18, 36))))
            turn += dice.between(0.11, 0.21)
            n += 1
        }
        // Later the middle freezes by itself, from a few crystals of its own.
        for _ in 0..<26 {
            let r = 0.70 * dice.next().squareRoot(), t = dice.between(0, 2 * .pi), at = SIMD2(cos(t), sin(t)) * r, first = dice.between(0, .pi), wait = Int(dice.between(26, 74) - r * 22)
            for arm in 0..<6 { starts.append(Tip(at: at, heading: first + Float(arm) * .pi / 3, bend: dice.between(-0.02, 0.02), wait: wait, whole: Int(dice.between(9, 26)))) }
        }
        return grow(starts, step: 0.0105, dice: &dice) { simd_length($0) < 0.975 }
    }

    /// A card of the given size in points, frozen from all four sides.
    static func card(_ size: SIMD2<Float>, seed: UInt64) -> Frost {
        var dice = Dice(state: seed), starts: [Tip] = []
        let around = 2 * (size.x + size.y)
        var way = dice.between(0, 14)
        while way < around {
            var w = way
            let (at, heading): (SIMD2<Float>, Float)
            if w < size.x { (at, heading) = ([w, 0.5], .pi / 2) } else {
                w -= size.x
                if w < size.y { (at, heading) = ([size.x - 0.5, w], .pi) } else {
                    w -= size.y
                    (at, heading) = w < size.x ? ([size.x - w, size.y - 0.5], -.pi / 2) : ([0.5, size.y - (w - size.x)], 0)
                }
            }
            let side: Float = dice.next() < 0.5 ? -1 : 1
            starts.append(Tip(at: at, heading: heading - side * dice.between(0.2, 0.8), bend: side * dice.between(0.02, 0.05), wait: Int(dice.between(0, 9)), whole: Int(dice.between(8, 30))))
            way += dice.between(10, 24)
        }
        return grow(starts, step: 1.9, dice: &dice) { $0.x > 0 && $0.y > 0 && $0.x < size.x && $0.y < size.y }
    }

    /// The end of a growing needle. `whole` is how long it may become, in steps.
    private struct Tip {
        var at: SIMD2<Float>, heading: Float, bend: Float, wait: Int, whole: Int, level = 0, age = 0, family = 0, parent = -1
        init(at: SIMD2<Float>, heading: Float, bend: Float, wait: Int, whole: Int) { self.at = at; self.heading = heading; self.bend = bend; self.wait = wait; self.whole = whole }
    }

    private static func grow(_ starts: [Tip], step: Float, dice: inout Dice, inside: (SIMD2<Float>) -> Bool) -> Frost {
        var out = Frost(), tips = starts, taken: [SIMD2<Int32>: Int] = [:], families = 0, tick = 0
        for i in tips.indices { families += 1; tips[i].family = families }
        func cell(_ p: SIMD2<Float>) -> SIMD2<Int32> { SIMD2<Int32>(p / (step * 0.98), rounding: .down) }
        while !tips.isEmpty, tick < 900 {
            var next: [Tip] = []
            for var t in tips {
                if t.wait > 0 { t.wait -= 1; next.append(t); continue }
                let to = t.at + SIMD2(cos(t.heading), sin(t.heading)) * step, c = cell(to)
                if !inside(to) || t.age >= t.whole { continue }
                if let who = taken[c], who != t.family, !(t.age < 2 && (who == t.parent || t.level == 0)) { continue }
                if t.level < 2 || taken[c] == nil { taken[c] = t.family }
                let ending = 1 - Float(t.age) / Float(t.whole)
                out.needles.append(Needle(from: t.at, to: to, birth: Float(tick), width: [1.0, 0.56, 0.34][t.level] * (0.45 + 0.55 * ending)))
                t.at = to
                t.heading += t.bend
                t.age += 1
                let every = t.level == 0 ? 2 : 3
                if t.level < 2, t.age > 1, t.age % every == 0 {
                    let long = t.level == 0 ? Float(t.whole) * 0.40 * pow(ending, 0.8) : 3 * ending
                    for side in [Float(-1), 1] where long >= 2 {
                        families += 1
                        var barb = Tip(at: to, heading: t.heading + side * (t.level == 0 ? 0.86 : 1.0), bend: -side * 0.012 + t.bend * 0.3, wait: t.level == 0 ? 1 : 3, whole: Int(long * dice.between(0.75, 1.1)))
                        (barb.level, barb.family, barb.parent) = (t.level + 1, families, t.family)
                        next.append(barb)
                    }
                }
                if t.level > 0 { t.wait = 1 }
                next.append(t)
            }
            tips = next
            tick += 1
        }
        let last = max(1, out.needles.map(\.birth).max() ?? 1)
        for i in out.needles.indices { out.needles[i].birth /= last }
        return out
    }

    /// The same numbers every time: a project keeps its own frost.
    struct Dice {
        var state: UInt64
        mutating func next() -> Float {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            return Float((z ^ (z >> 31)) >> 40) / Float(1 << 24)
        }
        mutating func between(_ a: Float, _ b: Float) -> Float { a + (b - a) * next() }
    }
}

/// The plate's frost as a picture for the shader: how much ice there is at a spot, and when it froze. Painted once, beside the window's own work.
@MainActor final class FrostArt {
    nonisolated static let side = 1024
    private(set) var texture: MTLTexture?
    private var isPainting = false
    private let device: MTLDevice, queue: MTLCommandQueue
    init(device: MTLDevice, queue: MTLCommandQueue) { self.device = device; self.queue = queue }

    func want(_ ready: @escaping @MainActor () -> Void) {
        guard texture == nil, !isPainting else { return }
        isPainting = true
        Task.detached(priority: .userInitiated) {
            let bytes = Self.paint()
            await MainActor.run { self.load(bytes); self.isPainting = false; ready() }
        }
    }
    /// At once, for still pictures.
    func make() { if texture == nil { load(Self.paint()) } }

    /// Pairs of bytes: ice, then birth.
    nonisolated private static func paint() -> [UInt8] {
        let needles = Frost.plate().needles, side = Self.side
        func layer(_ draw: (CGContext) -> Void) -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: side * side)
            bytes.withUnsafeMutableBytes { raw in
                guard let c = CGContext(data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
                c.translateBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
                c.scaleBy(x: CGFloat(side) / 2, y: CGFloat(side) / 2)
                c.setLineCap(.round)
                draw(c)
            }
            return bytes
        }
        func line(_ c: CGContext, _ n: Frost.Needle, _ width: CGFloat, _ gray: CGFloat) {
            c.setStrokeColor(gray: gray, alpha: 1)
            c.setLineWidth(width)
            c.move(to: CGPoint(x: CGFloat(n.from.x), y: CGFloat(n.from.y)))
            c.addLine(to: CGPoint(x: CGFloat(n.to.x), y: CGFloat(n.to.y)))
            c.strokePath()
        }
        let ice = layer { c in for n in needles.reversed() { line(c, n, 0.0022 + CGFloat(n.width) * 0.0052, 0.42 + 0.58 * CGFloat(n.width)) } }
        // Wider than the ice, so that its soft edge knows its time too. What froze first lies on top.
        let birth = layer { c in
            c.setFillColor(gray: 1, alpha: 1)
            c.fill(CGRect(x: -1, y: -1, width: 2, height: 2))
            for n in needles.reversed() { line(c, n, 0.022, CGFloat(n.birth) * 0.98) }
        }
        var out = [UInt8](repeating: 0, count: side * side * 2)
        for i in 0..<side * side { out[2 * i] = ice[i]; out[2 * i + 1] = birth[i] }
        return out
    }

    private func load(_ bytes: [UInt8]) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg8Unorm, width: Self.side, height: Self.side, mipmapped: true)
        guard let t = device.makeTexture(descriptor: d) else { return }
        t.replace(region: MTLRegionMake2D(0, 0, Self.side, Self.side), mipmapLevel: 0, withBytes: bytes, bytesPerRow: Self.side * 2)
        if let buffer = queue.makeCommandBuffer(), let e = buffer.makeBlitCommandEncoder() {
            e.generateMipmaps(for: t)
            e.endEncoding()
            buffer.commit()
        }
        texture = t
    }
}
