#if DEBUG
import AppKit
import ChinniCore
import MetalKit

/// Only in debug builds: icon drawing and a scripted walk for screenshots.
@MainActor enum DebugTools {
    static func runIfAsked() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--icon"), args.count > i + 1 else { return }
        drawIcon(to: URL(filePath: args[i + 1]))
        exit(0)
    }

    /// `CHINNI_WALK=worktrees:scan` stops after that phase. Removal is allowed only inside a sandbox.
    static func drive(_ model: AppModel) async {
        let env = ProcessInfo.processInfo.environment
        guard let walk = env["CHINNI_WALK"]?.split(separator: ":"), let section = walk.first.flatMap({ Section(rawValue: String($0)) }) else { return }
        if let look = env["CHINNI_LOOK"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        PlateRenderer.drawsWhenCovered = true
        let step = walk.count > 1 ? walk[1] : "intro"
        try? await Task.sleep(for: .seconds(0.5))
        model.current = section
        if section == .search {
            await driveSearch(model, step: String(step), sentence: env["CHINNI_QUERY"] ?? "")
            return
        }
        guard step != "intro" else { return }
        model.scan(section)
        guard step != "scan" else { return }
        while model[section].phase == .scanning { try? await Task.sleep(for: .milliseconds(50)) }
        guard step == "clean" || step == "done", env["CHINNI_SANDBOX"] != nil else { return }
        try? await Task.sleep(for: .seconds(1))
        model.clean(section)
    }

    /// `search:typed` only types, `search:results` also reads, `search:ticked` ticks every hit, `search:done` cleans them.
    private static func driveSearch(_ model: AppModel, step: String, sentence: String) async {
        guard step != "intro" else { return }
        try? await Task.sleep(for: .seconds(0.6))
        if step == "keys" { await typeKeys(model, sentence); return }
        model.ask(sentence)
        guard step != "typed" else { return }
        model.readForSearch()
        guard step != "scan" else { return }
        while model.isReading { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .seconds(0.4))
        guard step != "results" else { return }
        let found = model[.search]
        let ids = Set(found.items.map(\.id))
        found.selection = Set(found.items.filter { $0.verdict != .blocked && $0.parentID.map(ids.contains) != true }.map(\.id))
        guard step == "done", ProcessInfo.processInfo.environment["CHINNI_SANDBOX"] != nil else { return }
        try? await Task.sleep(for: .seconds(1))
        model.clean(.search)
    }

    /// Sends real key events to this app's own window: ⌘F from another section, the sentence, Return, then Escape.
    private static func typeKeys(_ model: AppModel, _ sentence: String) async {
        guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeKey }) else { return }
        func key(_ s: String, code: UInt16 = 0, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                             characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code)!
        }
        func say(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }
        model.current = .junk
        try? await Task.sleep(for: .seconds(1))
        say("cmd-f handled: \(NSApp.mainMenu?.performKeyEquivalent(with: key("f", code: 3, .command)) ?? false)")
        try? await Task.sleep(for: .seconds(1))
        say("section: \(model.current.rawValue), keyboard: \(window.firstResponder.map { String(describing: type(of: $0)) } ?? "none")")
        for c in sentence { window.sendEvent(key(String(c))); try? await Task.sleep(for: .milliseconds(30)) }
        try? await Task.sleep(for: .seconds(0.8))
        say("typed: \(model.search.text), parts: \(model.search.parts.map(\.label)), keyboard kept: \(window.firstResponder is NSText)")
        window.sendEvent(key("\r", code: 36))
        try? await Task.sleep(for: .seconds(0.2))
        say("return starts reading: \(model.isReading)")
        while model.isReading { try? await Task.sleep(for: .milliseconds(50)) }
        try? await Task.sleep(for: .seconds(0.5))
        say("found: \(model.search.count), ticked: \(model[.search].selection.count)")
        window.sendEvent(key("\u{1b}", code: 53))
        try? await Task.sleep(for: .seconds(0.5))
        say("after escape: '\(model.search.text)', phase \(model[.search].phase)")
    }

    private static func drawIcon(to file: URL) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = PlateRenderer(device: device, format: .bgra8Unorm) else { return }
        r.dark = true
        let side: CGFloat = 1024, body: CGFloat = 824
        guard let art = r.still(PlateTarget(center: CGPoint(x: 0.5, y: 0.487), radius: 345, dust: 0), size: CGSize(width: body, height: body), scale: 2),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        context.cgContext.interpolationQuality = .high
        let rect = CGRect(x: 100, y: 100, width: body, height: body)
        context.cgContext.addPath(CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil))
        context.cgContext.clip()
        context.cgContext.draw(art, in: rect)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
}
#endif
