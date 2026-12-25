import AppKit
import ChinniCore
import SwiftUI

/// The small app that lives in the menu bar: one plate, one panel under it.
@MainActor
final class BarApp: NSObject, NSApplicationDelegate {
    private static var keep: BarApp?
    let model = BarModel()
    private var item: NSStatusItem?
    private(set) var panel: BarPanel?
    private var clicks: Any?

    static func run() -> Never {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let me = BarApp()
        keep = me
        app.delegate = me
        app.run()
        exit(0)
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        TreeWalker.forbidCloudDownloads()
        #if DEBUG
        if BarDebug.isPosing { BarDebug.pose(self); return }
        #endif
        // Two plates side by side would help nobody.
        if CommandLine.arguments.contains(BarControl.takesOver) {
            Task {
                for _ in 0..<60 where isAnotherRunning { try? await Task.sleep(for: .milliseconds(100)) }
                start()
                try? await Task.sleep(for: .milliseconds(250))
                open()
                model.go(.settings)
            }
        } else { start() }
    }

    private var isAnotherRunning: Bool {
        guard let id = Bundle.main.bundleIdentifier else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).contains { $0.processIdentifier != getpid() && !$0.isTerminated }
    }

    private func start() {
        guard !isAnotherRunning, model.store.wanted else { exit(0) }
        model.store.version = BarControl.stamp
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "Chinni"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        self.item = item
        model.changed = { [weak self] in self?.draw() }
        draw()
        model.rest()
        DistributedNotificationCenter.default().addObserver(forName: BarControl.changed, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.readSettings(); self?.panel?.wear(); self?.draw() }
        }
        #if DEBUG
        BarDebug.tryOut(self, item)
        #endif
    }

    private func draw() {
        // Chinni was thrown away while this went on running.
        if !FileManager.default.fileExists(atPath: Bundle.main.bundlePath) { NSApp.terminate(nil) }
        guard let button = item?.button else { return }
        button.image = PlateGlyph.image(OwnPlate.shared)
        button.imagePosition = .imageLeading
        let load = model.vitals.flatMap { panel == nil ? nil : $0.load.total } ?? model.glance.load
        let text: String? = switch model.beside {
        case .space: model.disk.map { Format.size($0.free) }
        case .load: BarText.percent(load)
        case .heat: ((panel == nil ? nil : model.vitals?.sensors.chip) ?? model.glance.chip).map(BarText.degrees)
        case .none: nil
        }
        // The size of the clock beside it.
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        button.attributedTitle = NSAttributedString(string: text.map { " " + $0 } ?? "", attributes: [.font: font, .baselineOffset: 0.5])
        button.setAccessibilityLabel(["Çinni", text].compactMap(\.self).joined(separator: ", "))
    }

    // MARK: The panel

    @objc private func toggle() { panel == nil ? open() : close() }

    private func open() {
        guard let button = item?.button, let bar = button.window else { return }
        let place = bar.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = bar.screen ?? NSScreen.main
        let room = screen?.visibleFrame ?? .zero, size = BarFrame.size
        let x = min(max(place.midX - size.width / 2, room.minX + 8), room.maxX - size.width - 8)
        let panel = BarPanel(model: model)
        panel.onClose = { [weak self] in self?.close() }
        panel.setFrameOrigin(NSPoint(x: x, y: place.minY - size.height - 6))
        self.panel = panel
        model.open()
        button.highlight(true)
        panel.appear()
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
    }

    private func close() {
        guard let panel else { return }
        self.panel = nil
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
        item?.button?.highlight(false)
        model.close()
        panel.vanish()
        draw()
    }
}

/// Floats under the menu bar, takes keys without bringing an app forward, and goes away when something else is clicked.
final class BarPanel: NSPanel {
    var onClose: (() -> Void)?
    private let model: BarModel

    init(model: BarModel) {
        self.model = model
        super.init(contentRect: NSRect(origin: .zero, size: BarFrame.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        wear()
        let view = BarView(rootView: AnyView(BarRoot().environment(model)))
        view.sizingOptions = []
        contentView = view
    }
    override var canBecomeKey: Bool { true }

    /// Only the panel: the plate in the menu bar has to stand out against the menu bar, which has a look of its own.
    func wear() { appearance = LookChoice.current.appearance }
    #if DEBUG
    /// Where the recording's own pointer is; SwiftUI asks for the real one between events.
    var pretended: NSPoint?
    override var mouseLocationOutsideOfEventStream: NSPoint { pretended ?? super.mouseLocationOutsideOfEventStream }
    #endif

    func appear() {
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, end = frame.origin
        alphaValue = 0
        if !calm { setFrameOrigin(NSPoint(x: end.x, y: end.y + 8)) }
        makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.18
            c.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
            animator().setFrameOrigin(end)
        }
    }

    func vanish() {
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.12
            animator().alphaValue = 0
        } completionHandler: { MainActor.assumeIsolated { self.orderOut(nil); self.contentView = nil } }
    }

