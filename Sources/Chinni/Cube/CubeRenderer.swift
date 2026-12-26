import AppKit
import Metal
import QuartzCore
import simd

/// The same layout as `Scene` in `CubeShader`.
private struct Scene {
    typealias F4 = SIMD4<Float>
    var view = matrix_identity_float4x4, sunView = matrix_identity_float4x4, toRoot = matrix_identity_float4x4, toInside = matrix_identity_float4x4
    var eye = F4(), sun = F4(), sunColor = F4(), rim = F4(), paint = F4(), deep = F4(), hot = F4()
    var sky = (F4(), F4(), F4(), F4(), F4(), F4(), F4(), F4(), F4())
    var lampAt = (F4(), F4(), F4(), F4()), lampX = (F4(), F4(), F4(), F4()), lampY = (F4(), F4(), F4(), F4()), lampInk = (F4(), F4(), F4(), F4())
    var stage = F4(), window = F4(), skyTop = F4(), skyLow = F4(), skyGlow = F4()
}
private struct Box {
    var place = matrix_identity_float4x4
    /// Half its size, and how round its edges are.
    var half = SIMD4<Float>()
    /// Its colour, and what it is made of.
    var ink = SIMD4<Float>()
    var more = SIMD4<Float>()
    /// Which sign is cut into it, or -1, and in what colour.
    var mark = SIMD4<Float>(-1, 0, 0, 0)
    /// How large the sign is and how far from the middle, which of the boxes stand near it, counted from where, and how many.
    var cut = SIMD4<Float>(0.4, 0.13, 0, 0)
    /// 1 for a piece of the opened cube, which has a frame of its own.
    var frame = SIMD4<Float>()
}
/// A box as the contact shade sees it, in the frame of its cube.
private struct Near { var at = SIMD4<Float>(), half = SIMD4<Float>() }
private struct Lamp {
    var place = matrix_identity_float4x4
    var size = SIMD4<Float>(), at = SIMD4<Float>(), act = SIMD4<Float>()
}
/// What a box is made of, and what a strip of light looks like. The numbers are those in the shader.
private enum Stuff { static let shell: Float = 0, disk: Float = 1, tile: Float = 2, ice: Float = 3, layer: Float = 4 }
private enum Light { static let even: Float = 0, points: Float = 1, layer: Float = 2 }

/// From `0xrrggbb`: as written, and as light adds up.
private func coded(_ hex: UInt32) -> SIMD3<Float> { SIMD3(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255)) / 255 }
private func ink(_ hex: UInt32) -> SIMD3<Float> {
    let c = coded(hex)
    func line(_ x: Float) -> Float { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    return SIMD3(line(c.x), line(c.y), line(c.z))
}
private func line(_ c: SIMD3<Float>) -> SIMD3<Float> { ink(UInt32(c.x * 255 + 0.5) << 16 | UInt32(c.y * 255 + 0.5) << 8 | UInt32(c.z * 255 + 0.5)) }
private func set<T>(_ t: inout T, _ n: Int, _ v: SIMD4<Float>) { withUnsafeMutableBytes(of: &t) { $0.bindMemory(to: SIMD4<Float>.self)[n] = v } }

/// What it takes to draw the cube. The first time after an update macOS translates the shader, which takes almost half a second,
/// so whoever must not wait for that has it made elsewhere.
struct CubeKit: @unchecked Sendable {
    let device: MTLDevice, queue: MTLCommandQueue
    let solid, shadow, light, room, around, bright, small, large, last, loose, ice: MTLRenderPipelineState
    let near, look: MTLDepthStencilState
    let corners, index: MTLBuffer, indexCount: Int
    let signs: MTLTexture

    static let samples = 4, solidFormat = MTLPixelFormat.rgba16Float, hdr = MTLPixelFormat.rg11b10Float, screen = MTLPixelFormat.bgra8Unorm

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        do {
            let library = try device.makeLibrary(source: cubeShaderSource, options: nil)
            func pipe(_ vertex: String, _ fragment: String?, _ format: MTLPixelFormat, samples: Int = 1, depth: MTLPixelFormat = .invalid, over: MTLBlendFactor? = nil) throws -> MTLRenderPipelineState {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = library.makeFunction(name: vertex)
                if let fragment {
                    d.fragmentFunction = library.makeFunction(name: fragment)
                    d.colorAttachments[0].pixelFormat = format
                }
                d.rasterSampleCount = samples
                d.depthAttachmentPixelFormat = depth
                if let over, let c = d.colorAttachments[0] {
                    c.isBlendingEnabled = true
                    c.sourceRGBBlendFactor = .one
                    c.sourceAlphaBlendFactor = .one
                    c.destinationRGBBlendFactor = over
                    c.destinationAlphaBlendFactor = over
                }
                return try device.makeRenderPipelineState(descriptor: d)
            }
            solid = try pipe("boxVertex", "boxFragment", Self.solidFormat, samples: Self.samples, depth: .depth32Float)
            ice = try pipe("boxVertex", "boxFragment", Self.solidFormat, samples: Self.samples, depth: .depth32Float, over: .oneMinusSourceAlpha)
            light = try pipe("lampVertex", "lampFragment", Self.solidFormat, samples: Self.samples, depth: .depth32Float)
            shadow = try pipe("shadeVertex", nil, .invalid, depth: .depth16Unorm)
            room = try pipe("pageVertex", "roomFragment", .rgb10a2Unorm)
            around = try pipe("pageVertex", "aroundFragment", Self.screen)
            bright = try pipe("pageVertex", "brightFragment", Self.hdr)
            small = try pipe("pageVertex", "smallFragment", Self.hdr)
            large = try pipe("pageVertex", "largeFragment", Self.hdr, over: .blendColor)
            last = try pipe("pageVertex", "lastFragment", Self.screen)
            loose = try pipe("pageVertex", "looseFragment", Self.screen)
        } catch {
            NSLog("Cube: \(error)")
            return nil
        }
        func depth(writes: Bool) -> MTLDepthStencilState? {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = .less
            d.isDepthWriteEnabled = writes
            return device.makeDepthStencilState(descriptor: d)
        }
        let mesh = Self.roundBox()
        guard let near = depth(writes: true), let look = depth(writes: false), let signs = CubeSigns.texture(device, queue),
              let corners = device.makeBuffer(bytes: mesh.corners, length: mesh.corners.count * 4), let index = device.makeBuffer(bytes: mesh.index, length: mesh.index.count * 2) else { return nil }
        self.near = near
        self.look = look
        self.signs = signs
        self.corners = corners
        self.index = index
        indexCount = mesh.index.count
    }

    /// Everything solid is a box with rounded edges. The corners are kept apart from the size, so that any size keeps the same edge.
    private static func roundBox() -> (corners: [Float], index: [UInt16]) {
        var corners: [Float] = [], index: [UInt16] = []
        let turns = 4, steps = (0...turns).map { tan(Float($0) / Float(turns) * .pi / 4) }
        let line: [(side: Float, slope: Float)] = steps.reversed().map { (-1, -$0) } + steps.map { (1, $0) }
        for face in 0..<6 {
            let axis = face / 2, sign: Float = face % 2 == 0 ? 1 : -1, from = UInt16(corners.count / 7), w = UInt16(line.count)
            for a in line {
                for b in line {
                    var side = SIMD3<Float>(), normal = SIMD3<Float>()
                    (side[axis], normal[axis]) = (sign, sign)
                    (side[(axis + 1) % 3], normal[(axis + 1) % 3]) = (a.side, a.slope)
                    (side[(axis + 2) % 3], normal[(axis + 2) % 3]) = (b.side, b.slope)
                    normal = simd_normalize(normal)
                    corners += [side.x, side.y, side.z, normal.x, normal.y, normal.z, Float(face)]
                }
            }
            for i in 0..<w - 1 {
                for j in 0..<w - 1 {
                    let p = from + i * w + j, quad = [p, p + w, p + 1, p + 1, p + w, p + w + 1]
                    index += sign > 0 ? quad : quad.reversed()
                }
            }
        }
        return (corners, index)
    }
}

