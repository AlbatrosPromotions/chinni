import ChinniCore
import MetalKit
import simd

/// One painted tile on the map plate. Angles are turns, clockwise from the top; radii are fractions of the plate.
struct MapTile: Equatable {
    var id: Int
    var from: Float, to: Float
    var inner: Float, outer: Float
    var color: SIMD3<Float>
    var alpha: Float = 1

    func mixed(with b: MapTile, _ t: Float) -> MapTile {
        func m(_ a: Float, _ b: Float) -> Float { a + (b - a) * t }
        return MapTile(id: b.id, from: m(from, b.from), to: m(to, b.to), inner: m(inner, b.inner), outer: m(outer, b.outer),
                       color: color + (b.color - color) * t, alpha: m(alpha, b.alpha))
    }
}

/// What the renderer should show, and what it should grow out of. A new `stamp` starts a new movement.
struct MapScene: Equatable {
    var stamp = 0
    /// Same order and ids as `tiles`.
    var start: [MapTile] = []
    var tiles: [MapTile] = []
    var duration = 0.7
    /// The painted pattern shown before anything was read. It turns with the plate; a real map stands still.
    var isOrnament = false
    static func == (a: MapScene, b: MapScene) -> Bool { a.stamp == b.stamp }

    /// Blues in the order folders get them: the bigger the folder, the deeper the blue. The steps of lightness
    /// (checked with a palette validator) keep neighbours apart for colour-blind eyes too, and skip the middle one that carries no lettering well.
    static let glazes: [SIMD3<Float>] = [
        [0.037, 0.210, 0.462], [0.065, 0.279, 0.594], [0.136, 0.358, 0.698],
        [0.298, 0.500, 0.815], [0.402, 0.578, 0.853], [0.510, 0.656, 0.882],
    ]
    /// Unpainted grey, for what has no folder of its own.
    static let clay: SIMD3<Float> = [0.600, 0.620, 0.650]
    static let ink: SIMD3<Float> = [0.150, 0.225, 0.330]
    /// Lettering that can be read on a tile of this colour.
    static func isPale(_ c: SIMD3<Float>) -> Bool { 0.2126 * pow(c.x, 2.2) + 0.7152 * pow(c.y, 2.2) + 0.0722 * pow(c.z, 2.2) > 0.25 }
    static let porcelain: SIMD3<Float> = [0.930, 0.915, 0.880]

    /// The rings follow the thrown shape: two in the well and on its wall, two on the rim.
    static let rings: [ClosedRange<Float>] = [0.318...0.492, 0.502...0.690, 0.702...0.822, 0.832...0.932]
    static let well: Float = 0.300

    static let ornament: MapScene = {
        var tiles: [MapTile] = []
        for (ring, count) in [8, 16, 32, 64].enumerated() {
            for i in 0..<count {
                let hue = glazes[(i * 8 / count) % 2 == 0 ? 0 : 3]
                tiles.append(MapTile(id: -1_000_000_000 - ring * 1_000 - i, from: Float(i) / Float(count), to: Float(i + 1) / Float(count),
                                     inner: rings[ring].lowerBound, outer: rings[ring].upperBound,
                                     color: hue + (porcelain - hue) * (Float(ring) * 0.16 + (i % 2 == 0 ? 0 : 0.12))))
            }
        }
        return MapScene(stamp: -1, start: tiles, tiles: tiles, duration: 0.01, isOrnament: true)
    }()
}

/// Paints the tiles into a texture that the plate shader then puts under its glaze.
@MainActor
final class MapPainter {
    private struct Tile {
        var span = SIMD4<Float>()  // from, to in radians; inner, outer
        var color = SIMD4<Float>()
        var glow = SIMD4<Float>()
    }
    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    let blank: MTLTexture
    private var canvas: MTLTexture?
    private var shown: [MapTile] = []
    private var start: [MapTile] = []
    private var scene = MapScene(stamp: .min)
    private var progress = 1.0
    private var glow: [Int: Float] = [:]
    private var lit: Set<Int> = []
    private var stale = true
    /// How far the painting is turned. It follows the spinning plate until a real map appears, then settles upright.
    private(set) var turn = 0.0
    private var turnStart = 0.0

