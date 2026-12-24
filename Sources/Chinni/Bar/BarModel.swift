import AppKit
import ChinniCore
import Observation

/// What the menu bar knows and does. While the panel is closed it takes one light look every twenty seconds.
@MainActor @Observable
final class BarModel {
    enum Page: String, CaseIterable { case disk, memory, processor, battery, network, work, awake, gadgets, settings }
    /// What stands next to the plate in the menu bar.
    enum Beside: String, CaseIterable { case space, load, heat, none }
    /// Something the person is about to stop, waiting for a yes.
    enum Question: Equatable { case program(Program), listener(Listener) }

    private(set) var vitals: Vitals?
    private(set) var slow: Slow?
    private(set) var glance = Glance()
    /// One figure for every twenty seconds of the last hour.
    private(set) var loads: [Double] = []
    private(set) var downs: [Double] = []
    private(set) var ups: [Double] = []
    private(set) var history: DiskHistory
    private(set) var trash: Int64?
    var page: Page?
    var question: Question?
    /// One line about what was just done.
    var word: String?
    var beside: Beside { didSet { store.beside = beside; changed?() } }
    private(set) var startsAtLogin: Bool
    var asksAboutLogin: Bool

    /// The icon has to be drawn anew.
    @ObservationIgnored var changed: (() -> Void)?
    @ObservationIgnored let store: BarStore
    @ObservationIgnored private let monitor = Monitor()
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var resting: Task<Void, Never>?
    @ObservationIgnored private var notedAt = Date.distantPast
    @ObservationIgnored private var slowAt = Date.distantPast

    init(store: BarStore = BarStore()) {
        self.store = store
        beside = store.beside
        history = store.history
        startsAtLogin = store.startsAtLogin
        asksAboutLogin = !store.askedAboutLogin
    }

    var disk: DiskSpace? { vitals?.disk ?? glance.disk }
    var forecast: DiskHistory.Forecast { history.forecast(total: disk?.total ?? 0) }

    // MARK: Looking

    func rest() {
        resting = Task { [weak self] in
            while !Task.isCancelled {
                await self?.lookBriefly()
                try? await Task.sleep(for: .seconds(20), tolerance: .seconds(5))
            }
        }
    }

    private func lookBriefly() async {
        glance = await monitor.glance(withChip: beside == .heat)
        loads.append(glance.load)
        if loads.count > 180 { loads.removeFirst(loads.count - 180) }
        if let free = glance.disk?.free, -notedAt.timeIntervalSinceNow > 1800 {
            notedAt = .now
            history = store.history
            history.note(free, on: DiskHistory.day())
            store.history = history
        }
        changed?()
    }

    func open() {
        page = nil; question = nil; word = nil
        watching?.cancel()
        watching = Task { [weak self, monitor] in
            monitor.begin()
            // The first look only says where the counters stand.
            let first = await monitor.look()
            if self?.vitals == nil { self?.show(first, isWhole: false) }
            try? await Task.sleep(for: .milliseconds(700))
            while !Task.isCancelled {
                let v = await monitor.look()
                guard !Task.isCancelled else { return }
                self?.show(v, isWhole: true)
                try? await Task.sleep(for: .seconds(2))
            }
        }
        if -slowAt.timeIntervalSinceNow > 60 {
            slowAt = .now
            Task { [weak self, monitor] in self?.slow = await monitor.slow() }
            Task { [weak self] in self?.trash = await BarControl.trashSize() }
        }
    }

    func close() {
        watching?.cancel()
        watching = nil
        downs = []; ups = []
    }

    private(set) var isWhole = false
    func show(_ v: Vitals, isWhole: Bool) {
        vitals = v
        self.isWhole = isWhole
        guard isWhole else { return }
        downs = (downs + [v.network.down]).suffix(90)
        ups = (ups + [v.network.up]).suffix(90)
        changed?()
    }

    #if DEBUG
    func pose(_ v: Vitals, slow: Slow, history: DiskHistory, trash: Int64, loads: [Double], downs: [Double]) {
        show(v, isWhole: true)
        self.slow = slow; self.history = history; self.trash = trash; self.loads = loads; self.downs = downs
    }
    #endif