/// Draws the cube, its light and the room it stands in.
///
/// Made for the M1: the cube is drawn sharp in its own part of the window, on the tiles of the chip and without a copy in memory. Its shadow, the glow
/// and the room are drawn anew only when something has moved by more than a breath.
@MainActor final class CubeRenderer {
    let device: MTLDevice
    let body = CubeBody()
    /// The piece that is open, if one is.
    let inside = InsideBody()
    /// The days of the disk, once the cube has given way to them.
    let days = DaysBody()
    /// Set in the panel of the menu bar, and then nothing else is drawn.
    let panel: BarBody?
    /// What stands open now.
    private var opening: CubeOpening? { panel.map(\.opening) ?? inside.opening }
    private var isMini: Bool { panel != nil }
    var isDark = false { didSet { if isDark != oldValue { wear() } } }

    private let kit: CubeKit
    private var queue: MTLCommandQueue { kit.queue }
    private let shade: MTLTexture
    /// Three pictures may be on their way at once, each with its own part of this.
    private let ring: MTLBuffer
    private static let slots = 3, slot = 128 * 1024
    private var turn = 0
    private var color, resolve, depth, page: MTLTexture?
    private var glow: [MTLTexture] = []
    /// How everything stood when the shadow and the glow were drawn last.
    private var stood: [SIMD4<Float>] = []
    private var scene = Scene(), sunView = matrix_identity_float4x4, sunSide = (x: SIMD3<Float>(), y: SIMD3<Float>())

