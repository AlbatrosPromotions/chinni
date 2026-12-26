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
    /// Instead of the cube, the days of the disk.
    let days: DaysFacts?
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
        view.show(facts, inside: inside, days: days, hover: hover, isDark: scheme == .dark, isStill: reduceMotion)
    }
}

/// Between the pointer over the window and the cube, without waking anything that is drawn by SwiftUI.
@MainActor final class CubeHand {
    fileprivate(set) weak var canvas: CubeCanvas?

    /// The piece under it.
    func point(at p: CGPoint?) -> CubeHit? { canvas?.point(at: p) }
}

/// Gets the next empty picture from the layer. A busy screen may keep whoever asks waiting for up to a second, sixty times in a row,
/// and on the main thread every press and every word would wait with it. So it is asked for on a queue of its own.
private final class NextPicture: @unchecked Sendable {
    private let metal: CAMetalLayer, queue = DispatchQueue(label: "uz.chinni.cube", qos: .userInteractive)
    /// Touched on the queue only.
    private var picture: (any CAMetalDrawable)?
    init(_ metal: CAMetalLayer) { self.metal = metal }

    func ask(_ ready: @escaping @MainActor @Sendable () -> Void) {
        queue.async { [self] in
            autoreleasepool { picture = metal.nextDrawable() }
            DispatchQueue.main.async { MainActor.assumeIsolated(ready) }
        }
    }
    /// The one that was asked for. Waits only while it is still on its way.
    func take() -> (any CAMetalDrawable)? { queue.sync { defer { picture = nil }; return picture } }
}

/// A cube on the screen, drawn no more often than something in it moves.
class CubeSurface: NSView {
    /// A breath moves a point at most, so ten pictures a second are enough for it. After this long it sleeps, and nothing is drawn at all.
    private static let calm: Float = 10
    static let patience = 25.0
    /// While pictures of a hidden window are taken.
    static var drawsWhenCovered = false

    let metal = CAMetalLayer()
    private lazy var next = NextPicture(metal)
    private var link: CADisplayLink?, last = 0.0, isQuick = true, isAsking = false
    private(set) var touched = 0.0
    private var observer: (any NSObjectProtocol)?

    init(isOpaque: Bool) {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        metal.pixelFormat = .bgra8Unorm
        metal.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metal.maximumDrawableCount = 2
        metal.isOpaque = isOpaque
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func makeBackingLayer() -> CALayer { metal }
    override var isOpaque: Bool { metal.isOpaque }

    /// What draws it, once there is one.
    var renderer: CubeRenderer? { nil }
    enum Motion { case moving, breathing, still }
    /// Moves everything on by so many seconds.
    func advance(_ dt: Float) -> Motion { .still }
    /// Somebody touched it, or something in it changed.
    func stir() {}
    func hasLeft() { renderer?.letGo() }
    func hasCome() {}

    // MARK: When it draws

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        link?.invalidate()
        link = nil
        guard let window else { return hasLeft() }
        hasCome()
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

    var canBeSeen: Bool { CubeSurface.drawsWhenCovered || window?.occlusionState.contains(.visible) == true }

    final func wake() {
        touched = CACurrentMediaTime()
        stir()
        guard let link, canBeSeen else { return }
        hurry(true)
        if link.isPaused { last = 0; link.isPaused = false }
    }
    final func sleep() { link?.isPaused = true }

    private func hurry(_ on: Bool) {
        guard on != isQuick || link?.preferredFrameRateRange.preferred == 0 else { return }
        isQuick = on
        link?.preferredFrameRateRange = on ? CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60) : CAFrameRateRange(minimum: Self.calm, maximum: Self.calm, preferred: Self.calm)
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard renderer != nil else { return sleep() }
        // The screen has not given the last one back yet.
        guard !isAsking else { return }
        isAsking = true
        if metal.presentsWithTransaction { metal.presentsWithTransaction = false }
        next.ask { [weak self] in self?.step() }
    }
    private func step() {
        isAsking = false
        let picture = next.take()
        guard let link, !link.isPaused else { return }
        let now = CACurrentMediaTime(), dt = last == 0 ? 1 / 60 : min(0.1, now - last)
        last = now
        let motion = advance(Float(dt)), isDrawn = draw(on: picture)
        // What has come to rest has to be seen at rest.
        if motion == .still, isDrawn { return sleep() }
        hurry(motion == .moving || !isDrawn)
    }

