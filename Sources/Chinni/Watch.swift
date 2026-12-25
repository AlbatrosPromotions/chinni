import AppKit
import ChinniCore
import IOKit.ps
import ServiceManagement
import SwiftUI
import UserNotifications

/// The promise to speak up when worktrees fill the disk. Off until the person turns it on.
/// launchd wakes `Chinni --watch` once a day; it looks, perhaps leaves one notification, and quits.
@MainActor @Observable
final class Watch: NSObject {
    enum Problem: Equatable { case notifications, background, place }

    private(set) var isOn = false
    private(set) var problem: Problem?
    /// Called when the notification is clicked.
    @ObservationIgnored var open: (() -> Void)? { didSet { if wasClicked, open != nil { clicked() } } }
    @ObservationIgnored private var wasClicked = false

    nonisolated static let argument = "--watch"
    nonisolated private static let notice = "worktrees"
    /// A bare debug binary has no bundle, and asking for the notification centre there would crash.
    nonisolated private static var isBundled: Bool { Bundle.main.bundleURL.pathExtension == "app" }
    private static var service: SMAppService { .agent(plistName: "\(Bundle.main.bundleIdentifier ?? "uz.chinni.app").watch.plist") }

    override init() {
        super.init()
        guard Self.isBundled else { return }
        // Before the app finishes launching, or a click that launched it would be lost.
        UNUserNotificationCenter.current().delegate = self
        refresh()
    }

    /// The person can also switch it off in System Settings, so the system is asked each time.
    func refresh() {
        guard Self.isBundled else { return }
        guard Store.wanted else { isOn = false; return }
        Task {
            await Self.registerIfMoved()
            let allowed = await Self.mayNotify()
            guard Store.wanted else { return }
            problem = !allowed ? .notifications : Self.service.status == .enabled ? nil : .background
            isOn = problem == nil
        }
    }

    private static var isRegistering = false

    /// launchd goes on starting the app from where it was registered, and fails there after a move while still calling it enabled.
    /// Registering again is not enough: the old record has to go first.
    private static func registerIfMoved() async {
        let here = Bundle.main.bundlePath
        guard !isRegistering, !here.contains("/AppTranslocation/"), Store.place != here || [.notRegistered, .notFound].contains(service.status) else { return }
        isRegistering = true
        defer { isRegistering = false }
        try? await service.unregister()
        do { try service.register(); Store.place = here } catch { NSLog("Chinni watch: \(error)") }
    }

    func set(_ on: Bool) {
        problem = nil
        Store.wanted = on
        isOn = on
        guard Self.isBundled else { return }
        Task {
            if on { await start() } else { try? await Self.service.unregister(); Store.place = nil }
        }
    }

    private func start() async {
        // macOS runs a freshly downloaded app from a hidden copy until it is moved.
        guard !Bundle.main.bundlePath.contains("/AppTranslocation/") else { return fail(.place) }
        guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) == true else { return fail(.notifications) }
        await Self.registerIfMoved()
        if Self.service.status != .enabled { fail(.background) }
    }

    private func fail(_ why: Problem) {
        problem = why
        isOn = false
        if why == .place { Store.wanted = false }
    }

    func openSettings() {
        switch problem {
        case .background: SMAppService.openSystemSettingsLoginItems()
        case .notifications: NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        case .place, nil: break
        }
    }

    private func clicked() {
        guard let open else { wasClicked = true; return }
        wasClicked = false
        open()
    }

    nonisolated private static func mayNotify() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return s == .authorized || s == .provisional
    }

    nonisolated static func remember(_ repositories: [URL]) { Store.repositories = repositories.map(\.path) }

    /// Kept in the app's own preferences on this Mac.
    private enum Store {
        private static var d: UserDefaults { .standard }
        static var wanted: Bool {
            get { d.bool(forKey: "watch.wanted") }
            set { d.set(newValue, forKey: "watch.wanted") }
        }
        static var repositories: [String] {
            get { d.stringArray(forKey: "watch.repositories") ?? [] }
            set { d.set(newValue, forKey: "watch.repositories") }
        }
        /// Where the app stood when launchd learned of it.
        static var place: String? {
            get { d.string(forKey: "watch.place") }
            set { d.set(newValue, forKey: "watch.place") }
        }
        static var looked: Date? {
            get { d.object(forKey: "watch.looked") as? Date }
            set { d.set(newValue, forKey: "watch.looked") }
        }
        static var told: PileWatch.Told? {
            get { (d.object(forKey: "watch.told") as? Date).map { .init(date: $0, bytes: Int64(d.integer(forKey: "watch.toldBytes"))) } }
            set { d.set(newValue?.date, forKey: "watch.told"); d.set(Int(newValue?.bytes ?? 0), forKey: "watch.toldBytes") }
        }
    }
}

