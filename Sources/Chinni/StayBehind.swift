#if DEBUG
import AppKit
import SwiftUI

/// Debug builds are started by tests and for pictures while somebody works on the same Mac. They must never come to the front or take the keyboard,
/// so that is how every debug build behaves: it cannot be activated, and its windows lie under everybody else's, where `screencapture -l` still sees them.
/// Nothing is asked of the single window: all of this sits where every window, panel, sheet and popover has to pass, so a new one is held as well.
/// `CHINNI_FRONT=1` makes an ordinary app of it, for a person who wants to try it by hand.
@MainActor enum StayBehind {
    static let isOn = ProcessInfo.processInfo.environment["CHINNI_FRONT"] == nil
    private static let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.normalWindow)) - 1)

    /// Before the app has told macOS that it is there.
    static func begin() {
        guard isOn else { return }
        // macOS itself brings no program of this kind forward. The menu bar program is no exception: as an "accessory" it came to the front all the same.
        NSApplication.shared.setActivationPolicy(.prohibited)
        guard NSApplication.shared.activationPolicy() == .prohibited else { leave("may come forward") }
        // SwiftUI asks for these on its own, so they are taken away at the root.
        let nothing: @convention(block) (AnyObject) -> Void = { _ in }
        let ignoring: @convention(block) (AnyObject, Bool) -> Void = { _, _ in }
        let policy: @convention(block) (AnyObject, Int) -> Bool = { _, _ in true }
        replace(NSApplication.self, "activate", nothing)
        replace(NSApplication.self, "activateIgnoringOtherApps:", ignoring)
        replace(NSApplication.self, "setActivationPolicy:", policy)
        replace(NSWindow.self, "makeKeyWindow", nothing)
        // The one way to the keyboard for an app that is not in front: a panel like ours goes through here when it is clicked, whatever it says about itself.
        let kept: @convention(block) (AnyObject, UInt) -> Void = { _, _ in }
        replace(NSApplication.self, "_stealKeyFocusWithOptions:", kept)

        let behind: @convention(block) (NSWindow) -> Void = { $0.orderBack(nil) }
        let behindFor: @convention(block) (NSWindow, AnyObject?) -> Void = { w, _ in w.orderBack(nil) }
        replace(NSWindow.self, "orderFrontRegardless", behind)
        replace(NSWindow.self, "orderFront:", behindFor)
        replace(NSWindow.self, "makeKeyAndOrderFront:", behindFor)

        // The menu bar item itself has to stay where the menu bar is.
        typealias SetLevel = @convention(c) (NSWindow, Selector, Int) -> Void
        let set = unsafeBitCast(old(NSWindow.self, "setLevel:"), to: SetLevel.self)
        let lower: @convention(block) (NSWindow, Int) -> Void = { w, l in set(w, NSSelectorFromString("setLevel:"), isOurs(w) ? level.rawValue : l) }
        replace(NSWindow.self, "setLevel:", lower)
        // A window that never sets its level is lowered when it is first put anywhere.
        typealias Order = @convention(c) (NSWindow, Selector, Int, Int) -> Void
        let put = unsafeBitCast(old(NSWindow.self, "orderWindow:relativeTo:"), to: Order.self)
        let under: @convention(block) (NSWindow, Int, Int) -> Void = { w, place, other in
            if isOurs(w) {
                if w.level != level { w.level = level }
                // An ordinary window of an app that is not in front never gets the keyboard.
                if w.styleMask.contains(.nonactivatingPanel) { w.styleMask.remove(.nonactivatingPanel) }
            }
            put(w, NSSelectorFromString("orderWindow:relativeTo:"), isOurs(w) && place > 0 ? NSWindow.OrderingMode.below.rawValue : place, isOurs(w) && place > 0 ? 0 : other)
        }
        replace(NSWindow.self, "orderWindow:relativeTo:", under)
        keepOthersBack()

        // Should macOS find a way past all this, the copy is gone before the next key is typed.
        for name in [NSWindow.didBecomeKeyNotification, NSApplication.didBecomeActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in leave("got in front of the person (\(name.rawValue))") }
        }
    }

    /// Finder, a browser, System Settings and the windows for choosing a file belong to other programs and would come to the front in their own right.
    private static func keepOthersBack() {
        let workspace = NSWorkspace.self
        let open: @convention(block) (AnyObject, NSURL) -> Bool = { _, url in say("would open \(url)"); return true }
        replace(workspace, "openURL:", open)
        let openWith: @convention(block) (AnyObject, NSURL, AnyObject?, AnyObject?) -> Void = { _, url, _, _ in say("would open \(url)") }
        replace(workspace, "openURL:configuration:completionHandler:", openWith)
        let openIn: @convention(block) (AnyObject, NSArray, NSURL, AnyObject?, AnyObject?) -> Void = { _, urls, app, _, _ in say("would open \(urls) in \(app)") }
        replace(workspace, "openURLs:withApplicationAtURL:configuration:completionHandler:", openIn)
        let show: @convention(block) (AnyObject, NSArray) -> Void = { _, urls in say("would show \(urls) in Finder") }
        replace(workspace, "activateFileViewerSelectingURLs:", show)
        // The menu bar program inside this same copy is a debug build too, and stays behind by itself.
        typealias Launch = @convention(c) (AnyObject, Selector, NSURL, AnyObject, AnyObject?) -> Void
        let name = "openApplicationAtURL:configuration:completionHandler:", launch = unsafeBitCast(old(workspace, name), to: Launch.self)
        let own: @convention(block) (AnyObject, NSURL, AnyObject, AnyObject?) -> Void = { me, url, how, done in
            guard Bundle.main.bundlePath.hasSuffix(".app"), url.path?.hasPrefix(Bundle.main.bundlePath + "/") == true else { return say("would start \(url)") }
            launch(me, NSSelectorFromString(name), url, how, done)
        }
        replace(workspace, name, own)
        let cancel: @convention(block) (AnyObject) -> Int = { _ in say("would ask for a place"); return NSApplication.ModalResponse.cancel.rawValue }
        replace(NSSavePanel.self, "runModal", cancel)
    }

    private static func isOurs(_ w: NSWindow) -> Bool { !NSStringFromClass(type(of: w)).contains("StatusBar") }

    private static func old(_ type: AnyClass, _ name: String) -> IMP {
        guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { leave("has no \(name) to hold") }
        return method_getImplementation(method)
    }
    /// Half a guard is none: without one of these the copy does not start.
    private static func replace(_ type: AnyClass, _ name: String, _ block: Any) {
        guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { leave("has no \(name) to hold") }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
    nonisolated private static func say(_ s: String) { FileHandle.standardError.write(Data("StayBehind: \(s)\n".utf8)) }
    nonisolated private static func leave(_ why: String) -> Never { say(why); exit(86) }

    // MARK: Checked by `swift test`

    nonisolated static let argument = "--stay-behind"

    private final class Thief: NSPanel {
        override var canBecomeKey: Bool { true }
        override var canBecomeMain: Bool { true }
    }
    private final class Stubborn: NSWindow {
        override var canBecomeKey: Bool { true }
        override func makeKeyAndOrderFront(_ sender: Any?) {
            NSApp.activate()
            super.makeKeyAndOrderFront(sender)
            orderFrontRegardless()
            super.makeKey()
        }
    }

    /// Every kind of window, unseen, does its worst to get in front. The first that manages it is named, and no other is opened.
    static func check() -> Never {
        guard isOn else { leave("is off") }
        let app = NSApplication.shared
        app.finishLaunching()
        let frame = NSRect(x: 60, y: 60, width: 240, height: 160), titled: NSWindow.StyleMask = [.titled, .closable, .resizable]
        let plain = NSWindow(contentRect: frame, styleMask: titled, backing: .buffered, defer: false)
        let thief = Thief(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let hosted = NSWindow(contentViewController: NSHostingController(rootView: TextField("", text: .constant("")).frame(width: 200, height: 80)))
        let kinds: [(String, NSWindow)] = [
            ("menu bar panel", BarPanel(model: BarModel())), ("window", plain), ("panel", thief), ("window that insists", Stubborn(contentRect: frame, styleMask: titled, backing: .buffered, defer: false)),
            ("SwiftUI window", hosted), ("sheet", NSPanel(contentRect: frame, styleMask: titled, backing: .buffered, defer: false)), ("alert", NSAlert().window),
        ]
        func wait(_ seconds: Double) {
            let end = Date(timeIntervalSinceNow: seconds)
            while let e = app.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { app.sendEvent(e) }
        }
        func look(_ name: String) {
            var bad: [String] = []
            if app.isActive || NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() { bad.append("\(name): in front") }
            if app.keyWindow != nil || app.windows.contains(where: \.isKeyWindow) { bad.append("\(name): has the keyboard") }
            let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
            let mine = all.filter { $0[kCGWindowOwnerPID] as? pid_t == getpid() }
            if mine.isEmpty { bad.append("\(name): was not on the screen at all") }
            if mine.contains(where: { ($0[kCGWindowLayer] as? Int ?? 0) >= 0 }) { bad.append("\(name): above other windows") }
            guard bad.isEmpty else {
                print(bad.joined(separator: "\n"))
                fflush(stdout)
                exit(1)
            }
        }
        func click(_ w: NSWindow) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                guard let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: w.frame.width / 2, y: w.frame.height / 2), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { continue }
                app.postEvent(e, atStart: false)
            }
        }
        for (name, w) in kinds {
            w.alphaValue = 0
            w.isReleasedWhenClosed = false
            if name == "sheet" { plain.beginSheet(w) } else { w.level = .popUpMenu; w.makeKeyAndOrderFront(nil) }
            app.activate(ignoringOtherApps: true)
            w.orderFrontRegardless()
            w.makeKey()
            wait(0.1)
            click(w)
            wait(0.2)
            look(name)
            if name == "sheet" { plain.endSheet(w) }
        }
        let popover = NSPopover()
        popover.contentViewController = NSHostingController(rootView: Color.clear.frame(width: 80, height: 40))
        popover.animates = false
        popover.show(relativeTo: .zero, of: plain.contentView!, preferredEdge: .maxX)
        popover.contentViewController?.view.window?.alphaValue = 0
        wait(0.1)
        if let w = popover.contentViewController?.view.window { click(w) }
        wait(0.2)
        look("popover")
        print("stayed behind: \(kinds.count + 1) kinds")
        fflush(stdout)
        exit(0)
    }
}
#endif
