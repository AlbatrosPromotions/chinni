import AppKit
import Metal
import QuartzCore
import simd
import SwiftUI

/// What somebody points at: a piece of the cube, or of the one that is open.
enum CubeHit: Hashable { case piece(CubePart), spot(InsideFacts.Spot) }

/// Puts the cube on the screen, and no more often than something in it moves.
struct CubeView: NSViewRepresentable {
    let facts: CubeFacts
    /// The piece that is open.
    let inside: InsideFacts?
    let hover: CubeHit?
    let hand: CubeHand
    let press: @MainActor (CubeHit) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> CubeCanvas {
        let view = CubeCanvas()
        hand.canvas = view
        return view
    }

    func updateNSView(_ view: CubeCanvas, context: Context) {
        view.press = press
        view.show(facts, inside: inside, hover: hover, isDark: scheme == .dark, isStill: reduceMotion)
    }
}

/// Between the pointer over the window and the cube, without waking anything that is drawn by SwiftUI.
@MainActor final class CubeHand {
    fileprivate(set) weak var canvas: CubeCanvas?

    /// The piece under it.
    func point(at p: CGPoint?) -> CubeHit? { canvas?.point(at: p) }
}

final class CubeCanvas: NSView {
    /// Made once: whoever comes back to the cube finds it as it was left, and at once.
    private static let renderer = MTLCreateSystemDefaultDevice().flatMap { CubeRenderer(device: $0) }
    /// A breath moves a point at most, so ten pictures a second are enough for it. After this long it sleeps, and nothing is drawn at all.
    private static let calm: Float = 10, patience = 25.0

    private let metal = CAMetalLayer()
    private var link: CADisplayLink?, last = 0.0, touched = 0.0, isQuick = true
    private var observer: (any NSObjectProtocol)?
    private var hasShown = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        metal.device = Self.renderer?.device
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.maximumDrawableCount = 2
        metal.isOpaque = true
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }

    override func makeBackingLayer() -> CALayer { metal }
    override var isOpaque: Bool { true }

    /// A press goes to the piece it began on.
    var press: (@MainActor (CubeHit) -> Void)?
    private var pressed: CubeHit?
    private func part(_ e: NSEvent) -> CubeHit? {
        let p = convert(e.locationInWindow, from: nil)
        return point(at: CGPoint(x: p.x, y: isFlipped ? p.y : bounds.height - p.y))
    }
    /// A click that only brings the window forward opens nothing. A test copy never comes forward, so there it has to.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { PlateRenderer.drawsWhenCovered }
    override func mouseDown(with event: NSEvent) { pressed = part(event) }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        if let pressed, part(event) == pressed { press?(pressed) }
    }

    // MARK: What it shows

    func show(_ facts: CubeFacts, inside open: InsideFacts?, hover: CubeHit?, isDark: Bool, isStill: Bool) {
        guard let r = Self.renderer else { return }
        let body = r.body, inside = r.inside
        var part: CubePart?, spot: InsideFacts.Spot?
        switch hover { case .piece(let p): part = p; case .spot(let s): spot = s; case nil: break }
        guard !hasShown || body.facts != facts || inside.facts != open || body.hover != part || inside.hover != spot || r.isDark != isDark || body.isStill != isStill else { return }
        body.facts = facts
        // A layer that is pressed grows from where it lies, so it is asked before the pointer is forgotten.
        inside.facts = open
        body.hover = open == nil ? part : nil
        inside.hover = spot
        body.isStill = isStill
        r.isDark = isDark
        if !hasShown || isStill { step(0, snap: true) }
        hasShown = true
        wake()
    }

    /// The opened piece is told where its place among the others is, because it comes from there and goes back to it.
    private func step(_ dt: Float, snap: Bool) {
        guard let r = Self.renderer else { return }
        r.body.step(dt, snap: snap)
        let root = r.body.root, at = r.inside.shown.map { r.body[$0.from].at } ?? .zero, p = root * SIMD4(at, 1)
        r.inside.size = bounds.size
        r.inside.step(dt, home: .init(p: [p.x, p.y, p.z], q: r.body.pose, size: 0.5), snap: snap)
    }

    func point(at p: CGPoint?) -> CubeHit? {
        guard let body = Self.renderer?.body, let p, bounds.width > 0 else {
            Self.renderer?.body.pointer = .zero
            wake()
            return nil
        }
        body.pointer = [Float(p.x / bounds.width) * 2 - 1, Float(p.y / bounds.height) * 2 - 1]
        wake()
        let camera = CubeCamera(size: bounds.size)
        if let inside = Self.renderer?.inside, inside.shown != nil { return inside.spot(from: camera.eye, along: camera.ray(at: p)).map(CubeHit.spot) }
        return body.part(from: camera.eye, along: camera.ray(at: p)).map(CubeHit.piece)
    }

    // MARK: When it draws

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        link?.invalidate()
        link = nil
        guard let window else {
            Self.renderer?.letGo()
            return
        }
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.canBeSeen == true ? self?.wake() : self?.sleep() }
        }
        let link = displayLink(target: self, selector: #selector(tick))
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.link = link
        hurry(true)
        wake()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        fit()
    }
    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        fit()
    }
    private func fit() {
        let scale = window?.backingScaleFactor ?? 2, size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        guard size.width > 0, size.height > 0, size != metal.drawableSize || scale != metal.contentsScale else { return }
        metal.contentsScale = scale
        metal.drawableSize = size
        // At once, or the last picture would be seen stretched.
        if window != nil { draw(isResizing: inLiveResize) }
        wake()
    }

    private var canBeSeen: Bool { PlateRenderer.drawsWhenCovered || window?.occlusionState.contains(.visible) == true }

    private func wake() {
        touched = CACurrentMediaTime()
        Self.renderer?.body.isAsleep = false
        guard let link, canBeSeen else { return }
        hurry(true)
        if link.isPaused { last = 0; link.isPaused = false }
    }
    private func sleep() { link?.isPaused = true }

    private func hurry(_ on: Bool) {
        guard on != isQuick || link?.preferredFrameRateRange.preferred == 0 else { return }
        isQuick = on
        link?.preferredFrameRateRange = on ? CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60) : CAFrameRateRange(minimum: Self.calm, maximum: Self.calm, preferred: Self.calm)
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let body = Self.renderer?.body, let inside = Self.renderer?.inside else { return sleep() }
        let now = CACurrentMediaTime(), dt = last == 0 ? 1 / 60 : min(0.1, now - last)
        last = now
        // Two short steps instead of a long one, so that what falls does not fall through.
        for _ in 0..<2 { step(Float(dt / 2), snap: body.isStill) }
        draw()
        let isResting = body.isResting && inside.isResting
        body.isAsleep = isResting && now - touched > Self.patience
        if body.isStanding, inside.isResting { return sleep() }
        hurry(!isResting)
    }

    private func draw(isResizing: Bool = false) {
        guard let r = Self.renderer, metal.drawableSize.width > 0 else { return }
        autoreleasepool {
            metal.presentsWithTransaction = isResizing
            guard let drawable = metal.nextDrawable() else { return }
            r.draw(to: drawable.texture, size: bounds.size, drawable: drawable, isResizing: isResizing)
        }
    }
}
