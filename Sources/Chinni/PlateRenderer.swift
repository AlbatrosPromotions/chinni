import MetalKit
import simd

/// Where the plate should be and how it should look. The renderer animates towards it.
struct PlateTarget: Equatable {
    /// Fraction of the view, origin top left.
    var center = CGPoint(x: 0.7, y: 0.5)
    var radius: CGFloat = 230
    var dust: Double = 0.6
    var scanning = false
    /// 0 is untouched, 1 is fully swept.
    var sweep: Double = 0
    /// The sweep may stop anywhere and go back. Dust flies only while it moves.
    var isResting = false
    var spinning = false
    /// Increase to send one gleam across the glaze.
    var gleam = 0
    var style: PlateStyle = .home
    /// Only the disk map has these: its painting, and the tiles under the pointer.
    var scene: MapScene?
    var lit: Set<Int> = []
}

struct PlateStyle: Equatable {
    var motif: Int
    var glaze: SIMD3<Float>
    var accent: SIMD3<Float>

    static let home = PlateStyle(motif: 0, glaze: [0.070, 0.190, 0.560], accent: [0.120, 0.560, 0.620])
    static let worktrees = PlateStyle(motif: 1, glaze: [0.020, 0.400, 0.440], accent: [0.080, 0.190, 0.500])
    static let junk = PlateStyle(motif: 2, glaze: [0.560, 0.290, 0.070], accent: [0.100, 0.400, 0.380])
    static let large = PlateStyle(motif: 3, glaze: [0.330, 0.110, 0.270], accent: [0.780, 0.480, 0.140])
    static let apps = PlateStyle(motif: 4, glaze: [0.110, 0.360, 0.230], accent: [0.120, 0.250, 0.560])
    static let developer = PlateStyle(motif: 6, glaze: [0.225, 0.170, 0.470], accent: [0.760, 0.380, 0.150])
    static let copies = PlateStyle(motif: 7, glaze: [0.500, 0.120, 0.170], accent: [0.130, 0.330, 0.420])
    /// Olive over cobalt, with leaves that answer each other round the rim.
    static let assistant = PlateStyle(motif: 9, glaze: [0.265, 0.315, 0.085], accent: [0.105, 0.215, 0.560])
    static let map = PlateStyle(motif: 8, glaze: [0.030, 0.300, 0.480], accent: [0.780, 0.500, 0.120])
    /// Black slip and tomato red, after the inscribed Samanid plates of Afrasiab: this one is about words.
    static let search = PlateStyle(motif: 5, glaze: [0.215, 0.125, 0.115], accent: [0.640, 0.170, 0.090])
}

private struct Uniforms {
    var size = SIMD2<Float>()
    var center = SIMD2<Float>()
    var tilt = SIMD2<Float>()
    var radius: Float = 1
    var scale: Float = 1
    var time: Float = 0
    var dust: Float = 0
    var sweep: Float = 0
    var scan: Float = 0
    var spin: Float = 0
    var flip: Float = 0
    var gleam: Float = 0
    var motif: Float = 0
    var dark: Float = 0
    var fade: Float = 1
    var turn: Float = 0
    var heart: Float = 1
    var glaze = SIMD4<Float>()
    var accent = SIMD4<Float>()
}

/// Critically damped spring: quick, never overshoots.
private struct Spring {
    var value: Double, velocity = 0.0, target: Double, response: Double
    init(_ v: Double, response: Double) { value = v; target = v; self.response = response }
    mutating func step(_ dt: Double) {
        let w = 2 * Double.pi / response, x = value - target, c = velocity + w * x, e = exp(-w * dt)
        value = target + (x + c * dt) * e
        velocity = (velocity - w * c * dt) * e
    }
    var resting: Bool { abs(value - target) < 0.0005 * max(1, abs(target)) && abs(velocity) < 0.002 * max(1, abs(target)) }
}

@MainActor
final class PlateRenderer: NSObject, MTKViewDelegate {
    private let queue: MTLCommandQueue
    private let plate: MTLRenderPipelineState
    private let grains: MTLRenderPipelineState
    private let painter: MapPainter
    private static let grainCount = 2600