    /// At once, and not with the next picture of the screen.
    final func draw(isResizing: Bool = false) {
        guard renderer != nil, metal.drawableSize.width > 0 else { return }
        metal.presentsWithTransaction = isResizing
        autoreleasepool {
            // The one on its way first: there are only two, and nobody else gives it back.
            if isAsking, draw(on: next.take(), isResizing: isResizing) { return }
            _ = draw(on: metal.nextDrawable(), isResizing: isResizing)
        }
    }
    private func draw(on picture: (any CAMetalDrawable)?, isResizing: Bool = false) -> Bool {
        // One asked for before the window was pulled larger does not fit any more.
        guard let r = renderer, let picture, picture.texture.width == Int(metal.drawableSize.width), picture.texture.height == Int(metal.drawableSize.height) else { return false }
        autoreleasepool { r.draw(to: picture.texture, size: bounds.size, drawable: picture, isResizing: isResizing) }
        return true
    }

    /// From the top left corner.
    final func place(_ e: NSEvent) -> CGPoint {
        let p = convert(e.locationInWindow, from: nil)
        return CGPoint(x: p.x, y: isFlipped ? p.y : bounds.height - p.y)
    }
}

/// The cube of the main window.
final class CubeCanvas: CubeSurface {
    /// Made once: whoever comes back to the cube finds it as it was left, and at once.
    private static let shared = CubeRenderer(kit: CubeKit())
    override var renderer: CubeRenderer? { Self.shared }
    private var hasShown = false
    private var days: DaysFacts?

    init() {
        super.init(isOpaque: true)
        metal.device = renderer?.device
    }
    required init?(coder: NSCoder) { nil }

    /// A press goes to the piece it began on.
    var press: (@MainActor (CubeHit) -> Void)?
    private var pressed: CubeHit?
    /// A click that only brings the window forward opens nothing. A test copy never comes forward, so there it has to.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { CubeSurface.drawsWhenCovered }
    override func mouseDown(with event: NSEvent) { pressed = point(at: place(event)) }
    override func mouseUp(with event: NSEvent) {
        defer { pressed = nil }
        if let pressed, point(at: place(event)) == pressed { press?(pressed) }
    }

    func show(_ facts: CubeFacts, inside open: InsideFacts?, days: DaysFacts?, hover: CubeHit?, isDark: Bool, isStill: Bool) {
        guard let r = renderer else { return }
        let body = r.body, inside = r.inside
        var part: CubePart?, spot: InsideFacts.Spot?
        switch hover { case .piece(let p): part = p; case .spot(let s): spot = s; case nil: break }
        guard !hasShown || body.facts != facts || inside.facts != open || self.days != days || body.hover != part || inside.hover != spot || r.isDark != isDark || body.isStill != isStill else { return }
        body.facts = facts
        self.days = days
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
        guard let r = renderer else { return }
        // One after the other: the days come where the cube has gone, and it comes back when they have.
        r.body.facts.isGone = days != nil || r.days.isShown && !snap
        r.body.step(dt, snap: snap)
        r.days.facts = r.body.gone == 1 && r.inside.shown == nil ? days : nil
        r.days.step(dt, snap: snap)
        let root = r.body.root, at = r.inside.shown.map { r.body[$0.from].at } ?? .zero, p = root * SIMD4(at, 1)
        r.inside.size = bounds.size
        r.inside.step(dt, home: .init(p: [p.x, p.y, p.z], q: r.body.pose, size: 0.5), snap: snap)
        if snap, r.body.gone == 1, r.days.facts == nil { r.days.facts = days; r.days.step(dt, snap: true) }
    }

    func point(at p: CGPoint?) -> CubeHit? {
        guard let r = renderer else { return nil }
        guard let p, bounds.width > 0 else {
            r.body.pointer = .zero
            wake()
            return nil
        }
        r.body.pointer = [Float(p.x / bounds.width) * 2 - 1, Float(p.y / bounds.height) * 2 - 1]
        wake()
        guard !r.days.isShown else { return nil }
        let camera = r.body.camera(bounds.size)
        if r.inside.shown != nil { return r.inside.spot(from: camera.eye, along: camera.ray(at: p)).map(CubeHit.spot) }
        return r.body.part(from: camera.eye, along: camera.ray(at: p)).map(CubeHit.piece)
    }

    override func stir() { renderer?.body.isAsleep = false }
    override func advance(_ dt: Float) -> Motion {
        guard let body = renderer?.body, let inside = renderer?.inside, let days = renderer?.days else { return .still }
        // Two short steps instead of a long one, so that what falls does not fall through.
        for _ in 0..<2 { step(dt / 2, snap: body.isStill) }
        // The days stand still: only the cube breathes.
        if days.isShown { return days.isResting ? .still : .moving }
        let isResting = body.isResting && inside.isResting
        body.isAsleep = isResting && CACurrentMediaTime() - touched > Self.patience
        return body.isStanding && inside.isResting ? .still : isResting ? .breathing : .moving
    }
}

