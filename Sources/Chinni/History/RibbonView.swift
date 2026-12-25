import ChinniCore
import MetalKit
import SwiftUI

/// Where every day stands. The shader, the labels and the pointer all ask here, so they always agree.
struct RibbonFrame: Equatable {
    /// Room for the tag above the cloth and for the dates under it.
    static let above: CGFloat = 30, below: CGFloat = 28, edge: CGFloat = 12
    /// How far the beam and the shadow may reach out.
    static let side: CGFloat = 20
    /// Empty places after today, so that loose threads are seen even when nothing is foretold.
    static let loose = 3.4

    let size: CGSize
    let pitch: CGFloat
    let ahead: Int?

    init(_ size: CGSize, ahead: Int?) {
        self.size = size
        self.ahead = ahead
        // The day it gets full stands as far away as it is.
        pitch = max(1, (size.width - Self.side * 2) / (CGFloat(Ribbon.days) + (ahead.map { CGFloat($0) } ?? Self.loose)))
    }
    var left: CGFloat { Self.side }
    var right: CGFloat { left + pitch * CGFloat(Ribbon.days) }
    var top: CGFloat { Self.above }
    var bottom: CGFloat { size.height - Self.below }
    /// The part of the cloth between its two borders, where the days stand.
    var field: ClosedRange<CGFloat> { top + Self.edge...max(top + Self.edge + 1, bottom - Self.edge) }
    var beam: CGFloat? { ahead.map { right + pitch * CGFloat($0) } }
    func x(_ column: Int) -> CGFloat { left + pitch * (CGFloat(column) + 0.5) }
    func column(at x: CGFloat) -> Int? {
        let i = Int(((x - left) / pitch).rounded(.down))
        return (0..<Ribbon.days).contains(i) ? i : nil
    }
}

struct RibbonTarget: Equatable {
    var ribbon: Ribbon
    /// A new number weaves the cloth from the first day again.
    var weaving = 0
    var pick: Int?
    var lit: Int?
    static func == (a: RibbonTarget, b: RibbonTarget) -> Bool { a.weaving == b.weaving && a.pick == b.pick && a.lit == b.lit && a.ribbon == b.ribbon }
}

struct RibbonCloth: NSViewRepresentable {
    var target: RibbonTarget
    /// In points of this view.
    var pointer: CGPoint?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        var weaver: RibbonWeaver?
        var observer: (any NSObjectProtocol)?
        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MTKView {
        let view = StillMetalView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.layer?.isOpaque = false
        view.preferredFramesPerSecond = 60
        if let device = view.device, let weaver = RibbonWeaver(device: device) {
            weaver.view = view
            view.delegate = weaver
            context.coordinator.weaver = weaver
            context.coordinator.observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak view, weak weaver] _ in
                    MainActor.assumeIsolated {
                        guard let view else { return }
                        if view.window?.occlusionState.contains(.visible) == true { weaver?.wake() } else if !PlateRenderer.drawsWhenCovered { view.isPaused = true }
                    }
                }
        }
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        guard let w = context.coordinator.weaver else { return }
        w.reduceMotion = reduceMotion
        w.dark = scheme == .dark
        w.aim(target)
        w.pointer(pointer)
    }
}

/// Clicks belong to the labels above it.
private final class StillMetalView: MTKView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Weaves the cloth once, then rests. It moves again only for the pointer.
@MainActor
final class RibbonWeaver: NSObject, MTKViewDelegate {
    private struct Uniforms {
        var size = SIMD2<Float>(), scale: Float = 1, dark: Float = 0
        var cloth = SIMD4<Float>()
        var pitch: Float = 1, days: Float = 30, woven: Float = 0, beam: Float = -1, reach: Float = 0, time: Float = 0, sway: Float = 0
        var pick: Float = 0, picked: Float = 0, lit: Float = -1, hush: Float = 0, seam: Float = 0
        var glaze = SIMD4<Float>(), accent = SIMD4<Float>()
        var light = SIMD2<Float>(0.5, 0.5), edge: Float = 12, count: Float = 6
    }
    private struct Stitch { var from: Float = 0, to: Float = 0, color: Float = 0, flag: Float = 0 }

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var came: [Stitch] = [], went: [Stitch] = [], marks: [SIMD4<Float>] = []
    private let inks = HistoryModel.inks.map { SIMD4<Float>($0, 1) }

    private var target: RibbonTarget?
    /// Runs from 0 to 1 while the cloth is woven.
    private var progress = 1.0
    private var time = 0.0, sway = 0.0, light = SIMD2<Double>(0.5, 0.5), lightGoal = SIMD2<Double>(0.5, 0.5)
    private var pick = 0, picked = 0.0, lit = -1, hush = 0.0
    private var last: CFTimeInterval?
    private var pointed: CGPoint?
    var reduceMotion = false
    var dark = false { didSet { if dark != oldValue { wake() } } }
    weak var view: MTKView?
    /// The loom needs this long for a whole month.
    static let duration = 2.3