    private var x = Spring(0.7, response: 0.85), y = Spring(0.5, response: 0.85), radius = Spring(230, response: 0.85)
    private var dust = Spring(0.6, response: 1.1), scan = Spring(0, response: 0.6), sweep = Spring(0, response: 0.45)
    private var tiltX = Spring(0, response: 0.7), tiltY = Spring(0, response: 0.7), spinRate = Spring(0, response: 1.4), heart = Spring(1, response: 0.5)
    private var spin = 0.0, time = 0.0, gleam = 1.0, flip = 0.0, flipping = false
    private var shown: PlateStyle, next: PlateStyle
    private var last: CFTimeInterval?
    private var started = false
    private var gleamsSeen = 0
    private var target = PlateTarget()
    var reduceMotion = false
    var dark = false
    weak var view: MTKView?
    /// Screenshots of a window that sits behind others need this.
    static var drawsWhenCovered = false

    init?(device: MTLDevice, format: MTLPixelFormat) {
        guard let queue = device.makeCommandQueue() else { return nil }
        do {
            let library = try device.makeLibrary(source: plateShaderSource + mapShaderSource, options: nil)
            let a = MTLRenderPipelineDescriptor()
            a.vertexFunction = library.makeFunction(name: "plateVertex")
            a.fragmentFunction = library.makeFunction(name: "plateFragment")
            a.colorAttachments[0].pixelFormat = format
            plate = try device.makeRenderPipelineState(descriptor: a)
            let b = MTLRenderPipelineDescriptor()
            b.vertexFunction = library.makeFunction(name: "grainVertex")
            b.fragmentFunction = library.makeFunction(name: "grainFragment")
            let c = b.colorAttachments[0]!
            c.pixelFormat = format
            c.isBlendingEnabled = true
            c.sourceRGBBlendFactor = .one
            c.destinationRGBBlendFactor = .oneMinusSourceAlpha
            c.sourceAlphaBlendFactor = .one
            c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            grains = try device.makeRenderPipelineState(descriptor: b)
            guard let painter = MapPainter(device: device, library: library) else { return nil }
            self.painter = painter
        } catch {
            NSLog("Chinni shader: \(error)")
            return nil
        }
        self.queue = queue
        shown = .home
        next = .home
    }

    func aim(_ t: PlateTarget) {
        x.target = t.center.x; y.target = t.center.y; radius.target = t.radius
        dust.target = t.dust; scan.target = t.scanning ? 1 : 0; sweep.target = t.sweep
        spinRate.target = t.spinning && !reduceMotion ? 0.16 : 0
        if let scene = t.scene {
            painter.aim(scene, lit: t.lit, instantly: reduceMotion)
            heart.target = scene.isOrnament ? 1 : 0
        }
        if t.sweep == 0, !t.isResting { sweep.value = 0; sweep.velocity = 0 }
        if t.gleam > gleamsSeen { gleamsSeen = t.gleam; gleam = 0 }
        if t.style != next {
            next = t.style
            if reduceMotion || !started { shown = next } else { flipping = true }
        }
        if !started || reduceMotion {
            started = true
            for path in [\PlateRenderer.x, \.y, \.radius, \.dust, \.heart] { self[keyPath: path].value = self[keyPath: path].target; self[keyPath: path].velocity = 0 }
        }
        target = t
        wake()
    }

    func pointer(_ p: CGPoint?) {
        guard !reduceMotion else { return }
        // The map carries lettering that does not tilt along, so it leans less.
        let lean = target.scene == nil ? 0.16 : 0.05
        tiltX.target = p.map { ($0.x - 0.5) * lean } ?? 0
        tiltY.target = p.map { (0.5 - $0.y) * lean } ?? 0
        wake()
    }

    func wake() {
        guard let view, Self.drawsWhenCovered || (view.window?.occlusionState.contains(.visible) ?? true) else { return }
        if view.isPaused { last = nil; view.isPaused = false }
    }

    private var showsMap: Bool { shown.motif == PlateStyle.map.motif }
    private var resting: Bool {
        !target.scanning && !target.spinning && !flipping && gleam >= 1 && (!showsMap || painter.resting)
            && [x, y, radius, dust, scan, sweep, tiltX, tiltY, spinRate, heart].allSatisfy(\.resting)
    }