/// The small cube in the panel of the menu bar, standing on whatever is behind it.
final class BarCanvas: CubeSurface {
    private static var shared: CubeRenderer?
    private static var leaving: Task<Void, Never>?
    override var renderer: CubeRenderer? { Self.shared }
    /// Another page is on top of it, so nothing needs to be drawn.
    var isCovered = false { didSet { if isCovered != oldValue { isCovered ? sleep() : wake() } } }
    /// The panel lies above everything while it is open, so nobody has to wait for macOS to say that it is seen.
    override var canBeSeen: Bool { !isCovered && (super.canBeSeen || window?.isVisible == true) }

    init() {
        super.init(isOpaque: false)
        if Self.shared != nil { metal.device = renderer?.device; return }
        // The panel opens at once, and the cube comes up in it as soon as it can be drawn.
        alphaValue = 0
        Task { [weak self] in
            let kit = await Task.detached(priority: .userInitiated) { CubeKit() }.value
            if Self.shared == nil { Self.shared = CubeRenderer(kit: kit, panel: BarBody()) }
            self?.comeUp()
        }
    }
    private func comeUp() {
        metal.device = renderer?.device
        if let a = asked { show(a.facts, hover: a.hover, isDark: a.isDark, isStill: a.isStill) }
        draw()
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.25
            animator().alphaValue = 1
        }
    }
    required init?(coder: NSCoder) { nil }
    /// Asked for before there was anything to draw it with.
    private var asked: (facts: BarCube, hover: InsideFacts.Spot?, isDark: Bool, isStill: Bool)?

    func show(_ facts: BarCube, hover: InsideFacts.Spot?, isDark: Bool, isStill: Bool) {
        asked = (facts, hover, isDark, isStill)
        guard let r = renderer, let body = r.panel else { return }
        let isFirst = body.stands.isEmpty
        guard isFirst || body.facts != facts || body.hover != hover || r.isDark != isDark || body.isStill != isStill else { return }
        body.size = bounds.width > 0 ? bounds.size : body.size
        body.isStill = isStill
        body.facts = facts
        body.hover = hover
        r.isDark = isDark
        if isFirst || isStill { body.step(0, snap: true) }
        wake()
    }
    func point(at p: CGPoint?) -> InsideFacts.Spot? {
        guard let body = renderer?.panel else { return nil }
        body.pointer = p.map { [Float($0.x / max(1, bounds.width)) * 2 - 1, Float($0.y / max(1, bounds.height)) * 2 - 1] } ?? .zero
        wake()
        return p.flatMap(body.spot)
    }

    override func stir() { renderer?.panel?.isAsleep = false }
    override func advance(_ dt: Float) -> Motion {
        guard let body = renderer?.panel else { return .still }
        for _ in 0..<2 { body.step(dt / 2, snap: body.isStill) }
        let isResting = body.isResting
        body.isAsleep = isResting && CACurrentMediaTime() - touched > Self.patience
        return body.isStanding ? .still : isResting ? .breathing : .moving
    }

    private static weak var current: BarCanvas?
    override func hasCome() { Self.leaving?.cancel(); Self.current = self }
    /// The menu bar program stays all day, the panel is open for seconds: what draws the cube goes soon after it.
    override func hasLeft() {
        // Closed and opened again at once: the new panel is there before the old one has faded, and draws with the same.
        guard Self.current == nil || Self.current === self else { return }
        super.hasLeft()
        Self.leaving = Task {
            try? await Task.sleep(for: .seconds(20))
            if !Task.isCancelled { Self.shared = nil }
        }
    }
    /// The words above and the names beside it take the pointer themselves.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

struct BarCubeView: NSViewRepresentable {
    let facts: BarCube
    let hover: InsideFacts.Spot?
    let hand: BarCubeHand
    var isCovered = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> BarCanvas {
        let view = BarCanvas()
        hand.canvas = view
        return view
    }
    func updateNSView(_ view: BarCanvas, context: Context) {
        view.isCovered = isCovered
        view.show(facts, hover: hover, isDark: scheme == .dark, isStill: reduceMotion)
    }
}

/// Between the pointer over the panel and its cube.
@MainActor final class BarCubeHand {
    fileprivate(set) weak var canvas: BarCanvas?
    func point(at p: CGPoint?) -> InsideFacts.Spot? { canvas?.point(at: p) }
}
