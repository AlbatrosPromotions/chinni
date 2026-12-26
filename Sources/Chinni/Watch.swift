import AppKit
import ChinniCore
import ServiceManagement
import SwiftUI
import UserNotifications

/// The promise to speak up before the disk is full, or when worktrees pile up. Off until the person turns it on.
/// launchd wakes `Chinni --watch` once a day; it looks, perhaps leaves one notification, and quits.
@MainActor @Observable
final class Watch: NSObject {
    enum Problem: Equatable { case notifications, background, place }
    /// What it may speak about, each with a switch of its own. The words are the keys in the preferences.
    enum Topic: String, CaseIterable { case piles = "watch.wanted", filling = "watch.filling" }

    private var active: Set<Topic> = []
    /// Worktrees piling up.
    var isOn: Bool { active.contains(.piles) }
    /// The disk about to be full.
    var warns: Bool { active.contains(.filling) }
    private(set) var problem: Problem?
    /// Called when a notification is clicked.
    @ObservationIgnored var open: ((Topic) -> Void)? { didSet { if let wasClicked, open != nil { clicked(wasClicked) } } }
    @ObservationIgnored private var wasClicked: Topic?

    nonisolated static let argument = "--watch"
    /// The same identifier replaces an older notice instead of piling up next to it.
    nonisolated private static func notice(_ t: Topic) -> String { t == .piles ? "worktrees" : "filling" }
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
        guard !Store.wanted.isEmpty else { active = []; return }
        Task {
            await Self.registerIfMoved()
            let allowed = await Self.mayNotify()
            guard !Store.wanted.isEmpty else { return }
            problem = !allowed ? .notifications : Self.service.status == .enabled ? nil : .background
            active = problem == nil ? Store.wanted : []
        }
    }

    private static var isRegistering = false

    /// launchd goes on starting the app from where it was registered, and fails there after a move while still calling it enabled.
    /// Registering again is not enough: the old record has to go first.
    private static func registerIfMoved() async {
        let here = Bundle.main.bundlePath
        guard !isRegistering, !InstallWindow.isTemporary(Bundle.main.bundleURL), Store.place != here || [.notRegistered, .notFound].contains(service.status) else { return }
        isRegistering = true
        defer { isRegistering = false }
        try? await service.unregister()
        do { try service.register(); Store.place = here } catch { NSLog("Chinni watch: \(error)") }
    }

    func set(_ on: Bool, _ topic: Topic = .piles) {
        problem = nil
        Store.want(topic, on)
        if on { active.insert(topic) } else { active.remove(topic) }
        guard Self.isBundled else { return }
        Task {
            if on { await start() } else if Store.wanted.isEmpty { try? await Self.service.unregister(); Store.place = nil }
        }
    }

    private func start() async {
        // macOS runs a freshly downloaded app from a hidden copy until it is moved.
        guard !InstallWindow.isTemporary(Bundle.main.bundleURL) else { return fail(.place) }
        guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) == true else { return fail(.notifications) }
        await Self.registerIfMoved()
        if Self.service.status != .enabled { fail(.background) }
    }

    private func fail(_ why: Problem) {
        problem = why
        active = []
        if why == .place { for t in Topic.allCases { Store.want(t, false) } }
    }

    func openSettings() {
        switch problem {
        case .background: SMAppService.openSystemSettingsLoginItems()
        case .notifications: NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
        case .place, nil: break
        }
    }

    private func clicked(_ topic: Topic) {
        guard let open else { wasClicked = topic; return }
        wasClicked = nil
        open(topic)
    }

    nonisolated private static func mayNotify() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return s == .authorized || s == .provisional
    }

    nonisolated static func remember(_ repositories: [URL]) { Store.repositories = repositories.map(\.path) }

    /// Kept in the app's own preferences on this Mac.
    private enum Store {
        private static var d: UserDefaults { .standard }
        static var wanted: Set<Topic> { Set(Topic.allCases.filter { d.bool(forKey: $0.rawValue) }) }
        static func want(_ t: Topic, _ on: Bool) { d.set(on, forKey: t.rawValue) }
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
        static var toldFilling: FillWatch.Told? {
            get { (d.object(forKey: "watch.fillingTold") as? Date).map { .init(date: $0, days: d.integer(forKey: "watch.fillingDays")) } }
            set { d.set(newValue?.date, forKey: "watch.fillingTold"); d.set(newValue?.days ?? 0, forKey: "watch.fillingDays") }
        }
    }
}

