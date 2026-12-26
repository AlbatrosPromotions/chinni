import AppKit
import Metal
import QuartzCore
import SwiftUI

/// Puts the cube on the screen, and no more often than something in it moves.
struct CubeView: NSViewRepresentable {
    let facts: CubeFacts
    /// The piece that somebody points at.
    let hover: CubePart?
    let hand: CubeHand
    /// In the panel of the menu bar: small, and on whatever is behind it.
    var isMini = false
    /// Something else is on top of it, so nothing needs to be drawn.
    var isCovered = false
    let press: @MainActor (CubePart) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> CubeCanvas {
        let view = CubeCanvas(isMini: isMini)
        hand.canvas = view
        return view
    }

    func updateNSView(_ view: CubeCanvas, context: Context) {
        view.press = press
        view.isCovered = isCovered
        view.show(facts, hover: hover, isDark: scheme == .dark, isStill: reduceMotion)
    }
}

/// Between the pointer over the window and the cube, without waking anything that is drawn by SwiftUI.
@MainActor final class CubeHand {
    fileprivate(set) weak var canvas: CubeCanvas?

    /// The piece under it.
    func point(at p: CGPoint?) -> CubePart? { canvas?.point(at: p) }
}

final class CubeCanvas: NSView {
    /// Made once: whoever comes back to the cube finds it as it was left, and at once.
    private static var renderer: CubeRenderer?
    private static var leaving: Task<Void, Never>?
    /// A breath moves a point at most, so ten pictures a second are enough for it. After this long it sleeps, and nothing is drawn at all.
    private static let calm: Float = 10, patience = 25.0

    private let metal = CAMetalLayer()
    private var link: CADisplayLink?, last = 0.0, touched = 0.0, isQuick = true
    private var observer: (any NSObjectProtocol)?
    private var hasShown = false
    private let isMini: Bool
    var isCovered = false { didSet { if isCovered != oldValue { isCovered ? sleep() : wake() } } }

    init(isMini: Bool = false) {
        self.isMini = isMini
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.maximumDrawableCount = 2
        metal.isOpaque = !isMini
        setAccessibilityElement(false)
        if Self.renderer == nil, isMini {
            // The panel opens at once, and the cube comes up in it as soon as it can be drawn.
            alphaValue = 0
            Task { [weak self] in
                let kit = await Task.detached(priority: .userInitiated) { CubeKit() }.value
                if Self.renderer == nil { Self.renderer = CubeRenderer(kit: kit) }
                self?.begin()
            }
        } else {
            if Self.renderer == nil { Self.renderer = CubeRenderer(kit: CubeKit()) }
            metal.device = Self.renderer?.device
        }
    }
    private func begin() {
        metal.device = Self.renderer?.device
        if let last = asked { show(last.facts, hover: last.hover, isDark: last.isDark, isStill: last.isStill) }
        draw()
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.25
            animator().alphaValue = 1
        }
    }
    /// Asked for before there was anything to draw it with.
    private var asked: (facts: CubeFacts, hover: CubePart?, isDark: Bool, isStill: Bool)?
    required init?(coder: NSCoder) { nil }

    override func makeBackingLayer() -> CALayer { metal }
    override var isOpaque: Bool { !isMini }

    /// A press goes to the piece it began on.
    var press: (@MainActor (CubePart) -> Void)?
    private var pressed: CubePart?
    private func part(_ e: NSEvent) -> CubePart? {
        let p = convert(e.locationInWindow, from: nil)
        return point(at: CGPoint(x: p.x, y: isFlipped ? p.y : bounds.height - p.y))
    }
    /// A click that only brings the window forward opens nothing. A test copy never comes forward, so there it has to.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { isMini || PlateRenderer.drawsWhenCovered }
    override func mouseDown(with event: NSEvent) { pressed = part(event) }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        if let pressed, part(event) == pressed { press?(pressed) }
    }

    // MARK: What it shows

    func show(_ facts: CubeFacts, hover: CubePart?, isDark: Bool, isStill: Bool) {
        asked = (facts, hover, isDark, isStill)
        guard let r = Self.renderer else { return }
        let body = r.body
        guard !hasShown || body.facts != facts || body.hover != hover || r.isDark != isDark || body.isStill != isStill else { return }
        body.facts = facts
        body.hover = hover
        body.isStill = isStill
        r.isDark = isDark
        if !hasShown || isStill { body.step(0, snap: !hasShown || isStill) }
        hasShown = true
        wake()
    }

    func point(at p: CGPoint?) -> CubePart? {
        guard let body = Self.renderer?.body, let p, bounds.width > 0 else {
            Self.renderer?.body.pointer = .zero
            wake()
            return nil
        }
        body.pointer = [Float(p.x / bounds.width) * 2 - 1, Float(p.y / bounds.height) * 2 - 1]
        wake()
        let camera = CubeCamera(size: bounds.size, isMini: isMini)
        return body.part(from: camera.eye, along: camera.ray(at: p))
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
            if isMini {
                // The menu bar program stays all day, the panel is open for seconds: what draws the cube goes soon after it.
                Self.leaving = Task {
                    try? await Task.sleep(for: .seconds(20))
                    if !Task.isCancelled { Self.renderer = nil }
                }
            }
            return
        }
        Self.leaving?.cancel()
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

    private var canBeSeen: Bool { !isCovered && (PlateRenderer.drawsWhenCovered || window?.occlusionState.contains(.visible) == true) }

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
        guard let body = Self.renderer?.body else { return sleep() }
        let now = CACurrentMediaTime(), dt = last == 0 ? 1 / 60 : min(0.1, now - last)
        last = now
        // Two short steps instead of a long one, so that what falls does not fall through.
        for _ in 0..<2 { body.step(Float(dt / 2), snap: body.isStill) }
        draw()
        let isResting = body.isResting
        body.isAsleep = isResting && now - touched > Self.patience
        if body.isStanding { return sleep() }
        hurry(!isResting)
    }

    private func draw(isResizing: Bool = false) {
        guard let r = Self.renderer, metal.drawableSize.width > 0 else { return }
        autoreleasepool {
            metal.presentsWithTransaction = isResizing
            guard let drawable = metal.nextDrawable() else { return }
            r.draw(to: drawable.texture, size: bounds.size, isMini: isMini, drawable: drawable, isResizing: isResizing)
        }
    }
}