    // MARK: Doing

    func take(_ step: Diagnosis.Step) {
        switch step {
        case .none, .wait: break
        case .clean: BarControl.openMain("check")
        case .close(let p): question = .program(p)
        case .look: page = .work
        }
    }

    func answer(_ yes: Bool) {
        defer { question = nil }
        guard yes, let question else { return }
        switch question {
        case .program(let p): Task { await close(p) }
        case .listener(let l):
            word = switch Stopper.ask(l.process) {
            case .asked: "\(l.port)-port töxtatildi."
            case .gone: "U allaqaçon yopilgan ekan."
            case .refused: "macOS buni töxtatişga ruxsat bermadi."
            }
        }
    }

    private func close(_ p: Program) async {
        let name = BarText.name(p)
        // An app is asked the way ⌘Q asks it, so it can still offer to save.
        guard let app = NSRunningApplication(processIdentifier: p.id.pid), app.bundleURL?.path == p.bundle, app.terminate() else {
            word = Stopper.ask(p.id) == .asked ? "\(name) yopildi." : "\(name) yopilmadi."
            return
        }
        word = "\(name) yopilyapti."
        try? await Task.sleep(for: .seconds(4))
        word = app.isTerminated ? "\(name) yopildi." : "\(name) hali oçiq. Balki saqlaş haqida sörayotgandir."
    }

    func eject(_ g: Gadget) {
        guard let volume = g.volume else { return }
        do { try NSWorkspace.shared.unmountAndEjectDevice(at: volume); word = "\(g.name) uzildi, endi sugursangiz böladi." }
        catch { word = "\(g.name) band, uzilmadi. Undagi oçiq fayllarni yoping." }
        Task { slow = await monitor.slow() }
    }

    func setLogin(_ on: Bool) {
        startsAtLogin = on
        asksAboutLogin = false
        store.askedAboutLogin = true
        store.startsAtLogin = on
        Task { if await !BarControl.setLogin(on) { startsAtLogin = !on; store.startsAtLogin = !on; word = "macOS ruxsat bermadi. Sozlamalar, Umumiy, Kiriş obyektlaridan yoqiş mumkin." } }
    }
}

/// Kept with the main app's own settings, so both see the same.
@MainActor struct BarStore {
    nonisolated(unsafe) private let d: UserDefaults
    init() { d = BarControl.isHelper ? UserDefaults(suiteName: BarControl.mainID) ?? .standard : .standard }

    /// The person wants it in the menu bar.
    var wanted: Bool {
        get { d.object(forKey: "bar.wanted") as? Bool ?? true }
        nonmutating set { d.set(newValue, forKey: "bar.wanted") }
    }
    var startsAtLogin: Bool {
        get { d.bool(forKey: "bar.login") }
        nonmutating set { d.set(newValue, forKey: "bar.login") }
    }
    var askedAboutLogin: Bool {
        get { d.bool(forKey: "bar.askedLogin") }
        nonmutating set { d.set(newValue, forKey: "bar.askedLogin") }
    }
    var beside: BarModel.Beside {
        get { d.string(forKey: "bar.beside").flatMap(BarModel.Beside.init) ?? .space }
        nonmutating set { d.set(newValue.rawValue, forKey: "bar.beside") }
    }
    /// The version of the running menu bar, so that an updated app knows to start it again.
    var version: String? {
        get { d.string(forKey: "bar.version") }
        nonmutating set { d.set(newValue, forKey: "bar.version") }
    }
    /// What the daily look at worktrees last found, in bytes.
    var pile: Int64 { Int64(d.integer(forKey: "watch.pile")) }
    var history: DiskHistory {
        get {
            let flat = d.array(forKey: "disk.history") as? [Int] ?? []
            return DiskHistory(stride(from: 0, to: flat.count - 1, by: 2).map { .init(day: flat[$0], free: Int64(flat[$0 + 1])) })
        }
        nonmutating set { d.set(newValue.days.flatMap { [$0.day, Int($0.free)] }, forKey: "disk.history") }
    }
}