    init?(kit: CubeKit?, panel: BarBody? = nil) {
        guard let kit else { return nil }
        self.panel = panel
        let device = kit.device, m = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth16Unorm, width: 1024, height: 1024, mipmapped: false)
        m.usage = [.renderTarget, .shaderRead]
        m.storageMode = .private
        guard let shade = device.makeTexture(descriptor: m), let ring = device.makeBuffer(length: Self.slots * Self.slot, options: [.storageModeShared, .cpuCacheModeWriteCombined]) else { return nil }
        self.device = device
        self.kit = kit
        self.shade = shade
        self.ring = ring
        wear()
        furnish()
    }

    // MARK: The room

    private func wear() {
        let d = isDark
        scene.rim = SIMD4(ink(d ? 0x3a4767 : 0xeef2fb), 1)
        scene.sunColor = SIMD4(ink(0xfff6ea), d ? 0.55 : 0.54)
        scene.sun.w = d ? 2.0 : 2.1
        scene.paint = SIMD4(ink(d ? 0x8ea4d6 : 0xdbe5fb), 0)
        // By day the light is a deep blue, or it would be lost on white. By night it is nearly white and glows.
        scene.deep = d ? [0.05, 0.3, 1.9, 1] : [0.02, 0.24, 1.7, 1]
        scene.hot = d ? [1.5, 2.3, 3.6, 1] : [1.1, 1.75, 2.7, 0]
        scene.skyTop = SIMD4(coded(d ? 0x121c38 : 0xc6d4f1), 1)
        scene.skyLow = SIMD4(coded(d ? 0x070c1c : 0x8ea9e0), 1)
        scene.skyGlow = d ? SIMD4(coded(0x3454a0), 0.55) : SIMD4(coded(0xe2ebfc), 0.95)
        stood = []
    }

    /// Four large soft lamps around the cube: polished edges mirror them, and dull surfaces get their light added up once and for all.
    private func furnish() {
        struct Pane { var at, x, y: SIMD3<Float>, w, h: Float, ink: SIMD3<Float> }
        func pane(_ at: SIMD3<Float>, _ w: Float, _ h: Float, _ hex: UInt32, _ strength: Float) -> Pane {
            let z = simd_normalize(-at), x = abs(z.y) > 0.999 ? SIMD3<Float>(0, 0, -1) : simd_normalize(simd_cross([0, 1, 0], z))
            return Pane(at: at, x: x, y: simd_cross(z, x), w: w, h: h, ink: ink(hex) * strength)
        }
        let panes = [pane([4, 9, 3], 9, 6, 0xffffff, 5), pane([-9, 3, 4], 5, 9, 0xfff3e4, 3.4), pane([9, 1, -3], 4, 9, 0xb9d2ff, 2.6), pane([0, -8, 0], 14, 14, 0x7f9bd8, 0.8)]
        for (i, p) in panes.enumerated() {
            set(&scene.lampAt, i, SIMD4(p.at, 0))
            set(&scene.lampX, i, SIMD4(p.x, p.w / 2))
            set(&scene.lampY, i, SIMD4(p.y, p.h / 2))
            set(&scene.lampInk, i, SIMD4(p.ink, 1))
        }
        // The first nine spherical harmonics of the room.
        var sums = [SIMD3<Float>](repeating: .zero, count: 9)
        let count = 6000, ground = ink(0xa9bbdf)
        for i in 0..<count {
            let y = 1 - 2 * (Float(i) + 0.5) / Float(count), r = sqrt(1 - y * y), a = Float(i) * 2.39996
            let d = SIMD3<Float>(cos(a) * r, y, sin(a) * r)
            var c = ground
            for p in panes {
                let f = simd_dot(d, simd_normalize(p.at))
                guard f > 0 else { continue }
                let hit = d * (simd_length(p.at) / f)
                if abs(simd_dot(hit, p.x)) < p.w / 2, abs(simd_dot(hit, p.y)) < p.h / 2 { c = p.ink }
            }
            let first: [Float] = [0.282095, 0.488603 * d.y, 0.488603 * d.z, 0.488603 * d.x, 1.092548 * d.x * d.y]
            let second: [Float] = [1.092548 * d.y * d.z, 0.315392 * (3 * d.z * d.z - 1), 1.092548 * d.x * d.z, 0.546274 * (d.x * d.x - d.y * d.y)]
            for (k, b) in (first + second).enumerated() { sums[k] += c * b * (4 * .pi / Float(count)) }
        }
        let shares: [Float] = [0.282095, 0.325735, 0.325735, 0.325735, 0.273137, 0.273137, 0.078848, 0.273137, 0.136569]
        for i in 0..<9 { set(&scene.sky, i, SIMD4(sums[i] * shares[i], 0)) }

        let to = simd_normalize(SIMD3<Float>(2.4, 10.5, 6.3)), x = simd_normalize(simd_cross([0, 1, 0], to)), y = simd_cross(to, x), s: Float = 1 / 2.3, far: Float = 7
        scene.sun = SIMD4(to, scene.sun.w)
        sunView = float4x4(rows: [SIMD4(x * s, 0), SIMD4(y * s, 0), SIMD4(-to / far, 0.5), [0, 0, 0, 1]])
        let along = simd_normalize(DaysBody.right - to * simd_dot(DaysBody.right, to))
        sunSide = (along, simd_cross(to, along))
    }
    /// The shadow of a long row: its picture is turned along it and drawn out to its length.
    private func sunView(over width: CGFloat) -> float4x4 {
        let to = SIMD3(scene.sun.x, scene.sun.y, scene.sun.z), long = Float(width) / 2 / DaysBody.unit + 0.3
        return float4x4(rows: [SIMD4(sunSide.x / long, 0), SIMD4(sunSide.y / 2.2, 0), SIMD4(-to / 10, 0.5), [0, 0, 0, 1]])
    }

    // MARK: One picture

    /// What is only needed while the cube is on screen.
    func letGo() {
        (color, resolve, depth, page) = (nil, nil, nil, nil)
        glow = []
        stood = []
    }

    private func texture(_ format: MTLPixelFormat, _ w: Int, _ h: Int, samples: Int = 1, onTile: Bool = false) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, w), height: max(1, h), mipmapped: false)
        if samples > 1 { d.textureType = .type2DMultisample; d.sampleCount = samples }
        d.usage = onTile ? .renderTarget : [.renderTarget, .shaderRead]
        d.storageMode = onTile ? .memoryless : .private
        return device.makeTexture(descriptor: d)
    }

    /// The part of the window that holds the cube, in pixels.
    private func stage(_ w: Int, _ h: Int) -> (x: Int, y: Int, w: Int, h: Int) {
        guard !isMini else { return (0, 0, w, h) }
        let sw = min(w, Int(Double(h) * 0.757)) & ~1, sh = min(h, Int(Double(h) * 0.92)) & ~1
        return ((w - sw) / 2, (h - sh) / 2, sw, sh)
    }
    /// Beside a list the cube stands at the edge of the window, beside the greeting in the right half, and its part of the picture goes there with it.
    private func follow(_ stage: inout (x: Int, y: Int, w: Int, h: Int), _ camera: CubeCamera, _ scale: Double) {
        let from = camera.point(of: .zero), middle = CubeCamera(size: camera.size).point(of: .zero)
        stage.x += Int((from.x - middle.x) * scale)
        stage.y += Int((from.y - middle.y) * scale)
        guard inside.shown != nil else { return }
        let to = camera.point(of: inside.place.p)
        stage.x += Int((to.x - from.x) * scale)
        stage.y += Int((to.y - from.y) * scale)
    }

    private func fit(_ w: Int, _ h: Int, _ stage: (x: Int, y: Int, w: Int, h: Int)) {
        if resolve?.width != stage.w || resolve?.height != stage.h {
            color = texture(CubeKit.solidFormat, stage.w, stage.h, samples: CubeKit.samples, onTile: true)
            depth = texture(.depth32Float, stage.w, stage.h, samples: CubeKit.samples, onTile: true)
            resolve = texture(CubeKit.solidFormat, stage.w, stage.h)
            stood = []
        }
        if page?.width != max(1, w / 2) || page?.height != max(1, h / 2) {
            page = texture(.rgb10a2Unorm, w / 2, h / 2)
            glow = (1...(isMini ? 5 : 7)).compactMap { texture(CubeKit.hdr, w >> $0, h >> $0) }
            stood = []
        }
    }

    /// `drawable` is shown as soon as the picture is ready; `isResizing` ties it to the edge of the window that is being pulled.
    func draw(to target: MTLTexture, size: CGSize, drawable: CAMetalDrawable? = nil, isResizing: Bool = false, waits: Bool = false) {
        let w = target.width, h = target.height, camera = isMini ? CubeCamera(size: size, isMini: true) : body.camera(size), scale = Double(w) / max(1, size.width)
        let row = days.shown.map { DaysFrame($0, size: size) }
        var stage = stage(w, h)
        if let row {
            // Room above for whatever is lifted, and below for what hangs.
            let top = Int((row.room.lowerBound - 40) * scale) & ~1
            stage = (0, top, w, min(h - top, Int((row.room.upperBound - row.room.lowerBound + 72) * scale)) & ~1)
        } else if !isMini { follow(&stage, camera, scale) }
        fit(w, h, stage)
        scene.view = row == nil ? camera.view : DaysBody.view(size)
        scene.eye = SIMD4(row == nil ? camera.eye : DaysBody.eye, 1)
        scene.toRoot = body.root.inverse
        scene.sunView = sunView
        if row != nil {
            scene.toInside = matrix_identity_float4x4
            scene.sunView = sunView(over: size.width)
        } else if let opening {
            scene.toInside = opening.root.inverse
            // The shadow is cast where the cube is.
            var m = matrix_identity_float4x4
            m.columns.3 = SIMD4(-opening.place.p, 1)
            scene.sunView = sunView * m
        }
        scene.stage = [Float(stage.x), Float(stage.y), Float(stage.w), Float(stage.h)]
        scene.window = [Float(w), Float(h), isDark ? 0.36 : 0.27, isMini ? 0 : CubeCamera.right * body.aside / 2]
        scene.deep.w = 1 + 0.024 * (panel?.breath ?? body.breath)
        scene.paint.w = panel?.level ?? body.full
        let things = row.map(row(_:)) ?? things()
        guard let b = queue.makeCommandBuffer(), let resolve, let color, let depth, let page, let first = glow.first else { return }

        turn = (turn + 1) % Self.slots
        var used = turn * Self.slot
        func keep<T>(_ list: [T]) -> Int {
            guard !list.isEmpty else { return used }
            let at = used
            list.withUnsafeBytes { bytes in
                ring.contents().advanced(by: at).copyMemory(from: bytes.baseAddress!, byteCount: bytes.count)
                used += (bytes.count + 255) & ~255
            }
            return at
        }
        let sceneAt = keep([scene]), boxesAt = keep(things.boxes), clearAt = keep(things.clear), lampsAt = keep(things.lamps), nearAt = keep(things.near)
        func box(_ e: MTLRenderCommandEncoder, _ count: Int) {
            e.drawIndexedPrimitives(type: .triangle, indexCount: kit.indexCount, indexType: .uint16, indexBuffer: kit.index, indexBufferOffset: 0, instanceCount: count)
        }
        func pass(_ to: MTLTexture, _ load: MTLLoadAction = .dontCare, _ draw: (MTLRenderCommandEncoder) -> Void) {
            let p = MTLRenderPassDescriptor()
            p.colorAttachments[0].texture = to
            p.colorAttachments[0].loadAction = load
            p.colorAttachments[0].storeAction = .store
            guard let e = b.makeRenderCommandEncoder(descriptor: p) else { return }
            e.setFragmentBuffer(ring, offset: sceneAt, index: 2)
            draw(e)
            e.endEncoding()
        }
        func fill(_ e: MTLRenderCommandEncoder) { e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }

        let now = standing(lamps: things.lamps.count), hasMoved = stood.count != now.count || zip(stood, now).contains { simd_reduce_max(abs($0 - $1)) > 0.004 }
        if hasMoved {
            stood = now
            let p = MTLRenderPassDescriptor()
            p.depthAttachment.texture = shade
            p.depthAttachment.loadAction = .clear
            p.depthAttachment.storeAction = .store
            p.depthAttachment.clearDepth = 1
            if let e = b.makeRenderCommandEncoder(descriptor: p) {
                e.setRenderPipelineState(kit.shadow)
                e.setDepthStencilState(kit.near)
                e.setDepthBias(1, slopeScale: 1.5, clamp: 0.01)
                e.setVertexBuffer(kit.corners, offset: 0, index: 0)
                e.setVertexBuffer(ring, offset: boxesAt, index: 1)
                e.setVertexBuffer(ring, offset: sceneAt, index: 2)
                box(e, things.boxes.count)
                e.endEncoding()
            }
        }

        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = color
        p.colorAttachments[0].resolveTexture = resolve
        p.colorAttachments[0].loadAction = .clear
        p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        p.colorAttachments[0].storeAction = .multisampleResolve
        p.depthAttachment.texture = depth
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.clearDepth = 1
        p.depthAttachment.storeAction = .dontCare
        if let e = b.makeRenderCommandEncoder(descriptor: p) {
            e.setCullMode(.back)
            e.setFrontFacing(.counterClockwise)
            // The view of the whole window, seen through the part that holds the cube.
            e.setViewport(MTLViewport(originX: Double(-stage.x), originY: Double(-stage.y), width: Double(w), height: Double(h), znear: 0, zfar: 1))
            e.setVertexBuffer(kit.corners, offset: 0, index: 0)
            e.setVertexBuffer(ring, offset: boxesAt, index: 1)
            e.setFragmentBuffer(ring, offset: boxesAt, index: 1)
            e.setVertexBuffer(ring, offset: sceneAt, index: 2)
            e.setFragmentBuffer(ring, offset: sceneAt, index: 2)
            e.setFragmentBuffer(ring, offset: nearAt, index: 3)
            e.setFragmentTexture(shade, index: 0)
            e.setFragmentTexture(kit.signs, index: 1)
            e.setRenderPipelineState(kit.solid)
            e.setDepthStencilState(kit.near)
            box(e, things.boxes.count)
            if !things.lamps.isEmpty {
                e.setRenderPipelineState(kit.light)
                e.setVertexBufferOffset(lampsAt, index: 1)
                e.setFragmentBufferOffset(lampsAt, index: 1)
                box(e, things.lamps.count)
            }
            if !things.clear.isEmpty {
                e.setRenderPipelineState(kit.ice)
                e.setDepthStencilState(kit.look)
                e.setVertexBufferOffset(clearAt, index: 1)
                e.setFragmentBufferOffset(clearAt, index: 1)
                box(e, things.clear.count)
            }
            e.endEncoding()
        }

        if hasMoved {
            func step(_ pipe: MTLRenderPipelineState, _ from: MTLTexture, _ to: MTLTexture) {
                pass(to) { e in e.setRenderPipelineState(pipe); e.setFragmentTexture(from, index: 0); e.setFragmentTexture(first, index: 1); fill(e) }
            }
            step(kit.bright, resolve, first)
            for i in 1..<glow.count { step(kit.small, glow[i - 1], glow[i]) }
            // Narrow near the light, wide and thin across the room.
            let shares: [Float] = [1, 0.5, 0.5, 0.7, 0.5, 0.8, 1]
            for i in (1..<glow.count).reversed() {
                pass(glow[i - 1], .load) { e in
                    let k = shares[i - 1]
                    e.setRenderPipelineState(kit.large)
                    e.setBlendColor(red: k, green: k, blue: k, alpha: k)
                    e.setFragmentTexture(glow[i], index: 0)
                    fill(e)
                }
            }
            if !isMini { step(kit.room, resolve, page) }
        }
        pass(target) { e in
            e.setFragmentTexture(resolve, index: 0)
            e.setFragmentTexture(first, index: 1)
            e.setFragmentTexture(page, index: 2)
            if !isMini { e.setRenderPipelineState(kit.around); fill(e) }
            let left = max(0, stage.x), top = max(0, stage.y), right = min(w, stage.x + stage.w), bottom = min(h, stage.y + stage.h)
            guard right > left, bottom > top else { return }
            e.setScissorRect(MTLScissorRect(x: left, y: top, width: right - left, height: bottom - top))
            e.setRenderPipelineState(isMini ? kit.loose : kit.last)
            fill(e)
        }
        if let drawable, !isResizing { b.present(drawable) }
        b.commit()
        if let drawable, isResizing { b.waitUntilScheduled(); drawable.present() }
        if waits { b.waitUntilCompleted() }
    }

    /// Everything the shadow and the glow depend on, without the breath.
    private func standing(lamps: Int) -> [SIMD4<Float>] {
        if let f = days.shown {
            return [[days.out, days.lit, Float(f.lit ?? -1), Float(f.turn)], [f.up, f.down, Float(f.days.count), Float(f.ahead ?? 0)]]
                + zip(days.towers, f.days).map { t, d in SIMD4(t.grown + 10 * (d.came.last?.to ?? 0), t.lift * 10, t.heat, t.hush + 10 * (d.went.last?.to ?? 0)) }
        }
        if let o = opening {
            let f = o.place
            var all = [SIMD4(f.p, f.size), f.q.vector, [o.out, Float(lamps), Float(o.stands.count), panel?.level ?? 0]]
            for s in o.stands {
                all.append(SIMD4(s.top.at, s.scale))
                all.append(SIMD4(s.top.half, s.act + s.heat))
                if let low = s.low { all.append(SIMD4(low.at, low.half.y)) }
            }
            return all
        }
        var all = CubePart.allCases.map { p in let g = body[p]; return SIMD4(g.at / (1 + body.breath * 0.014), g.open) }
        all += CubePart.mouths.map { SIMD4(body[$0].glow, body[$0].sign, 0, 0) }
        all.append(SIMD4(body.pose.vector))
        all.append([body.spring, body.wait, body.full, Float(lamps) + body.aside])
        all.append([body.beside, body.gone, 0, 0])
        return all
    }

    // MARK: What stands there

    private func things() -> (boxes: [Box], clear: [Box], lamps: [Lamp], near: [Near]) {
        var boxes: [Box] = [], clear: [Box] = [], lamps: [Lamp] = [], near: [Near] = []
        boxes.reserveCapacity(40)
        let away = panel == nil ? max(inside.away, body.gone) : 1
        if away < 0.999 { pieces(&boxes, &clear, &lamps, &near) }
        if let opening {
            let own = (boxes.count, clear.count, near.count)
            open(opening, &boxes, &clear, &lamps, &near)
            for i in own.0..<boxes.count { boxes[i].frame.x = 1 }
            for i in own.1..<clear.count { clear[i].frame.x = 1 }
            let count = SIMD2(Float(own.2), Float(near.count - own.2))
            for i in own.0..<boxes.count { (boxes[i].cut.z, boxes[i].cut.w) = (count.x, count.y) }
            for i in own.1..<clear.count { (clear[i].cut.z, clear[i].cut.w) = (count.x, count.y) }
        }
        // Metal wants a buffer even when nothing reads it.
        if near.isEmpty { near.append(Near()) }
        return (boxes, clear, lamps, near)
    }

    /// The cube of the Mac. While one piece opens, the others give way to it.
    private func pieces(_ boxes: inout [Box], _ clear: inout [Box], _ lamps: inout [Lamp], _ near: inout [Near]) {
        let root = body.root, h: Float = 0.5, round: Float = 0.032, shell = SIMD3(scene.rim.x, scene.rim.y, scene.rim.z), whole = SIMD4<Float>(h, h, h, round), away = max(inside.away, body.gone), small = 1 - away
        var middle = SIMD3<Float>()
        func at(_ p: SIMD3<Float>) -> float4x4 {
            var m = matrix_identity_float4x4
            if away > 0 { for i in 0..<3 { m[i] *= small } }
            m.columns.3 = SIMD4(away > 0 ? middle * (1 + 0.5 * away) + (p - middle) * small : p, 1)
            return root * m
        }
        func stand(_ p: SIMD3<Float>, _ half: SIMD3<Float>) {
            near.append(Near(at: SIMD4(away > 0 ? middle * (1 + 0.5 * away) + (p - middle) * small : p, 0), half: SIMD4(half * small, 0)))
        }
        for p in CubePart.allCases where p != inside.shown?.from {
            let g = body[p]
            middle = g.at
            switch p {
            case .junk, .agents, .large, .developer:
                let half = SIMD3<Float>(h, h / 2, h), low = g.at - [0, h / 2, 0], top = g.at + [0, h / 2 + g.open, 0], glow = g.glow * (isDark ? 1 : 1.25)
                boxes.append(Box(place: at(low), half: SIMD4(half, round), ink: SIMD4(shell, Stuff.shell), more: [inner(p.seat, up: true, down: p.seat.y > 0), glow, -1, 0]))
                boxes.append(Box(place: at(top), half: SIMD4(half, round), ink: SIMD4(shell, Stuff.shell), more: [inner(p.seat, up: p.seat.y == 0, down: true), glow, 1, 0], mark: mark(p)))
                stand(low, half)
                stand(top, half)
                if g.open > 0.003 { lamps += strips(p, g, at(g.at)) }
            case .ice:
                clear.append(Box(place: at(g.at), half: whole, ink: SIMD4(ink(isDark ? 0x7fb4ea : 0xb8dcff), Stuff.ice), more: .zero, mark: mark(p)))
                stand(g.at, [h, h, h])
            case .disk:
                boxes.append(Box(place: at(g.at), half: whole, ink: SIMD4(ink(0x1c4fd6), Stuff.disk)))
                stand(g.at, [h, h, h])
                if body.wait > 0.004 {
                    lamps.append(Lamp(place: at(g.at - [0, h + body.wait, 0]), size: [CubeBody.wide, body.wait, CubeBody.wide, Light.even], at: [0, 0, 0, body.wait], act: [1, 0, 0, 0]))
                }
            case .apps, .back:
                boxes.append(Box(place: at(g.at), half: whole, ink: SIMD4(shell, Stuff.shell), more: [inner(p.seat, up: true, down: false), 0, 0, 0]))
                stand(g.at, [h, h, h])
                if p == .apps { boxes += tiles(shell) { at(g.at + $0) } }
            }
        }
        for i in boxes.indices { boxes[i].cut.w = Float(near.count) }
        for i in clear.indices { clear[i].cut.w = Float(near.count) }
    }

    /// The opened piece, cut into its own.
    private func open(_ o: CubeOpening, _ boxes: inout [Box], _ clear: inout [Box], _ lamps: inout [Lamp], _ near: inout [Near]) {
        let root = o.root, shell = SIMD3(scene.rim.x, scene.rim.y, scene.rim.z), dim = ink(isDark ? 0x55659a : 0x8799c6), lit = ink(isDark ? 0xa9d0ff : 0x1c55e6)
        for s in o.stands where s.scale > 0.01 {
            let middle = s.middle
            func at(_ p: SIMD3<Float>) -> float4x4 {
                var m = matrix_identity_float4x4
                for i in 0..<3 { m[i] *= s.scale }
                m.columns.3 = SIMD4(middle + (p - middle) * s.scale, 1)
                return root * m
            }
            func add(_ b: InsideBody.Solid, _ color: SIMD3<Float>, _ stuff: Float, _ more: SIMD4<Float>, _ mark: SIMD4<Float> = [-1, 0, 0, 0], _ cut: SIMD4<Float> = .zero) {
                let one = Box(place: at(b.at), half: SIMD4(b.half, b.radius), ink: SIMD4(color, stuff), more: more, mark: mark, cut: cut)
                if stuff == Stuff.ice { clear.append(one) } else { boxes.append(one) }
                near.append(Near(at: SIMD4(middle + (b.at - middle) * s.scale, 0), half: SIMD4(b.half * s.scale, 0)))
            }
            func side(_ up: Bool, _ down: Bool) -> Float { s.isWhole ? Float((up ? 4 : 0) | (down ? 8 : 0)) : inner(s.seat, up: up, down: down) }
            if s.isLayer {
                add(s.top, s.isFree ? ink(isDark ? 0x8ea4d6 : 0xeef3ff) : ink(0x1c4fd6), s.isFree ? Stuff.shell : Stuff.layer, [0, 0, 0, s.heat * 0.4])
            } else if let low = s.low {
                let open = s.light?.half.y ?? 0, glow = min(1.2, s.act) * min(1, open * 26) * (isDark ? 1 : 1.25), color = s.isBright ? lit : dim, isUpper = s.seat.y > 0
                add(low, shell, Stuff.shell, [side(true, isUpper), glow, -1, 0])
                add(s.top, shell, Stuff.shell, [side(!s.isTall && !isUpper, true), glow, 1, 0], [s.sign.map { Float($0.rawValue) } ?? -1, color.x, color.y, color.z],
                    s.isWhole ? [0.52, 0, 0, 0] : [0.4, s.seat.x == s.seat.z ? 0 : 0.13, 0, 0])
            } else if s.spot == .tank {
                add(s.top, ink(0x1c4fd6), Stuff.disk, .zero)
            } else if s.spot == .ice {
                add(s.top, ink(isDark ? 0x7fb4ea : 0xb8dcff), Stuff.ice, .zero)
            } else {
                add(s.top, shell, Stuff.shell, [side(false, false), 0, 0, 0], o.isLocked ? [Float(CubeSign.lock.rawValue), lit.x, lit.y, lit.z] : [-1, 0, 0, 0], [0.62, 0, 0, 0])
            }
            if let l = s.light, l.half.y > 0.003 {
                lamps.append(Lamp(place: at(l.at), size: [l.half.x * 2, l.half.y, l.half.z * 2, Light.even], at: [0, 0, 0, l.half.y], act: [s.act, 0, 0, 0]))
            }
        }
    }

    /// A month of the disk: towers of what came, each on the tile of its day, and what went as clear blocks under it.
    private func row(_ f: DaysFrame) -> (boxes: [Box], clear: [Box], lamps: [Lamp], near: [Near]) {
        var boxes: [Box] = [], clear: [Box] = [], lamps: [Lamp] = [], near: [Near] = []
        guard let facts = days.shown else { return (boxes, clear, lamps, [Near()]) }
        let u = DaysBody.unit, shell = SIMD3(scene.rim.x, scene.rim.y, scene.rim.z), pale = ink(isDark ? 0x2c3a63 : 0xb9c9ec), ice = ink(isDark ? 0x7fb4ea : 0xc9e4ff)
        let inks = HistoryModel.inks(isDark).map(line), high = Float(f.scale) / u / DaysBody.tall, side = Float(f.pitch) * 0.70 / Float(2).squareRoot() / u, half = side / 2, round = min(0.012, half * 0.4)
        let thick: Float = 0.026, wide = half * 1.32, out = days.out * days.out * (3 - 2 * days.out), last = facts.days.count + (facts.ahead ?? 0) - 1
        func at(_ p: SIMD3<Float>) -> float4x4 {
            var m = matrix_identity_float4x4
            m.columns.3 = SIMD4(p, 1)
            return m
        }
        func tile(_ p: SIMD3<Float>, _ size: Float) -> Box {
            let half = max(0.001, wide * size)
            return Box(place: at(p - [0, thick / 2, 0]), half: SIMD4(half, thick / 2, half, min(0.008, half * 0.4)), ink: SIMD4(shell, Stuff.shell))
        }
        for i in 0...max(0, last) {
            let p = DaysBody.place(CGPoint(x: f.x(i), y: f.ground), in: f.size), from = (boxes.count, clear.count)
            guard i < facts.days.count else {
                // What is left until the disk is full, one empty place after another.
                if i < last { boxes.append(tile(p, 0.42 * out)) } else {
                    boxes.append(tile(p, out))
                    let tall = 0.5 * high * days.towers.reduce(1) { min($0, max(0, $1.grown)) }
                    if tall > 0.01 { boxes.append(Box(place: at(p + [0, tall / 2, 0]), half: [half, tall / 2, half, min(round, tall / 2.2)], ink: SIMD4(ink(isDark ? 0xe58a4c : 0xd9743a), Stuff.shell), more: [0, 0, 0, 0])) }
                }
                near.append(Near(at: SIMD4(p - [0, thick / 2, 0], 0), half: [half, thick / 2, half, 0]))
                near.append(near[near.count - 1])
                for k in from.0..<boxes.count { (boxes[k].cut.z, boxes[k].cut.w, boxes[k].frame.x) = (Float(near.count - 2), 2, 1) }
                continue
            }
            let t = days.towers[i], day = facts.days[i], grown = max(0, t.grown) * high, foot = p + [0, t.lift, 0]
            func own(_ b: DaysFacts.Block) -> SIMD3<Float> { simd_mix(inks[b.ink], pale, SIMD3(repeating: 0.85 * max(t.hush, facts.lit == nil || facts.lit == b.ink ? 0 : days.lit))) }
            boxes.append(tile(p, out))
            for b in day.came {
                let low = b.from * grown, h = max(0.008, (b.to - b.from) * grown - 0.012)
                guard grown > 0.01 else { break }
                let isLit = facts.lit == b.ink
                boxes.append(Box(place: at(foot + [0, low + h / 2, 0]), half: [half, h / 2, half, min(round, h / 2.2)], ink: SIMD4(own(b), Stuff.layer), more: [0, 0, 0, 0.30 * t.heat + (isLit ? 0.30 * days.lit : 0)]))
            }
            if t.lift > 0.002, !day.came.isEmpty { lamps.append(Lamp(place: at(p), size: [side * 0.86, t.lift, side * 0.86, Light.even], at: [0, 0, 0, t.lift], act: [1.15, 0, 0, 0])) }
            for b in day.went {
                let low = b.from * grown, h = max(0.008, (b.to - b.from) * grown - 0.012)
                guard grown > 0.01 else { break }
                let color = simd_mix(simd_mix(ice, inks[b.ink], SIMD3(repeating: 0.25)), pale, SIMD3(repeating: 0.7 * max(t.hush, facts.lit == nil || facts.lit == b.ink ? 0 : days.lit)))
                clear.append(Box(place: at(p - [0, Float(DaysBody.sill) / u / DaysBody.tall + low + h / 2, 0]), half: [half, h / 2, half, min(round, h / 2.2)], ink: SIMD4(color, Stuff.ice)))
            }
            let tall = (day.came.last?.to ?? 0) * grown / 2
            near.append(Near(at: SIMD4(p - [0, thick / 2, 0], 0), half: [half, thick / 2, half, 0]))
            near.append(Near(at: SIMD4(foot + [0, tall, 0], 0), half: [half, max(0.001, tall), half, 0]))
            // Only its own and those beside it can shade a tower.
            let first = max(0, near.count - 4), count = Float(near.count - first + (i + 1 < facts.days.count ? 2 : 0))
            for k in from.0..<boxes.count { (boxes[k].cut.z, boxes[k].cut.w, boxes[k].frame.x) = (Float(first), count, 1) }
            for k in from.1..<clear.count { (clear[k].cut.z, clear[k].cut.w, clear[k].frame.x) = (Float(first), 0, 1) }
        }
        return (boxes, clear, lamps, near)
    }

    /// Faces that look into the cube are of polished blue. One bit for each.
    private func inner(_ seat: SIMD3<Float>, up: Bool, down: Bool) -> Float {
        Float((seat.x > 0 ? 2 : 1) | (up ? 4 : 0) | (down ? 8 : 0) | (seat.z > 0 ? 32 : 16))
    }

    private func mark(_ p: CubePart) -> SIMD4<Float> {
        guard let sign = p.sign, !body.facts.hidden.contains(p) else { return [-1, 0, 0, 0] }
        let dim = ink(isDark ? 0x55659a : 0xb3c1df), lit = ink(p == .ice || !isDark ? 0x1c55e6 : 0xa9d0ff)
        let c = simd_mix(dim, lit, SIMD3(repeating: p == .ice ? 1 : body[p].sign))
        return [Float(sign.rawValue), c.x, c.y, c.z]
    }

    /// The light in a slit, shared out by size: junk as small points, agents in layers, projects side by side, large files as one.
    private func strips(_ p: CubePart, _ g: CubeBody.Piece, _ place: float4x4) -> [Lamp] {
        let list = body.facts.strips[p] ?? [], all = max(0.0001, body.facts.sum(p)), wide = CubeBody.wide
        // Emptied a moment ago: what is left of the slit still shines while it falls shut.
        guard !list.isEmpty else { return [Lamp(place: place, size: [wide, g.open, wide, Light.even], at: [0, 0, 0, g.open], act: [g.glow, 0, 0, 0])] }
        var from: Float = 0
        return list.map { one in
            let share = one.gb / all
            defer { from += share }
            var at = SIMD3<Float>(), size = SIMD3<Float>(wide, g.open, wide), kind = Light.even, act = CubeBody.act(one)
            switch p {
            case .agents:
                let thin = list.count > 1 ? 0.12 / Float(list.count) : 0
                kind = Light.layer
                at.y = (from + thin / 2) * g.open
                size.y = max(0.0005, (share - thin) * g.open)
            case .developer:
                at.z = -(from + share / 2 - 0.5) * wide
                size.z = max(0.0005, share * wide - (list.count > 1 ? 0.014 : 0))
            case .junk:
                kind = Light.points
                at.x = (from + share / 2 - 0.5) * wide
                size.x = share * wide
            default: act = g.glow
            }
            return Lamp(place: place, size: SIMD4(size, kind), at: SIMD4(at, g.open), act: [act, 0, 0, 0])
        }
    }

    /// Nine on each side. The larger the app, the further it stands out; a ticked one comes out more and is blue.
    private func tiles(_ shell: SIMD3<Float>, _ at: (SIMD3<Float>) -> float4x4) -> [Box] {
        let spots: [(x: Float, y: Float)] = [(0, 0), (1, 0), (0, 1), (-1, 0), (0, -1), (1, 1), (-1, 1), (-1, -1), (1, -1)], step: Float = 0.29, side: Float = 0.125
        return (0..<18).map { i in
            let a = i < body.facts.apps.count ? body.facts.apps[i] : .init(share: 0), s = spots[i / 2], isRight = i % 2 == 1
            let deep = 0.04 + 0.09 * a.share.squareRoot(), out = 0.5 + deep / 2 - 0.02 + (a.isTicked ? 0.07 : 0)
            let color = simd_mix(shell, ink(0x2f74ff), SIMD3(repeating: a.isTicked ? 0.9 : 0))
            return Box(place: at(isRight ? [out, s.y * step, -s.x * step] : [s.x * step, s.y * step, out]), half: SIMD4(isRight ? [deep / 2, side, side] : [side, side, deep / 2], min(0.034, deep * 0.48)),
                       ink: SIMD4(color, Stuff.tile), more: [0, 0, 0, a.isTicked ? 0.75 : 0])
        }
    }
}

