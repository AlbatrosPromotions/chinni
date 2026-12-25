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
        #if DEBUG
        BarDebug.tryOut(self, item)
        #endif
    }

    private func draw() {
        // Chinni was thrown away while this went on running.
        if !FileManager.default.fileExists(atPath: Bundle.main.bundlePath) { NSApp.terminate(nil) }
        guard let button = item?.button else { return }
        button.image = PlateGlyph.image(dust: BarRoom.level(model.used))
        button.imagePosition = .imageLeading
        let load = model.vitals.flatMap { panel == nil ? nil : $0.load.total } ?? model.glance.load
        let text: String? = switch model.beside {
        case .space: model.disk.map { Format.size($0.free) }
        case .load: BarText.percent(load)
        case .heat: ((panel == nil ? nil : model.vitals?.sensors.chip) ?? model.glance.chip).map(BarText.degrees)
        case .none: nil
        }
        let font = Typeface.font(.ui, cyrillic: Typeface.isCyrillic, size: 12.5, weight: 500, digits: true).map { $0 as NSFont } ?? .monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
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
        let view = BarView(rootView: AnyView(BarRoot().environment(model)))
        view.sizingOptions = []
        contentView = view
    }
    override var canBecomeKey: Bool { true }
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
        if model.question != nil { model.question = nil } else if model.page != nil { model.back() } else { onClose?() }
    }
}

/// The first click already counts, also while the panel is still taking the keys over.
private final class BarView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The plate at the size of a menu bar icon. It gathers dust as the disk fills.
@MainActor enum PlateGlyph {
    private static var made: [Int: NSImage] = [:]

    static func image(dust: Int) -> NSImage {
        if let i = made[dust] { return i }
        let i = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: c, rect, dust: dust)
            return true
        }
        i.isTemplate = true
        made[dust] = i
        return i
    }

    static func draw(in c: CGContext, _ rect: CGRect, dust: Int) {
        let s = rect.width / 18, m = CGPoint(x: rect.midX, y: rect.midY)
        func circle(_ r: CGFloat) -> CGRect { CGRect(x: m.x - r * s, y: m.y - r * s, width: 2 * r * s, height: 2 * r * s) }
        c.setStrokeColor(.black)
        c.setFillColor(.black)
        c.setLineWidth(1.5 * s)
        c.strokeEllipse(in: circle(7.6))
        c.setLineWidth(1.1 * s)
        c.strokeEllipse(in: circle(4.3))
        // The star in the well, as on the big plate.
        for i in 0..<4 {
            c.saveGState()
            c.translateBy(x: m.x, y: m.y)
            c.rotate(by: CGFloat(i) * .pi / 2)
            c.move(to: .zero)
            c.addQuadCurve(to: CGPoint(x: 0, y: 2.9 * s), control: CGPoint(x: 1.0 * s, y: 1.1 * s))
            c.addQuadCurve(to: .zero, control: CGPoint(x: -1.0 * s, y: 1.1 * s))
            c.fillPath()
            c.restoreGState()
        }
        // Dust lies on the rim, a little more with each step.
        let specks: [(turn: CGFloat, r: CGFloat, size: CGFloat)] = [
            (0.10, 6.0, 0.62), (0.47, 5.9, 0.52), (0.78, 6.0, 0.6),
            (0.22, 6.0, 0.5), (0.63, 6.0, 0.64), (0.92, 5.9, 0.5),
            (0.34, 6.0, 0.62), (0.55, 6.0, 0.5), (0.02, 6.0, 0.5), (0.70, 5.9, 0.52),
        ]
        for p in specks.prefix([0, 3, 6, 10][min(3, max(0, dust))]) {
            let a = p.turn * 2 * .pi, at = CGPoint(x: m.x + sin(a) * p.r * s, y: m.y + cos(a) * p.r * s)
            c.fillEllipse(in: CGRect(x: at.x - p.size * s, y: at.y - p.size * s, width: 2 * p.size * s, height: 2 * p.size * s))
        }
    }
}