extension Watch: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier { Task { @MainActor in self.clicked() } }
        done()
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }
}

#if DEBUG
extension Watch {
    /// `CHINNI_WATCH=on|off|status|opened` talks to launchd alone, without asking for permission to notify.
    static func trial(_ word: String) {
        let names = ["not registered", "enabled", "requires approval", "not found"]
        do {
            if word == "on" { Store.wanted = true; try service.register() }
            if word == "off" {
                UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                Store.wanted = false
                try service.unregister()
            }
        } catch { print("error: \(error)") }
        if word == "opened" {
            Task { await registerIfMoved(); print("opened, launchd: \(names[service.status.rawValue])"); exit(0) }
            dispatchMain()
        }
        print("launchd: \(names[service.status.rawValue])")
    }
}
#endif

// MARK: The daily look

extension Watch {
    /// Runs without a window or a Dock icon, and never outlives a quarter of an hour.
    nonisolated static func lookOnceAndQuit() -> Never {
        TreeWalker.forbidCloudDownloads()
        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 900) { exit(0) }
        Task.detached(priority: .background) {
            await look()
            exit(0)
        }
        dispatchMain()
    }

    nonisolated private static func look() async {
        var workspace = Workspace.live, disk = DiskSpace.current(at: workspace.home), isTrial = false
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let path = env["CHINNI_SANDBOX"] { workspace = .sandbox(URL(filePath: path)) }
        // `CHINNI_TRIAL=free,total` in GB: a pretend disk, without the once-a-day rule.
        if let sizes = env["CHINNI_TRIAL"]?.split(separator: ",").compactMap({ Int64($0) }), sizes.count == 2 {
            disk = DiskSpace(total: sizes[1] * 1_000_000_000, free: sizes[0] * 1_000_000_000)
            isTrial = true
            // Provisional permission asks nobody; the notice goes quietly to Notification Centre.
            if isBundled {
                do { _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .provisional]) } catch {
                    FileHandle.standardError.write(Data("permission: \(error)\n".utf8))
                }
            }
        }
        #endif
        func say(_ s: String) { if isTrial { FileHandle.standardError.write(Data((s + "\n").utf8)) } }

        guard isTrial || (Store.wanted && !ProcessInfo.processInfo.isLowPowerModeEnabled) else { return }
        if !isTrial, let looked = Store.looked {
            let since = abs(looked.timeIntervalSinceNow)
            // A look costs about a minute of quiet work, so on battery it waits for the charger, up to three days.
            let onBattery = IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey
            if since < 20 * 3600 || (onBattery && since < 72 * 3600) { return }
        }
        guard let disk, PileWatch.isFilling(disk) else {
            say("disk has room")
            Store.looked = .now
            return
        }
        guard let git = Git.locate() else { return }
        // Without full access, walking the home folder could raise a permission question out of nowhere,
        // so then only the repositories seen in the app are visited.
        let known = AppModel.hasFullAccess() || workspace.trashOverride != nil ? nil : Store.repositories.map { URL(filePath: $0) }
        let began = ContinuousClock.now
        guard let items = try? await WorktreeScanner(workspace, git: git).scan(known, progress: { _ in }) else { return }
        Store.looked = .now
        let pile = PileWatch.Pile(items)
        UserDefaults.standard.set(Int(pile.bytes), forKey: "watch.pile") // for the menu bar
        say("looked in \(ContinuousClock.now - began): \(items.count) rows, \(pile), needs \(PileWatch.enough(disk))")
        guard PileWatch.shouldTell(pile, disk: disk, told: Store.told) else { return say("nothing to say") }
        guard isBundled, await mayNotify() else { return say("may not notify") }

        let content = UNMutableNotificationContent()
        content.title = title(pile)
        content.body = text(pile, disk: disk)
        // The same identifier replaces an older notice instead of piling up next to it.
        do {
            try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notice, content: content, trigger: nil))
            Store.told = .init(date: .now, bytes: pile.bytes)
            say("told: \(content.title) | \(content.body)")
            // The request leaves this process a moment after `add` returns.
            try? await Task.sleep(for: .seconds(2))
            let delivered = await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.identifier)
            say("delivered: \(delivered)")
        } catch { NSLog("Chinni watch: \(error)") }
    }

    nonisolated static func title(_ pile: PileWatch.Pile) -> String { tr("Worktreeʼlar \(Format.size(pile.bytes)) joy egallab turibdi") }
    nonisolated static func text(_ pile: PileWatch.Pile, disk: DiskSpace) -> String {
        let left = tr("Diskda \(Format.size(disk.free)) böş joy qoldi.")
        if pile.safe >= pile.bytes / 100 * 99 { return tr("\(left) Hammasini bexatar tozalaş mumkin.") }
        return pile.safe >= 100_000_000 ? tr("\(left) \(Format.size(pile.safe)) qismini bexatar tozalaş mumkin.") : tr("\(left) Keraksizlarini özingiz tanlaysiz.")
    }
}

