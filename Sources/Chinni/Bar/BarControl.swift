import AppKit
import ChinniCore
import ServiceManagement

/// The menu bar is a small app of its own inside Chinni.app, so that it stays light and goes on when the main window is closed.
/// Both are the same program; its bundle tells it which one it is.
@MainActor enum BarControl {
    nonisolated static let suffix = ".menu"
    nonisolated static var isHelper: Bool { Bundle.main.bundleIdentifier?.hasSuffix(suffix) == true || CommandLine.arguments.contains("--bar") }
    nonisolated static var mainID: String {
        let id = Bundle.main.bundleIdentifier ?? "uz.chinni.app"
        return id.hasSuffix(suffix) ? String(id.dropLast(suffix.count)) : id
    }
    nonisolated static let scheme = "chinni"

    /// Chinni.app, asked from either of the two.
    nonisolated private static var mainApp: URL {
        let here = Bundle.main.bundleURL
        // Chinni.app/Contents/Library/LoginItems/ChinniMenu.app
        return Bundle.main.bundleIdentifier?.hasSuffix(suffix) == true ? here.appending(path: "../../../..").standardizedFileURL : here
    }
    /// Fonts and pictures lie in the main app; the menu bar app inside it reads them from there.
    nonisolated static var resources: URL { mainApp.appending(path: "Contents/Resources") }
    nonisolated private static var helper: URL { mainApp.appending(path: "Contents/Library/LoginItems/ChinniMenu.app") }
    nonisolated private static var isBundled: Bool { mainApp.pathExtension == "app" }
    private static var running: [NSRunningApplication] { NSRunningApplication.runningApplications(withBundleIdentifier: mainID + suffix) }
    private static var service: SMAppService { .loginItem(identifier: mainID + suffix) }

    // MARK: From the main app

    static var isWanted: Bool { BarStore().wanted }

    /// Called when the main app starts, and when the person flips the switch.
    static func show() {
        guard isBundled, isWanted, !mainApp.path.contains("/AppTranslocation/") else { return }
        let old = running
        let mine = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        if !old.isEmpty, BarStore().version == mine { return }
        old.forEach { $0.terminate() }
        Task {
            for _ in 0..<20 where !old.allSatisfy(\.isTerminated) { try? await Task.sleep(for: .milliseconds(100)) }
            let how = NSWorkspace.OpenConfiguration()
            how.activates = false
            how.addsToRecentItems = false
            do { _ = try await NSWorkspace.shared.openApplication(at: helper, configuration: how) } catch { NSLog("Chinni menu bar: \(error)") }
        }
    }

    static func set(_ on: Bool) {
        let store = BarStore()
        store.wanted = on
        if on { show(); return }
        store.startsAtLogin = false
        if isBundled { Task { try? await service.unregister() } }
        running.forEach { $0.terminate() }
    }

    /// `--bar-login on|off`, run by the menu bar in the main app's name: macOS lets only the main app register its helpers.
    nonisolated static func answerIfAsked() {
        let a = CommandLine.arguments
        if a.contains("--trash-size") {
            let bin = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
            // Unreadable without Full Disk Access; an unknown size is not zero.
            guard (try? FileManager.default.contentsOfDirectory(at: bin, includingPropertiesForKeys: nil)) != nil,
                  let size = try? TreeWalker.measure(bin).size else { exit(1) }
            print(size)
            exit(0)
        }
        guard let i = a.firstIndex(of: "--bar-login"), a.count > i + 1 else { return }
        let service = SMAppService.loginItem(identifier: mainID + suffix)
        do { if a[i + 1] == "on" { try service.register() } else { try service.unregister() } } catch {
            NSLog("Chinni at login: \(error), status \(service.status.rawValue)")
            exit(1)
        }
        exit(a[i + 1] == "on" && service.status != .enabled ? 1 : 0)
    }

    // MARK: From the menu bar

    static func openMain(_ where: String) {
        guard isBundled, let url = URL(string: "\(scheme)://\(`where`)") else { return }
        let how = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([url], withApplicationAt: mainApp, configuration: how)
    }

    /// The Trash is opened, not emptied: Chinni deletes for good only what it moved there itself.
    static func openTrash() { NSWorkspace.shared.open(.homeDirectory.appending(path: ".Trash")) }

    enum Setting: String {
        case battery = "com.apple.Battery-Settings.extension", firewall = "com.apple.Network-Settings.extension?Firewall"
    }
    static func openSettings(_ s: Setting) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:" + s.rawValue)!) }

    /// Taken away by the person, from the menu bar itself.
    static func remove() {
        BarStore().wanted = false
        Task {
            _ = await setLogin(false)
            NSApp.terminate(nil)
        }
    }

    nonisolated static func setLogin(_ on: Bool) async -> Bool { await ask(["--bar-login", on ? "on" : "off"]) != nil }
    /// Full Disk Access belongs to the main app, so it does the counting. nil without that access.
    nonisolated static func trashSize() async -> Int64? { await ask(["--trash-size"]).flatMap { Int64($0.trimmingCharacters(in: .whitespacesAndNewlines)) } }

    /// Runs the main program for one short answer, answering for itself before macOS rather than for the menu bar.
    nonisolated private static func ask(_ words: [String]) async -> String? {
        guard isBundled else { return nil }
        let program = mainApp.appending(path: "Contents/MacOS/Chinni").path
        return await withCheckedContinuation { c in
            DispatchQueue.global(qos: .utility).async { c.resume(returning: OwnName.run(program, words)) }
        }
    }
}