    init?(device: MTLDevice) {
        guard let queue = device.makeCommandQueue(), let library = try? device.makeLibrary(source: ribbonShaderSource, options: nil) else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "ribbonVertex")
        d.fragmentFunction = library.makeFunction(name: "ribbonFragment")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: d) else { return nil }
        self.queue = queue
        self.pipeline = pipeline
    }

    func aim(_ t: RibbonTarget) {
        guard t != target else { return }
        if t.weaving != target?.weaving { progress = reduceMotion ? 1 : 0 }
        if t.ribbon != target?.ribbon { lay(t.ribbon) }
        if let p = t.pick, let i = t.ribbon.columns.firstIndex(where: { $0.day == p }) { pick = i }
        if let l = t.lit { lit = l }
        target = t
        if reduceMotion { picked = t.pick == nil ? 0 : 1; hush = t.lit == nil ? 0 : 1 }
        wake()
    }

    private func lay(_ ribbon: Ribbon) {
        func flat(_ stitches: [Ribbon.Stitch]) -> [Stitch] {
            let out = stitches.map { Stitch(from: Float($0.from), to: Float($0.to), color: Float(HistoryModel.ink(of: $0.owner, in: ribbon))) }
            return out + Array(repeating: Stitch(), count: Ribbon.most - out.count)
        }
        came = ribbon.columns.flatMap { flat($0.came) }
        went = ribbon.columns.flatMap { flat($0.went) }
        // The first of January 1970 was a Thursday.
        marks = ribbon.columns.enumerated().map { i, c in
            let sinceMonday = (c.day + 3) % 7
            return SIMD4(sinceMonday == 0 ? 1 : 0, Float(i - sinceMonday), 0, 0)
        }
    }

    func pointer(_ p: CGPoint?) {
        guard !reduceMotion, let view, view.bounds.width > 0, p != pointed else { return }
        if let p {
            let share = SIMD2(p.x / view.bounds.width, p.y / view.bounds.height)
            // Threads tremble when the pointer runs over them.
            if let old = pointed { sway = min(1, sway + min(0.12, hypot(p.x - old.x, p.y - old.y) / 260)) }
            lightGoal = share
        } else { lightGoal = [0.5, 0.5] }
        pointed = p
        wake()
    }

    func wake() {
        guard let view, PlateRenderer.drawsWhenCovered || (view.window?.occlusionState.contains(.visible) ?? true) else { return }
        if view.isPaused { last = nil; view.isPaused = false }
    }

    private var resting: Bool {
        progress >= 1 && sway < 0.004 && abs(picked - (target?.pick == nil ? 0 : 1)) < 0.004 && abs(hush - (target?.lit == nil ? 0 : 1)) < 0.004
            && abs(light.x - lightGoal.x) < 0.002
    }

    private func advance() {
        let now = CACurrentMediaTime(), dt = min(0.05, last.map { now - $0 } ?? 1 / 60)
        last = now
        if progress < 1 { progress = min(1, progress + dt / Self.duration); sway = max(sway, 0.55 * (1 - progress)) }
        // The cloth moves only while something moves it.
        if !reduceMotion { time += dt * min(1, sway * 2) }
        func ease(_ v: inout Double, _ goal: Double, _ rate: Double) { v += (goal - v) * (1 - exp(-dt * rate)) }
        ease(&sway, 0, 1.5)
        ease(&picked, target?.pick == nil ? 0 : 1, 13)
        ease(&hush, target?.lit == nil ? 0 : 1, 13)
        ease(&light.x, lightGoal.x, 4)
        ease(&light.y, lightGoal.y, 4)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { wake() }

    func draw(in view: MTKView) {
        advance()
        guard let target, !came.isEmpty, view.drawableSize.width > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var u = uniforms(target, size: view.bounds.size, scale: view.drawableSize.width / max(1, view.bounds.width))
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        e.setFragmentBytes(came, length: came.count * MemoryLayout<Stitch>.stride, index: 1)
        e.setFragmentBytes(went, length: went.count * MemoryLayout<Stitch>.stride, index: 2)
        e.setFragmentBytes(inks, length: inks.count * MemoryLayout<SIMD4<Float>>.stride, index: 3)
        e.setFragmentBytes(marks, length: marks.count * MemoryLayout<SIMD4<Float>>.stride, index: 4)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
        buffer.present(drawable)
        buffer.commit()
        if resting { view.isPaused = true }
    }

    private func uniforms(_ t: RibbonTarget, size: CGSize, scale: CGFloat) -> Uniforms {
        let f = RibbonFrame(size, ahead: t.ribbon.ahead), style = PlateStyle.history
        var u = Uniforms()
        u.size = [Float(size.width), Float(size.height)]
        u.scale = Float(scale)
        u.dark = dark ? 1 : 0
        u.cloth = [Float(f.left), Float(f.top), Float(f.right), Float(f.bottom)]
        u.pitch = Float(f.pitch)
        u.days = Float(Ribbon.days)
        // The last motifs still open after the cloth itself is done.
        let p = progress, eased = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2
        u.woven = Float(eased * Double(Ribbon.days + 5))
        u.beam = f.beam.map { Float($0) } ?? -1
        u.reach = Float(size.width)
        u.time = Float(time)
        u.sway = Float(sway)
        u.pick = Float(pick)
        u.picked = Float(picked)
        u.lit = Float(lit)
        u.hush = Float(hush)
        u.seam = Float(t.ribbon.columns.firstIndex { !$0.isTraced } ?? Ribbon.days)
        u.glaze = SIMD4(style.glaze, 1)
        u.accent = SIMD4(style.accent, 1)
        u.light = SIMD2<Float>(light)
        u.edge = Float(RibbonFrame.edge)
        u.count = Float(Ribbon.most)
        return u
    }
}
