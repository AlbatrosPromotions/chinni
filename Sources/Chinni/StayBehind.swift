#if DEBUG
import AppKit

/// Debug builds are started by tests and for pictures while somebody works on the same Mac. They must never come to the front or take the keyboard,
/// so that is how every debug build behaves: it cannot be activated, and its windows lie under everybody else's, where `screencapture -l` still sees them.
/// `CHINNI_FRONT=1` makes an ordinary app of it, for a person who wants to try it by hand.
@MainActor enum StayBehind {
    static let isOn = ProcessInfo.processInfo.environment["CHINNI_FRONT"] == nil
    private static let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.normalWindow)) - 1)

    /// Before the app has told macOS that it is there.
    static func begin() {
        guard isOn else { return }
        // The menu bar program needs its place in the menu bar, and does not come forward by itself.
        NSApplication.shared.setActivationPolicy(BarControl.isHelper ? .accessory : .prohibited)
        // SwiftUI asks for these on its own, so they are taken away at the root.
        let nothing: @convention(block) (AnyObject) -> Void = { _ in }
        let ignoring: @convention(block) (AnyObject, Bool) -> Void = { _, _ in }
        let policy: @convention(block) (AnyObject, Int) -> Bool = { _, _ in true }
        replace(NSApplication.self, "activate", nothing)
        replace(NSApplication.self, "activateIgnoringOtherApps:", ignoring)
        replace(NSApplication.self, "setActivationPolicy:", policy)
        replace(NSWindow.self, "makeKeyWindow", nothing)

        let behind: @convention(block) (NSWindow) -> Void = { $0.orderBack(nil) }
        let behindFor: @convention(block) (NSWindow, AnyObject?) -> Void = { w, _ in w.orderBack(nil) }
        replace(NSWindow.self, "orderFrontRegardless", behind)
        replace(NSWindow.self, "orderFront:", behindFor)
        replace(NSWindow.self, "makeKeyAndOrderFront:", behindFor)

        // The menu bar item itself has to stay where the menu bar is.
        let old = class_getInstanceMethod(NSWindow.self, NSSelectorFromString("setLevel:"))!
        typealias SetLevel = @convention(c) (NSWindow, Selector, Int) -> Void
        let set = unsafeBitCast(method_getImplementation(old), to: SetLevel.self)
        let lower: @convention(block) (NSWindow, Int) -> Void = { w, l in set(w, NSSelectorFromString("setLevel:"), isOurs(w) ? level.rawValue : l) }
        replace(NSWindow.self, "setLevel:", lower)
        // A window that never sets its level is lowered when it is first put anywhere.
        let order = class_getInstanceMethod(NSWindow.self, NSSelectorFromString("orderWindow:relativeTo:"))!
        typealias Order = @convention(c) (NSWindow, Selector, Int, Int) -> Void
        let put = unsafeBitCast(method_getImplementation(order), to: Order.self)
        let under: @convention(block) (NSWindow, Int, Int) -> Void = { w, place, other in
            if isOurs(w), w.level != level { w.level = level }
            put(w, NSSelectorFromString("orderWindow:relativeTo:"), isOurs(w) && place > 0 ? NSWindow.OrderingMode.below.rawValue : place, isOurs(w) && place > 0 ? 0 : other)
        }
        replace(NSWindow.self, "orderWindow:relativeTo:", under)
    }

    private static func isOurs(_ w: NSWindow) -> Bool { !NSStringFromClass(type(of: w)).contains("StatusBar") }

    private static func replace(_ type: AnyClass, _ name: String, _ block: Any) {
        guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { return NSLog("StayBehind: no \(name)") }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }
}
#endif