/// What a piece is about.
enum CubeSign: Int, CaseIterable {
    case crossed, spark, large, code, flake
    case again, lines, check, talk, stack, glass, build, pack, dead, clock, record, copies, tray, month, lock
    /// Those of the panel in the menu bar.
    case processor, memory, wifi, battery, down, up, bin, headphones, mouse, keyboard, phone
}

/// Thin signs, all of one hand, to be cut into the pieces. Drawn on a field of 24 by 24, as signs of this kind usually are.
enum CubeSigns {
    private static func path(_ sign: CubeSign) -> CGPath {
        let p = CGMutablePath()
        func line(_ points: (CGFloat, CGFloat)...) { p.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) }) }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) { p.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r) }
        func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { p.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
        switch sign {
        // A sheet of paper that is crossed out.
        case .crossed:
            p.move(to: CGPoint(x: 11.5, y: 21.5))
            p.addArc(tangent1End: CGPoint(x: 4.5, y: 21.5), tangent2End: CGPoint(x: 4.5, y: 2.5), radius: 2)
            p.addArc(tangent1End: CGPoint(x: 4.5, y: 2.5), tangent2End: CGPoint(x: 14, y: 2.5), radius: 2)
            for (x, y) in [(14.0, 2.5), (19.5, 8), (19.5, 12)] { p.addLine(to: CGPoint(x: x, y: y)) }
            line((14, 2.5), (14, 8), (19.5, 8))
            line((16, 16.5), (21, 21.5)); line((21, 16.5), (16, 21.5))
        // A spark with two small ones.
        case .spark:
            let c = CGPoint(x: 11, y: 13), long: CGFloat = 9, waist: CGFloat = 1.9
            let tips = [CGPoint(x: c.x, y: c.y - long), CGPoint(x: c.x + long, y: c.y), CGPoint(x: c.x, y: c.y + long), CGPoint(x: c.x - long, y: c.y)]
            let turns = [CGPoint(x: c.x + waist, y: c.y - waist), CGPoint(x: c.x + waist, y: c.y + waist), CGPoint(x: c.x - waist, y: c.y + waist), CGPoint(x: c.x - waist, y: c.y - waist)]
            p.move(to: tips[0])
            for i in 0..<4 { p.addQuadCurve(to: tips[(i + 1) % 4], control: turns[i]) }
            p.closeSubpath()
            line((19.5, 1.5), (19.5, 6.5)); line((17, 4), (22, 4))
            p.addEllipse(in: CGRect(x: 2.8, y: 18.8, width: 2.4, height: 2.4))
        // Larger and larger.
        case .large:
            line((14, 10), (21, 3)); line((15, 3), (21, 3), (21, 9)); line((10, 14), (3, 21)); line((9, 21), (3, 21), (3, 15))
        // Code.
        case .code:
            line((7.5, 7), (2.5, 12), (7.5, 17)); line((16.5, 7), (21.5, 12), (16.5, 17)); line((14, 4), (10, 20))
        // Made anew.
        case .again:
            p.addArc(center: CGPoint(x: 12, y: 12), radius: 8.5, startAngle: -.pi * 0.22, endAngle: -.pi * 0.36, clockwise: false)
            line((19.6, 2.8), (19.2, 7.2), (14.8, 6.8))
        // What was written down.
        case .lines: line((4, 5), (20, 5)); line((4, 9.7), (15, 9.7)); line((4, 14.4), (18, 14.4)); line((4, 19), (11, 19))
        case .check: ring(12, 12, 9); line((7.8, 12.4), (10.8, 15.3), (16.3, 9))
        case .talk:
            p.move(to: CGPoint(x: 5, y: 21))
            p.addLine(to: CGPoint(x: 5, y: 17))
            p.addArc(tangent1End: CGPoint(x: 3, y: 16), tangent2End: CGPoint(x: 3, y: 4), radius: 2)
            for (a, b) in [((3.0, 3.5), (21.0, 3.5)), ((21, 3.5), (21, 17)), ((21, 17), (9, 17))] { p.addArc(tangent1End: CGPoint(x: a.0, y: a.1), tangent2End: CGPoint(x: b.0, y: b.1), radius: 2.5) }
            p.addLine(to: CGPoint(x: 9.4, y: 17))
            p.closeSubpath()
        // One upon another.
        case .stack:
            line((12, 2.5), (21.5, 7.5), (12, 12.5), (2.5, 7.5), (12, 2.5))
            line((2.5, 12), (12, 17), (21.5, 12)); line((2.5, 16.5), (12, 21.5), (21.5, 16.5))
        // Sand that has run out.
        case .glass:
            line((5.5, 2.5), (18.5, 2.5)); line((5.5, 21.5), (18.5, 21.5))
            line((7, 2.5), (7, 7), (17, 17), (17, 21.5)); line((17, 2.5), (17, 7), (7, 17), (7, 21.5))
        case .build: line((12, 2.5), (20.5, 7.2), (20.5, 16.8), (12, 21.5), (3.5, 16.8), (3.5, 7.2), (12, 2.5)); line((3.5, 7.2), (12, 12), (20.5, 7.2)); line((12, 12), (12, 21.5))
        // Brought from the network.
        case .pack: line((12, 3), (12, 15)); line((7, 10.2), (12, 15.2), (17, 10.2)); line((4, 16.5), (4, 20.5), (20, 20.5), (20, 16.5))
        // A phone that starts no more.
        case .dead: box(6, 2, 12, 20, 2.8); line((9.6, 9.6), (14.4, 14.4)); line((14.4, 9.6), (9.6, 14.4))
        case .clock: ring(12, 12, 9); line((12, 6.6), (12, 12.2), (15.8, 14.4))
        case .record: box(2.5, 3.5, 19, 13.5, 2.2); ring(12, 10.2, 2.9); line((8, 21), (16, 21)); line((12, 17), (12, 21))
        case .copies:
            box(8.5, 8.5, 12.5, 12.5, 2.2)
            line((5.5, 15.5), (5, 15.5)); p.addArc(tangent1End: CGPoint(x: 3, y: 15.5), tangent2End: CGPoint(x: 3, y: 5), radius: 2)
            p.addArc(tangent1End: CGPoint(x: 3, y: 3), tangent2End: CGPoint(x: 13, y: 3), radius: 2); p.addArc(tangent1End: CGPoint(x: 15.5, y: 3), tangent2End: CGPoint(x: 15.5, y: 5.5), radius: 2); p.addLine(to: CGPoint(x: 15.5, y: 5.5))
        // A box things came in.
        case .tray:
            line((12, 2.5), (12, 11)); line((8.4, 7.6), (12, 11.2), (15.6, 7.6))
            line((6.5, 8), (3, 14), (3, 20.5), (21, 20.5), (21, 14), (17.5, 8)); line((3, 14), (8.5, 14), (10, 16.8), (14, 16.8), (15.5, 14), (21, 14))
        case .month: box(3, 4.5, 18, 16.5, 2.2); line((3, 10), (21, 10)); line((8, 2.5), (8, 6.5)); line((16, 2.5), (16, 6.5))
        case .lock:
            box(4.5, 10.5, 15, 11, 2.4)
            p.move(to: CGPoint(x: 7.8, y: 10.5)); p.addLine(to: CGPoint(x: 7.8, y: 7)); p.addArc(center: CGPoint(x: 12, y: 7), radius: 4.2, startAngle: .pi, endAngle: 0, clockwise: false); p.addLine(to: CGPoint(x: 16.2, y: 10.5))
        case .processor:
            box(5.5, 5.5, 13, 13, 2.6); box(9.8, 9.8, 4.4, 4.4, 1)
            for x: CGFloat in [9.3, 14.7] { line((x, 2.5), (x, 5.5)); line((x, 18.5), (x, 21.5)); line((2.5, x), (5.5, x)); line((18.5, x), (21.5, x)) }
        case .memory:
            box(2.5, 6.5, 19, 10, 2.2)
            for x: CGFloat in [7.3, 12, 16.7] { line((x, 10.2), (x, 12.8)) }
            for x: CGFloat in [5.8, 10, 14, 18.2] { line((x, 16.5), (x, 19.8)) }
        case .wifi:
            for r: CGFloat in [2.6, 7.2, 11.8] {
                p.move(to: CGPoint(x: 12 + r * cos(-.pi * 0.77), y: 18.2 + r * sin(-.pi * 0.77)))
                p.addArc(center: CGPoint(x: 12, y: 18.2), radius: r, startAngle: -.pi * 0.77, endAngle: -.pi * 0.23, clockwise: false)
            }
        case .battery: box(2.5, 7, 16.5, 10, 2.6); line((21.6, 10.4), (21.6, 13.6)); line((6.3, 10.2), (6.3, 13.8)); line((9.8, 10.2), (9.8, 13.8))
        case .down: line((12, 3.5), (12, 20)); line((5, 13), (12, 20), (19, 13))
        case .up: line((12, 20.5), (12, 4)); line((5, 11), (12, 4), (19, 11))
        case .bin: line((4.2, 6.5), (19.8, 6.5)); line((9.2, 6.5), (9.2, 3.5), (14.8, 3.5), (14.8, 6.5)); line((6.4, 6.5), (7.3, 20.5), (16.7, 20.5), (17.6, 6.5))
        case .headphones:
            p.move(to: CGPoint(x: 3.8, y: 14)); p.addLine(to: CGPoint(x: 3.8, y: 12)); p.addArc(center: CGPoint(x: 12, y: 12), radius: 8.2, startAngle: .pi, endAngle: 0, clockwise: false); p.addLine(to: CGPoint(x: 20.2, y: 14))
            box(2.8, 13.5, 4.6, 7.2, 2); box(16.6, 13.5, 4.6, 7.2, 2)
        case .mouse: box(6.5, 2.8, 11, 18.4, 5.5); line((12, 7.2), (12, 10.6))
        case .keyboard:
            box(2, 6, 20, 12, 2.4); line((7.5, 14.4), (16.5, 14.4))
            for x: CGFloat in [6, 10, 14, 18] { line((x, 10), (x + 0.01, 10)) }
        case .phone: box(6, 2, 12, 20, 2.8); line((10.4, 18.6), (13.6, 18.6))
        // A flake of snow.
        case .flake:
            for k in 0..<6 {
                let turn = CGAffineTransform(translationX: 12, y: 12).rotated(by: CGFloat(k) * .pi / 3)
                p.addLines(between: [CGPoint(x: 0, y: 0), CGPoint(x: 0, y: -10.5)], transform: turn)
                p.addLines(between: [CGPoint(x: -3.4, y: -9.4), CGPoint(x: 0, y: -6), CGPoint(x: 3.4, y: -9.4)], transform: turn)
            }
        }
        return p
    }

    static func texture(_ device: MTLDevice, _ queue: MTLCommandQueue) -> MTLTexture? {
        let side = 256, count = CubeSign.allCases.count, d = MTLTextureDescriptor()
        d.textureType = .type2DArray
        d.pixelFormat = .r8Unorm
        d.width = side
        d.height = side
        d.arrayLength = count
        d.mipmapLevelCount = 8
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        for sign in CubeSign.allCases {
            guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue), let bytes = c.data else { return nil }
            c.setFillColor(gray: 0, alpha: 1)
            c.fill(CGRect(x: 0, y: 0, width: side, height: side))
            c.translateBy(x: 0, y: CGFloat(side))
            c.scaleBy(x: 1, y: -1)
            c.translateBy(x: 14, y: 14)
            c.scaleBy(x: 9.5, y: 9.5)
            c.setStrokeColor(gray: 1, alpha: 1)
            c.setLineWidth(sign == .flake ? 1.9 : 1.5)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.addPath(path(sign))
            c.strokePath()
            t.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, slice: sign.rawValue, withBytes: bytes, bytesPerRow: side, bytesPerImage: side * side)
        }
        guard let b = queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() else { return nil }
        e.generateMipmaps(for: t)
        e.endEncoding()
        b.commit()
        return t
    }
}