extension Watch: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler done: @escaping () -> Void) {
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            let topic: Topic = response.notification.request.identifier == Self.notice(.filling) ? .filling : .piles
            Task { @MainActor in self.clicked(topic) }
        }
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
            if word == "on" { Store.want(.piles, true); try service.register() }
            if word == "off" {
                UNUserNotificationCenter.current().removeAllDeliveredNotifications()
                Topic.allCases.forEach { Store.want($0, false) }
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

        let wanted = isTrial ? Set(Topic.allCases) : Store.wanted
        guard isTrial || (!wanted.isEmpty && !ProcessInfo.processInfo.isLowPowerModeEnabled) else { return }
        // The page of the day first: both notices lean on it. The menu bar may have written it already.
        if !isTrial { await DiaryWork.keepIfDue(in: workspace) }
        // One notice a day is enough, and the full disk is the bigger news.
        if wanted.contains(.filling), let disk, await tellFilling(disk, workspace, isTrial: isTrial) { return }
        guard wanted.contains(.piles) else { return }
        if !isTrial, let looked = Store.looked, !DiaryRule.isDue(looked, onBattery: DiaryWork.onBattery, lowPower: false) { return }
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

        guard await tell(.piles, title(pile), text(pile, disk: disk)) else { return }
        Store.told = .init(date: .now, bytes: pile.bytes)
        say("told: \(title(pile)) | \(text(pile, disk: disk))")
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications().map(\.request.identifier)
        say("delivered: \(delivered)")
    }

    nonisolated private static func tell(_ topic: Topic, _ title: String, _ body: String) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        do { try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: notice(topic), content: content, trigger: nil)) } catch {
            NSLog("Chinni watch: \(error)")
            return false
        }
        // The request leaves this process a moment after `add` returns.
        try? await Task.sleep(for: .seconds(2))
        return true
    }

    /// Says how many days are left while something can still be done about it.
    nonisolated private static func tellFilling(_ disk: DiskSpace, _ workspace: Workspace, isTrial: Bool) async -> Bool {
        let store = BarStore()
        var levels = store.history
        if !isTrial {
            // Without the menu bar nobody else writes the free space down.
            levels.note(disk.free, on: DiskHistory.day())
            store.history = levels
        }
        let forecast = levels.forecast(total: disk.total)
        guard case .fills(let days, let perDay) = forecast, FillWatch.shouldTell(forecast, told: Store.toldFilling) else { return false }
        let who = FillWatch.growers(DiaryWork.keeper(in: workspace).load()).first
        guard isBundled, await mayNotify(), await tell(.filling, title(filling: days), text(perDay: perDay, who: who)) else { return false }
        Store.toldFilling = .init(date: .now, days: days)
        return true
    }

    nonisolated static func title(filling days: Int) -> String { days < 1 ? tr("Disk bugun töladi") : tr("Disk \(days) kunda töladi") }
    nonisolated static func text(perDay: Int64, who: DiskSum?) -> String {
        guard let who else { return tr("Kuniga örtaça \(Format.size(perDay)) qöşilyapti. Kim qöşayotganini körsataman.") }
        return tr("Kuniga örtaça \(Format.size(perDay)) qöşilyapti. Oxirgi haftada eng köpi: \(HistoryText.name(who.owner)), \(Format.size(who.net)).")
    }

    /// What such a notice looks like, for the picture in the settings.
    static func example(_ topic: Topic) -> String { topic == .filling ? title(filling: 12) : tr("Loyiha nusxalari \(Format.size(18_000_000_000)) joy egallab turibdi") }

    nonisolated static func title(_ pile: PileWatch.Pile) -> String { tr("Loyiha nusxalari \(Format.size(pile.bytes)) joy egallab turibdi") }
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
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { watch.isOn }, set: { watch.set($0) })) {
                Text(tr("Loyiha nusxalari yiğilsa, ogohlantirsin")).font(.ui(.body, .medium)).padding(.trailing, 4)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(Palette.mark(scheme))
            Text(detail)
                .font(.ui(.note))
                .lineSpacing(2)
                .foregroundStyle(watch.problem == nil ? AnyShapeStyle(.soft) : AnyShapeStyle(Warn()))
                .fixedSize(horizontal: false, vertical: true)
            if watch.problem == .notifications || watch.problem == .background {
                Button(tr("Sozlamani oçiş")) { watch.openSettings() }.buttonStyle(.words).font(.ui(.note))
            }
        }
    }

    private var detail: String {
        watch.trouble ?? tr("Cubeam yopiq bölsa ham kuniga bir marta qaraydi. Disk töla boşlasa, haftasiga köpi bilan bitta xabar keladi. Özi heç narsa öçirmaydi.")
    }
}