    init?(device: MTLDevice, library: MTLLibrary) {
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "tileVertex")
        d.fragmentFunction = library.makeFunction(name: "tileFragment")
        let c = d.colorAttachments[0]!
        c.pixelFormat = .bgra8Unorm
        c.isBlendingEnabled = true
        c.sourceRGBBlendFactor = .one
        c.destinationRGBBlendFactor = .oneMinusSourceAlpha
        c.sourceAlphaBlendFactor = .one
        c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: d), let blank = Self.texture(device, 1, filled: true) else { return nil }
        self.device = device
        self.pipeline = pipeline
        self.blank = blank
        blank.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [UInt8](repeating: 0, count: 4), bytesPerRow: 4)
    }

    private static func texture(_ device: MTLDevice, _ side: Int, filled: Bool = false) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: side, height: side, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        // Intel Macs cannot share textures between the processor and the graphics card.
        d.storageMode = !filled ? .private : device.hasUnifiedMemory ? .shared : .managed
        return device.makeTexture(descriptor: d)
    }

    var resting: Bool { progress >= 1 && !stale && glow.allSatisfy { $0.value == (lit.contains($0.key) ? 1 : 0) } }

    func aim(_ next: MapScene, lit: Set<Int>, instantly: Bool) {
        self.lit = lit
        for id in lit where glow[id] == nil { glow[id] = 0 }
        guard next.stamp != scene.stamp else { return }
        // Tiles already on the plate move on from where they are, even in the middle of another movement.
        let now = Dictionary(shown.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        start = next.start.map { now[$0.id] ?? $0 }
        // What the new picture does not have fades where it stands.
        let kept = Set(next.tiles.map(\.id))
        let leaving = shown.filter { !kept.contains($0.id) && $0.alpha > 0.01 }
        start += leaving
        scene = next
        scene.tiles += leaving.map { var t = $0; t.alpha = 0; return t }
        turn = (turn + .pi).truncatingRemainder(dividingBy: 2 * .pi) - .pi
        turnStart = turn
        progress = instantly ? 1 : 0
        stale = true
    }

    func step(_ dt: Double, spin: Double) {
        if scene.isOrnament { turn += spin * dt }
        if progress < 1 {
            progress = min(1, progress + dt / scene.duration)
            stale = true
        }
        if !scene.isOrnament { turn = turnStart * (1 - Double(ease)) }
        for (id, value) in glow {
            let goal: Float = lit.contains(id) ? 1 : 0
            guard value != goal else { if goal == 0 { glow[id] = nil }; continue }
            let next = value + (goal - value) * Float(1 - exp(-dt * 16))
            glow[id] = abs(next - goal) < 0.01 ? goal : next
            stale = true
        }
    }

    /// Quick off the mark, long to settle.
    private var ease: Float { let t = Float(progress); return t >= 1 ? 1 : 1 - pow(1 - t, 3.4) }

    /// Returns the painted texture, repainting only when something moved.
    func paint(_ buffer: MTLCommandBuffer, side: Int) -> MTLTexture {
        let side = min(2400, max(64, side))
        if canvas.map({ abs($0.width - side) > max(2, side / 50) }) ?? true { canvas = Self.texture(device, side); stale = true }
        guard let canvas else { return blank }
        guard stale else { return canvas }
        let t = ease
        shown = zip(start, scene.tiles).map { $0.mixed(with: $1, t) }
        if progress >= 1 { stale = false; shown.removeAll { $0.alpha < 0.01 } }
        var tiles = shown.compactMap { tile -> Tile? in
            guard tile.to - tile.from > 0.0004, tile.alpha > 0.005 else { return nil }
            return Tile(span: [tile.from * 2 * .pi, tile.to * 2 * .pi, tile.inner, tile.outer], color: SIMD4(tile.color, tile.alpha),
                        glow: [glow[tile.id] ?? 0, 0, 0, 0])
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = canvas
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return blank }
        if !tiles.isEmpty, let data = device.makeBuffer(bytes: &tiles, length: MemoryLayout<Tile>.stride * tiles.count, options: .storageModeShared) {
            var pixel = 2 / Float(canvas.width)
            e.setRenderPipelineState(pipeline)
            e.setVertexBuffer(data, offset: 0, index: 0)
            e.setVertexBytes(&pixel, length: 4, index: 1)
            e.setFragmentBytes(&pixel, length: 4, index: 1)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 130, instanceCount: tiles.count)
        }
        e.endEncoding()
        return canvas
    }

    /// Jumps to the end of whatever is moving, for still pictures.
    func finish() { progress = 1; stale = true; if !scene.isOrnament { turn = 0 } }
}

let mapShaderSource = #"""
struct Tile { float4 span; float4 color; float4 glow; };
struct TileOut { float4 position [[position]]; float2 p; float4 span [[flat]]; float4 color [[flat]]; float glow [[flat]]; };

// A strip that follows the arc, a little wider than the tile itself. The fragment cuts the exact edge.
vertex TileOut tileVertex(uint vid [[vertex_id]], uint id [[instance_id]], constant Tile *tiles [[buffer(0)]], constant float &pixel [[buffer(1)]]) {
    Tile t = tiles[id];
    float along = float(vid / 2) / 64.0;
    float pad = 3 * pixel;
    float a = mix(t.span.x - pad / t.span.z, t.span.y + pad / t.span.z, along);
    // Chords cut inside the arc, so the outer edge stands off by the worst sagitta.
    float bulge = 1 / cos((t.span.y - t.span.x + 2 * pad) / 128.0);
    float r = (vid & 1) ? (t.span.w + pad) * bulge : t.span.z - pad;
    float2 p = r * float2(sin(a), cos(a));
    return { float4(p, 0, 1), p, t.span, t.color, t.glow.x };
}

fragment float4 tileFragment(TileOut in [[stage_in]], constant float &pixel [[buffer(1)]]) {
    float r = length(in.p), mid = (in.span.x + in.span.y) * 0.5, half_ = (in.span.y - in.span.x) * 0.5;
    float a = atan2(in.p.x, in.p.y) - mid;
    a -= 2 * M_PI_F * round(a / (2 * M_PI_F));
    // Distance to a tile with softly rounded corners, measured along the arc. A full circle has no ends.
    float gap = half_ > 3.1405 ? -1.0 : min(0.0036, half_ * r * 0.30);
    float2 size = float2(half_ * r - gap, (in.span.w - in.span.z) * 0.5);
    float round_ = min(0.011, min(size.x, size.y) * 0.8);
    float2 d = abs(float2(a * r, r - (in.span.z + in.span.w) * 0.5)) - size + round_;
    float edge = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - round_;
    float cover = smoothstep(pixel * 0.9, -pixel * 0.9, edge) * in.color.a;
    // Glaze pools and darkens along the edge of every tile.
    float pool = smoothstep(-0.016, 0.0, edge);
    float3 c = in.color.rgb * (1 - 0.16 * pool * (1 - in.glow));
    c = mix(c, min(float3(1), c * 1.22 + 0.075), in.glow);
    return float4(c * cover, cover);
}
"""#