    /// The arrow keys walk over tiles and rows, Return opens, the space bar takes the action beside.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.modifierFlags.isDisjoint(with: [.command, .control, .option]), let key = Self.keys[event.keyCode] {
            model.key(key)
            return
        }
        if event.type == .mouseMoved || event.type == .leftMouseDown, model.cursor != nil, model.question == nil { model.cursor = nil }
        super.sendEvent(event)
    }
    private static let keys: [UInt16: BarModel.Key] = [126: .up, 125: .down, 123: .left, 124: .right, 36: .enter, 76: .enter, 49: .space]

    override func resignKey() {
        super.resignKey()
        onClose?()
    }

    /// Escape goes back one step, and closes from the first page.
    override func cancelOperation(_ sender: Any?) {
        if model.question != nil { model.question = nil } else if model.pin != nil { model.hold(nil) } else if model.page != nil { model.back() } else { onClose?() }
    }
}

/// The first click already counts, also while the panel is still taking the keys over.
private final class BarView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The plate at the size of a menu bar icon: the lip and the flower of this Mac, open as wide as on the big plate, with dust on the rim.
@MainActor enum PlateGlyph {
    private static var made: [Look: NSImage] = [:]

    struct Look: Hashable {
        var petals = 4, heart = Naqsh.Heart.lens, size = 3, dust = 0
    }
    static func look(_ own: OwnPlate) -> Look {
        let l = own.life, dust = l.dust < 0.12 ? 0 : l.dust < 0.40 ? 1 : l.dust < 0.75 ? 2 : 3
        guard l.isWiped else { return Look(dust: dust) }
        let petals = [7: 5, 8: 4, 9: 3, 10: 5, 11: 6, 12: 6][own.naqsh.fold] ?? 4
        return Look(petals: petals, heart: own.naqsh.heart, size: l.bloom < 0.30 ? 1 : l.bloom < 0.70 ? 2 : 3, dust: dust)
    }

    static func image(_ own: OwnPlate) -> NSImage {
        let look = look(own)
        if let i = made[look] { return i }
        let i = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: c, rect, look)
            return true
        }
        i.isTemplate = true
        made[look] = i
        return i
    }

    static func draw(in c: CGContext, _ rect: CGRect, _ look: Look) {
        let s = rect.width / 18, m = CGPoint(x: rect.midX, y: rect.midY)
        func circle(_ r: CGFloat) -> CGRect { CGRect(x: m.x - r * s, y: m.y - r * s, width: 2 * r * s, height: 2 * r * s) }
        c.setStrokeColor(.black)
        c.setFillColor(.black)
        c.setLineWidth(1.5 * s)
        c.strokeEllipse(in: circle(7.6))
        let long = [3.7, 4.3, 4.9][min(3, max(1, look.size)) - 1] * s, wide = (look.petals > 5 ? 1.30 : look.petals == 3 ? 2.2 : 1.65) * s
        for i in 0..<look.petals {
            c.saveGState()
            c.translateBy(x: m.x, y: m.y)
            c.rotate(by: CGFloat(i) / CGFloat(look.petals) * 2 * .pi)
            c.move(to: .zero)
            switch look.heart {
            case .lens:
                c.addQuadCurve(to: CGPoint(x: 0, y: long), control: CGPoint(x: wide, y: long * 0.38))
                c.addQuadCurve(to: .zero, control: CGPoint(x: -wide, y: long * 0.38))
            case .round:
                let r = min(wide * 0.86, long * 0.32)
                c.addEllipse(in: CGRect(x: -r, y: long - 2 * r, width: 2 * r, height: 2 * r))
            case .tulip:
                c.addCurve(to: CGPoint(x: 0, y: long), control1: CGPoint(x: wide * 0.5, y: long * 0.2), control2: CGPoint(x: wide * 1.5, y: long * 0.95))
                c.addCurve(to: .zero, control1: CGPoint(x: -wide * 1.5, y: long * 0.95), control2: CGPoint(x: -wide * 0.5, y: long * 0.2))
            case .swirl:
                c.addQuadCurve(to: CGPoint(x: wide * 0.9, y: long * 0.92), control: CGPoint(x: wide * 1.35, y: long * 0.30))
                c.addQuadCurve(to: .zero, control: CGPoint(x: -wide * 0.75, y: long * 0.72))
            }
            c.fillPath()
            c.restoreGState()
        }
        if look.heart == .round { c.fillEllipse(in: circle(1.0)) }
        // Dust lies on the rim, a little more with each step.
        let specks: [(turn: CGFloat, r: CGFloat, size: CGFloat)] = [
            (0.10, 6.0, 0.62), (0.47, 5.9, 0.52), (0.78, 6.0, 0.6),
            (0.22, 6.0, 0.5), (0.63, 6.0, 0.64), (0.92, 5.9, 0.5),
            (0.34, 6.0, 0.62), (0.55, 6.0, 0.5), (0.02, 6.0, 0.5), (0.70, 5.9, 0.52),
        ]
        for p in specks.prefix([0, 3, 6, 10][min(3, max(0, look.dust))]) {
            let a = p.turn * 2 * .pi, at = CGPoint(x: m.x + sin(a) * p.r * s, y: m.y + cos(a) * p.r * s)
            c.fillEllipse(in: CGRect(x: at.x - p.size * s, y: at.y - p.size * s, width: 2 * p.size * s, height: 2 * p.size * s))
        }
    }
}
