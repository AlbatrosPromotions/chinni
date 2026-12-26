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
    /// None for a bare debug binary: it carries the real app's identifier, and would quit the menu bar the person is using.
    private static var running: [NSRunningApplication] { isBundled ? NSRunningApplication.runningApplications(withBundleIdentifier: mainID + suffix) : [] }
    private static var service: SMAppService { .loginItem(identifier: mainID + suffix) }

    /// Version and place. One left over from before an update or a move is started again.
    static let stamp = "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") \(mainApp.path)"

    // MARK: From the main app

    static var isWanted: Bool { BarStore().wanted }

    /// Called when the main app starts, and when the person flips the switch.
    static func show() {
        guard isBundled, isWanted, !mainApp.path.contains("/AppTranslocation/") else { return }
        Task {
            let store = BarStore(), old = running
            // After a move macOS still opens the old place at login, and fails there; see `Watch.registerIfMoved`.
            let isMoved = store.startsAtLogin && store.place != mainApp.path
            if !isMoved, !old.isEmpty, store.version == stamp { return }
            await quit(old)
            if isMoved {
                try? await service.unregister()
                do { try service.register() } catch {
                    NSLog("Chinni at login: \(error)")
                    store.startsAtLogin = false
                }
                store.place = mainApp.path
                // Registering also starts it. If it were opened here as well, one of the two would step back.
                for _ in 0..<50 where store.startsAtLogin && running.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
            }
            if running.isEmpty { open { if let e = $0 { NSLog("Chinni menu bar: \(e)") } } }
        }
    }

    /// Always before unregistering: macOS stops by force the one it opened at login.
    private static func quit(_ old: [NSRunningApplication]) async {
        old.forEach { $0.terminate() }
        for _ in 0..<30 where !old.allSatisfy(\.isTerminated) { try? await Task.sleep(for: .milliseconds(100)) }
    }

    /// Started with this word, the menu bar waits for the one before it to go, then opens the panel where the person left it.
    nonisolated static let takesOver = "--take-over"
    nonisolated private static func open(_ words: [String] = [], done: @escaping @Sendable (Error?) -> Void) {
        let how = NSWorkspace.OpenConfiguration()
        how.activates = false
        how.addsToRecentItems = false
        how.createsNewApplicationInstance = !words.isEmpty
        how.arguments = words
        // Otherwise macOS tells the person "ChinniMenu is not open anymore" when one steps back for another.
        how.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: helper, configuration: how) { done($1) }
    }

    static func set(_ on: Bool) {
        let store = BarStore()
        store.wanted = on
        if on { show(); return }
        store.startsAtLogin = false
        Task {
            await quit(running)
            if isBundled { try? await service.unregister() }
        }
    }

    /// The switch in the settings of the main app; the one in the panel goes through `--bar-login`.
    static func setLoginHere(_ on: Bool) async -> Bool {
        let store = BarStore()
        store.askedAboutLogin = true
        store.startsAtLogin = on
        guard isBundled else { return true }
        defer { tellChanged() }
        do {
            await quit(running)
            if on {
                try service.register()
                store.place = mainApp.path
                guard service.status == .enabled else { throw CocoaError(.featureUnsupported) }
                // Registering also starts it, as in `show`.
                for _ in 0..<50 where running.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
                show()
            } else {
                try await service.unregister()
                store.place = nil
                show()
            }
            return true
        } catch {
            NSLog("Chinni at login: \(error), status \(service.status.rawValue)")
            store.startsAtLogin = !on
            show()
            return false
        }
    }

    /// The menu bar and the settings window each keep their own copy of the settings while they are open.
    nonisolated static var changed: Notification.Name { .init(mainID + suffix + ".changed") }
    static func tellChanged() { if isBundled { DistributedNotificationCenter.default().postNotificationName(changed, object: nil, deliverImmediately: true) } }

    /// `--bar-login on|off`, run by the menu bar in the main app's name: macOS lets only the main app register its helpers.
    nonisolated static func answerIfAsked() {
        let a = CommandLine.arguments
        if a.contains("--trash-size") {
            let bin = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
            // Unreadable without Full Disk Access; an unknown size is not zero.
            guard (try? FileManager.default.contentsOfDirectory(at: bin, includingPropertiesForKeys: nil)) != nil,
                  let size = try? TreeWalker.measure(bin).size else { exit(1) }
            // And how much of it this app moved there itself.
            let ours = TrashLedger.load(TrashLedger.file(in: .live, id: mainID)).reduce(0) { $0 + $1.item.size }
            print(size, ours)
            exit(0)
        }
        if a.contains(DiaryWork.argument) { DiaryWork.keepAndQuit() }
        guard let i = a.firstIndex(of: "--bar-login"), a.count > i + 1 else { return }
        let service = SMAppService.loginItem(identifier: mainID + suffix)
        UserDefaults.standard.set(a[i + 1] == "on" ? mainApp.path : nil, forKey: BarStore.place)
        // Unregistering stops the asking menu bar by force when macOS opened it at login. It only asked not to be opened next time, so another takes over.
        if a[i + 1] == "off", ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == mainID + suffix, UserDefaults.standard.object(forKey: "bar.wanted") as? Bool ?? true {
            let opened = DispatchSemaphore(value: 0)
            open([takesOver]) { _ in opened.signal() }
            _ = opened.wait(timeout: .now() + 5)
        }
        do { if a[i + 1] == "on" { try service.register() } else { try service.unregister() } } catch {
            NSLog("Chinni at login: \(error), status \(service.status.rawValue)")
            exit(1)
        }
        exit(a[i + 1] == "on" && service.status != .enabled ? 1 : 0)
    }

    // MARK: From the menu bar

    /// Told when the main app did not open, with the reason macOS gave.
    static var hasFailed: ((String) -> Void)?
    static func openMain(_ where: String) {
        guard isBundled, let url = URL(string: "\(scheme)://\(`where`)") else { return }
        let id = mainID
        Task {
            do { _ = try await NSWorkspace.shared.open([url], withApplicationAt: mainApp, configuration: .init()) } catch {
                NSLog("Cubeam did not open: \(error)")
                // Moved or renamed while this went on running: macOS knows where it is now.
                if let there = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id), (try? await NSWorkspace.shared.open([url], withApplicationAt: there, configuration: .init())) != nil { return }
                hasFailed?(error.localizedDescription)
            }
        }
    }

    /// The Trash is opened, not emptied: Chinni deletes for good only what it moved there itself.
    static func openTrash() { NSWorkspace.shared.open(.homeDirectory.appending(path: ".Trash")) }

    enum Setting: String {
        case battery = "com.apple.Battery-Settings.extension", firewall = "com.apple.Network-Settings.extension?Firewall"
    }
    static func openSettings(_ s: Setting) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:" + s.rawValue)!) }

    /// Taken away by the person, from the menu bar itself.
    static func remove() {
        let store = BarStore()
        store.wanted = false
        store.startsAtLogin = false
        Task {
            _ = await setLogin(false)
            tellChanged()
            NSApp.terminate(nil)
        }
    }

    nonisolated static func setLogin(_ on: Bool) async -> Bool { await ask(["--bar-login", on ? "on" : "off"]) != nil }
    /// Full Disk Access belongs to the main app, so it does the counting. nil without that access.
    nonisolated static func trashSize() async -> (all: Int64, ours: Int64)? {
        let sizes = await ask(["--trash-size"])?.split(whereSeparator: \.isWhitespace).compactMap { Int64($0) } ?? []
        return sizes.first.map { ($0, sizes.count > 1 ? sizes[1] : 0) }
    }

    /// Today's page of the disk's diary. Quiet work of some minutes.
    nonisolated static func keepDiary() async { _ = await ask([DiaryWork.argument], limit: 960) }

    /// Runs the main program for one short answer, answering for itself before macOS rather than for the menu bar.
    nonisolated private static func ask(_ words: [String], limit: Double = 30) async -> String? {
        guard isBundled else { return nil }
        let program = mainApp.appending(path: "Contents/MacOS/Chinni").path
        return await withCheckedContinuation { c in
            DispatchQueue.global(qos: .utility).async { c.resume(returning: OwnName.run(program, words, limit: limit)) }
        }
    }
}