// MARK: Views

/// The switch with its plain-language promise.
struct WatchSwitch: View {
    @Environment(Watch.self) private var watch
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { watch.isOn }, set: { watch.set($0) })) {
                Text(tr("Worktreeʼlar yiğilsa, ogohlantirsin")).font(.ui(13, .medium)).padding(.trailing, 4)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(palette.mark(scheme))
            Text(detail)
                .font(.ui(12))
                .lineSpacing(2)
                .foregroundStyle(watch.problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Warn()))
                .fixedSize(horizontal: false, vertical: true)
            if watch.problem == .notifications || watch.problem == .background {
                Button(tr("Sozlamani oçiş")) { watch.openSettings() }.buttonStyle(.link).font(.ui(12)).foregroundStyle(.primary)
            }
        }
    }

    private var detail: String {
        switch watch.problem {
        case .notifications: tr("macOS sozlamalarida Çinni xabarlariga ruxsat berilmagan.")
        case .background: tr("macOS sozlamalarida Çinniga fonda işlaş taqiqlangan.")
        case .place: tr("Avval Çinnini Applications papkasiga köçirib, qayta oçing.")
        case nil: tr("Çinni yopiq bölsa ham kuniga bir marta qaraydi. Disk töla boşlasa, haftasiga köpi bilan bitta xabar keladi. Özi heç narsa öçirmaydi.")
        }
    }
}

/// Asked once the worktrees are gone, when the answer is most likely to be known.
struct WatchOffer: View {
    @Environment(Watch.self) private var watch
    @State private var wasOff = false
    var body: some View {
        HStack(spacing: 8) {
            if watch.isOn, wasOff {
                Text(tr("Yaxşi. Yana yiğilib, disk töla boşlasa, aytaman.")).foregroundStyle(.secondary)
            } else if !watch.isOn {
                Text(watch.problem == nil ? tr("Yana yiğilib ketsa, aytib turaymi?") : tr("macOS ruxsat bermadi.")).foregroundStyle(.secondary)
                Button(watch.problem == nil ? tr("Ha, ogohlantir") : tr("Sozlamani oçiş")) { watch.problem == nil ? watch.set(true) : watch.openSettings() }
                    .buttonStyle(.link).foregroundStyle(.primary)
            }
        }
        .font(.ui(13))
        .onAppear { wasOff = !watch.isOn }
    }
}

/// The bell beside the results, opening the same switch.
struct WatchBell: View {
    @Environment(Watch.self) private var watch
    @State private var shown = false
    var body: some View {
        Button { shown.toggle() } label: {
            Label(tr("Ogohlantiriş"), systemImage: watch.isOn ? "bell.fill" : "bell")
                .labelStyle(BellLabel())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            WatchSwitch().frame(width: 280, alignment: .leading).padding(20)
        }
    }
    private struct BellLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) {
                configuration.icon.font(.system(size: 11, weight: .medium))
                configuration.title.font(.ui(13))
            }
            .contentShape(Rectangle())
        }
    }
}