    private func advance() {
        let now = CACurrentMediaTime()
        let dt = min(0.05, last.map { now - $0 } ?? 1 / 60)
        last = now
        time += reduceMotion ? 0 : dt
        for path in [\PlateRenderer.x, \.y, \.radius, \.dust, \.scan, \.sweep, \.tiltX, \.tiltY, \.spinRate, \.heart] { self[keyPath: path].step(dt) }
        painter.step(dt, spin: spinRate.value)
        spin += spinRate.value * dt
        if gleam < 1 { gleam = min(1, gleam + dt / 1.5) }
        if flipping {
            // Turns edge-on, changes its painting, and comes back round.
            let before = flip
            flip += dt * (5.4 - 3.2 * abs(cos(flip)))
            if before < .pi / 2, flip >= .pi / 2 { shown = next; flip += .pi }
            if flip >= 2 * .pi { flip = 0; flipping = shown != next }
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { wake() }

    func draw(in view: MTKView) {
        advance()
        guard view.drawableSize.width > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer() else { return }
        encode(buffer, pass, size: view.bounds.size, scale: view.drawableSize.width / max(1, view.bounds.width))
        buffer.present(drawable)
        buffer.commit()
        if resting { view.isPaused = true }
    }

    private func encode(_ buffer: MTLCommandBuffer, _ pass: MTLRenderPassDescriptor, size: CGSize, scale: CGFloat) {
        var u = Uniforms()
        u.size = [Float(size.width), Float(size.height)]
        u.center = [Float(x.value * size.width), Float(y.value * size.height)]
        u.tilt = [Float(tiltX.value), Float(tiltY.value)]
        u.radius = Float(radius.value)
        u.scale = Float(scale)
        u.time = Float(time.truncatingRemainder(dividingBy: 3600))
        u.dust = Float(dust.value)
        u.sweep = Float(sweep.value)
        u.scan = Float(scan.value)
        u.spin = Float(spin.truncatingRemainder(dividingBy: 2 * .pi))
        u.flip = Float(flip)
        u.gleam = Float(gleam)
        u.motif = Float(shown.motif)
        u.dark = dark ? 1 : 0
        u.glaze = SIMD4(shown.glaze, 1)
        u.accent = SIMD4(shown.accent, 1)
        u.turn = Float(painter.turn)
        u.heart = Float(heart.value)
        let painting = showsMap ? painter.paint(buffer, side: Int(target.radius * 2 * scale)) : painter.blank
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.setFragmentTexture(painting, index: 0)
        let length = MemoryLayout<Uniforms>.stride
        e.setRenderPipelineState(plate)
        e.setFragmentBytes(&u, length: length, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if sweep.value > 0.0001, !reduceMotion {
            e.setRenderPipelineState(grains)
            if target.isResting { u.fade *= Float(min(1, abs(sweep.velocity) * 5)) }
            e.setVertexBytes(&u, length: length, index: 0)
            e.setFragmentBytes(&u, length: length, index: 0)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: Self.grainCount)
        }
        e.endEncoding()
    }

    /// Draws one still frame, for the app icon.
    func still(_ t: PlateTarget, size: CGSize, scale: CGFloat) -> CGImage? {
        aim(t)
        gleam = 1
        shown = t.style
        painter.finish()
        for path in [\PlateRenderer.x, \.y, \.radius, \.dust, \.scan, \.sweep, \.heart] { self[keyPath: path].value = self[keyPath: path].target }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(size.width * scale), height: Int(size.height * scale), mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let texture = queue.device.makeTexture(descriptor: d), let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        encode(buffer, pass, size: size, scale: scale)
        buffer.commit()
        buffer.waitUntilCompleted()
        let row = d.width * 4
        var bytes = [UInt8](repeating: 0, count: row * d.height)
        texture.getBytes(&bytes, bytesPerRow: row, from: MTLRegionMake2D(0, 0, d.width, d.height), mipmapLevel: 0)
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: d.width, height: d.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: info),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