extension Watch {
    /// Why it cannot keep its promise.
    var trouble: String? {
        switch problem {
        case .notifications: tr("macOS sozlamalarida Cubeam xabarlariga ruxsat berilmagan.")
        case .background: tr("macOS sozlamalarida Cubeamʼga fonda işlaş taqiqlangan.")
        case .place: tr("Avval Cubeamʼni Applications papkasiga köçirib, qayta oçing.")
        case nil: nil
        }
    }
}

/// The same promise about the whole disk, and the diary behind it.
struct FillingSwitch: View {
    @Environment(Watch.self) private var watch
    @Environment(\.colorScheme) private var scheme
    @AppStorage(DiaryWork.off) private var isOff = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            part(tr("Disk tölişidan oldin ogohlantirsin"), isOn: Binding(get: { watch.warns }, set: { watch.set($0, .filling) }),
                 tr("Ikki hafta qolganda bitta xabar keladi: neça kun qolgani va kim eng köp joy olayotgani. Haftasiga köpi bilan bir marta."))
            if let problem = watch.trouble {
                VStack(alignment: .leading, spacing: 4) {
                    Text(problem).font(.ui(.note)).foregroundStyle(Warn()).fixedSize(horizontal: false, vertical: true)
                    if watch.problem != .place { Button(tr("Sozlamani oçiş")) { watch.openSettings() }.buttonStyle(.words).font(.ui(.note)) }
                }
            }
            part(tr("Har kuni yozib borsin"), isOn: Binding(get: { !isOff }, set: { isOff = !$0 }),
                 tr("Kuniga bir marta diskni jimgina ölçaydi. Yozuv faqat şu Macʼda turadi, içida papka nomlari va hajmlari bor."))
        }
    }

    private func part(_ title: String, isOn: Binding<Bool>, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: isOn) { Text(title).font(.ui(.body, .medium)).padding(.trailing, 4) }
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Palette.mark(scheme))
            Text(detail).font(.ui(.note)).lineSpacing(2).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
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
                Text(tr("Yaxşi. Yana yiğilib, disk töla boşlasa, aytaman.")).foregroundStyle(.soft)
            } else if !watch.isOn {
                Text(watch.problem == nil ? tr("Yana yiğilib ketsa, aytib turaymi?") : tr("macOS ruxsat bermadi.")).foregroundStyle(.soft)
                Button(watch.problem == nil ? tr("Ha, ogohlantir") : tr("Sozlamani oçiş")) { watch.problem == nil ? watch.set(true) : watch.openSettings() }
                    .buttonStyle(.words)
            }
        }
        .font(.ui(.body))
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
        .buttonStyle(.words)
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            WatchSwitch().frame(width: 300, alignment: .leading).padding(20)
        }
    }
    private struct BellLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 5) {
                configuration.icon.font(.system(size: 11, weight: .medium))
                configuration.title.font(.ui(.body))
            }
        }
    }
}
