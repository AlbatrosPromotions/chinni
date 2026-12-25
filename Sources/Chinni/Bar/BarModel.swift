import AppKit
import ChinniCore
import Observation
import SwiftUI

/// What the menu bar knows and does. While the panel is closed the recorder goes on writing down every second, and once in twenty seconds the icon is brought up to date.
@MainActor @Observable
final class BarModel {
    enum Page: String, CaseIterable { case disk, memory, processor, battery, network, work, awake, gadgets, settings }
    /// The thin rows under the tiles.
    enum Line: String, CaseIterable { case awake, ports, gadgets, trash }
    /// What stands next to the plate in the menu bar.
    enum Beside: String, CaseIterable { case space, load, heat, none }

    /// Something is about to be stopped, and waits for a yes.
    struct Question: Equatable {
        enum Work: Equatable { case quit(Program), end([Running.ID], memory: Int64), force(Program), kill([Running.ID], memory: Int64), sleep }
        var id: String, text: String, yes: String, work: Work
    }
    /// One line about what has just been done.
    struct Word: Equatable {
        /// Still at it, done, or did not work.
        enum Sign { case busy, done, trouble }
        var text: String, sign = Sign.done, step: Diagnosis.Step?
        /// Asked only if the person wants to go further: what was asked politely did not close.
        var harsher: Question?
    }
    /// How far back a chart goes, in seconds.
    enum Stretch: Double, CaseIterable { case minutes = 300, hour = 3600 }
    enum Speed: Equatable { case unknown, measuring(since: Date), known(SpeedTest), failed }

    private(set) var vitals: Vitals?
    private(set) var slow: Slow?
    private(set) var glance = Glance()
    /// Goes on every second while the panel is open, and the charts with it.
    private(set) var now = Date.now
    /// The past second the person is looking at, and who was at work in it. nil is the present.
    private(set) var pin: Second?
    private(set) var past: Moment?
    /// What the person was looking at when that second was chosen.
    private(set) var by = Measure.processor
    /// Who has been at work just now. Refreshed every few seconds, so that the names on the first page can be read.
    private(set) var lately: Moment?
    /// The last time the Mac did not answer, as far back as the charts go.
    private(set) var freeze: Freeze?
    var stretch = Stretch.minutes { didSet { beat() } }
    /// The arrow keys move the held second by so many columns.
    var steps = 0
    private(set) var history: DiskHistory
    /// Who added most to the disk in the last week.
    private(set) var growers: [DiskSum] = []
    private(set) var trash: Int64?
    /// How much of it Chinni itself moved there. Only that can be erased from here.
    private(set) var waiting: Int64 = 0
    private(set) var speed = Speed.unknown
    /// Disks being let go right now.
    private(set) var leaving: Set<String> = []
    private(set) var awakeUntil: Date?
    /// Set when the first full look of an opening has come in.
    private(set) var isWhole = false

    var page: Page?
    var question: Question?
    var word: Word?
    /// The plate in the panel was wiped by hand. It is dusty again the next time, unless the disk really was cleaned.
    private(set) var isWiped = false
    /// A cloth led over the plate by something other than the pointer; only the recording does that.
    var wipes: [CGPoint] = []
    /// The place the keyboard is at.
    var cursor: String?
    /// Goes up when Return or the space bar is pressed.
    private(set) var pressed = 0

    private(set) var tiles: [Page]
    private(set) var lines: [Line]
    private(set) var hidden: Set<String>
    var beside: Beside { didSet { keep { $0.beside = beside }; changed?() } }
    private(set) var startsAtLogin: Bool
    var asksAboutLogin: Bool

    /// The icon has to be drawn anew.
    @ObservationIgnored var changed: (() -> Void)?
    @ObservationIgnored let store: BarStore
    /// Where each tile and row stands, so that its page can unfold from there.
    @ObservationIgnored var frames: [String: CGRect] = [:]
    private(set) var origin: CGRect?
    /// The project whose parts are laid out when the page of projects opens.
    @ObservationIgnored private(set) var opened: String?
    /// Rows of the open page the keyboard can reach, top to bottom.
    @ObservationIgnored var rows: [String] = []
    @ObservationIgnored private let monitor = Monitor()
    @ObservationIgnored private let recorder = Recorder()
    @ObservationIgnored private let stay = StayAwake()
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var beating: Task<Void, Never>?
    @ObservationIgnored private var resting: Task<Void, Never>?
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var measuring: Task<Void, Never>?
    @ObservationIgnored private var notedAt = Date.distantPast
    @ObservationIgnored private var slowAt = Date.distantPast
    @ObservationIgnored private var closedAt = Date.distantPast
    @ObservationIgnored private var beats = 0
    #if DEBUG
    @ObservationIgnored var isPretending = false
    @ObservationIgnored private var madeUp: (seconds: [Second], moment: (Second) -> Moment)?
    #endif

    static let allTiles: [Page] = [.disk, .memory, .processor, .battery, .network, .work]

    init(store: BarStore = BarStore()) {
        self.store = store
        beside = store.beside
        history = store.history
        startsAtLogin = store.startsAtLogin
        asksAboutLogin = !store.askedAboutLogin
        tiles = Self.arrange(Self.allTiles, by: store.tiles)
        lines = Self.arrange(Line.allCases, by: store.lines)
        hidden = Set(store.hidden)
        lookForDeveloper()
    }

    /// The settings window of the main app changed something.
    func readSettings() {
        LanguageChoice.apply()
        if beside != store.beside { beside = store.beside }
        startsAtLogin = store.startsAtLogin
        asksAboutLogin = !store.askedAboutLogin
        lookForDeveloper()
    }

    /// The person's order, with anything new at the end.
    private static func arrange<T: RawRepresentable & Equatable>(_ all: [T], by names: [String]) -> [T] where T.RawValue == String {
        let known = names.compactMap { n in all.first { $0.rawValue == n } }
        return known + all.filter { !known.contains($0) }
    }

    var disk: DiskSpace? { vitals?.disk ?? glance.disk }
    var used: Double { disk.map { Double($0.used) / Double(max(1, $0.total)) } ?? 0 }
    var forecast: DiskHistory.Forecast { history.forecast(total: disk?.total ?? 0) }
    var load: Double { (isWhole ? vitals?.load.total : nil) ?? glance.load }
    var forgotten: [Listener] { Diagnosis.forgotten(vitals?.listeners ?? []) }
    /// Projects and servers mean something only to people who code; the main app decides it the same way.
    private(set) var isForDeveloper = true
    private func lookForDeveloper() {
        let now = store.showsDeveloper ?? DeveloperScanner.isUsed(in: .live)
        if isForDeveloper != now { isForDeveloper = now }
    }
    /// What this Mac has at all, shown or not.
    var knownTiles: [Page] { tiles.filter { !($0 == .battery && vitals != nil && vitals?.battery == nil) && !($0 == .work && !isForDeveloper) } }
    var knownLines: [Line] { lines.filter { !($0 == .ports && !isForDeveloper) } }
    var shownTiles: [Page] { knownTiles.filter { !hidden.contains($0.rawValue) } }
    var shownLines: [Line] { knownLines.filter { !hidden.contains("line-" + $0.rawValue) && !($0 == .trash && trash == nil) } }

    // MARK: Looking

    func rest() {
        recorder.start()
        // Nobody can feel a freeze while the screen is dark.
        let center = NSWorkspace.shared.notificationCenter
        for (name, isDark) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] {
            center.addObserver(forName: name, object: nil, queue: nil) { [recorder] _ in recorder.rest(isDark) }
        }
        resting = Task { [weak self] in
            while !Task.isCancelled {
                await self?.lookBriefly()
                try? await Task.sleep(for: .seconds(20), tolerance: .seconds(5))
            }
        }
    }

    private func lookBriefly() async {
        glance = await monitor.glance(withChip: beside == .heat)
        if let free = glance.disk?.free, -notedAt.timeIntervalSinceNow > 1800 {
            notedAt = .now
            history = store.history
            history.note(free, on: DiskHistory.day())
            store.history = history
            lookAtPlate(for: true)
            keepDiary()
        }
        lookAtPlate()
        changed?()
    }

    @ObservationIgnored private var isKeeping = false
    /// Once a day the main app is asked to write down who took the space. It reads quietly, so nobody notices.
    private func keepDiary() {
        guard !isKeeping, store.isDiaryDue else { return }
        isKeeping = true
        Task {
            await BarControl.keepDiary()
            isKeeping = false
        }
    }

    /// Dust and flowers as the main window shows them.
    private func lookAtPlate(for good: Bool = false) {
        if good, let disk { OwnPlate.shared.look(at: disk) } else { OwnPlate.shared.catchUp() }
        BarArt.shared.refresh()
    }

    func open() {
        LanguageChoice.apply()
        lookForDeveloper()
        lookAtPlate(for: true)
        cursor = nil; isWiped = false; wipes = []
        awakeUntil = stay.isHolding ? stay.until : nil
        // A click beside the panel closes it, often by mistake. Whoever comes right back finds everything as it was.
        if -closedAt.timeIntervalSinceNow > 60 { page = nil; question = nil; word = nil; pin = nil; past = nil; stretch = .minutes }
        beats = 0
        beating?.cancel()
        beating = Task { [weak self] in
            while !Task.isCancelled {
                self?.beat()
                try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(50))
            }
        }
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
            Task { [weak self] in
                let bin = await BarControl.trashSize()
                self?.trash = bin?.all; self?.waiting = bin?.ours ?? 0
            }
            Task { [weak self] in
                self?.growers = await Task.detached(priority: .utility) { FillWatch.growers(DiaryWork.keeper(in: .live).load()) }.value
            }
        }
    }

    func close() {
        watching?.cancel()
        watching = nil
        beating?.cancel()
        beating = nil
        isWhole = false
        frames = [:]
        closedAt = .now
    }

    // MARK: Looking back

    /// The last seconds, oldest first. Whoever reads them is drawn anew every second.
    /// How far back the charts of the first page go.
    static let reach = 300.0

    func seconds(_ last: Double) -> [Second] {
        let now = now
        #if DEBUG
        if let madeUp { return madeUp.seconds.filter { now.timeIntervalSince($0.at) <= last } }
        #endif
        return recorder.series(last: last)
    }
    func moment(of s: Second) -> Moment? {
        #if DEBUG
        if let madeUp { return madeUp.moment(s) }
        #endif
        return recorder.moment(of: s)
    }

    private func beat() {
        #if DEBUG
        if let madeUp { freeze = madeUp.seconds.last { $0.isFrozen }.map { Freeze(began: $0.at.addingTimeInterval(-$0.span), length: $0.span - 0.5, moment: madeUp.moment($0)) }; lately = madeUp.seconds.last.map(madeUp.moment); return }
        #endif
        now = .now
        freeze = recorder.freezes(last: stretch.rawValue).first
        if beats % 4 == 0 { lately = recorder.moment(at: now) }
        beats += 1
        // It has wandered out of the charts.
        if page == nil, let pin, now.timeIntervalSince(pin.at) > Self.reach { hold(nil) }
        // Who was at work in the last seconds may be known only a little later.
        if let pin, -pin.at.timeIntervalSinceNow < 15 { past = recorder.moment(of: pin) }
    }

    /// Stops at a second that has passed, or goes back to the present.
    func hold(_ s: Second?, by measure: Measure? = nil) {
        question = nil
        if s != nil { word = nil }
        if let measure { by = measure }
        pin = s
        past = s.flatMap(moment)
    }

    /// The app as it is now, if it is still open and may be closed from here.
    func running(_ p: Program) -> Program? {
        guard !p.isSystem, p.tool == nil, !p.bundle.isEmpty else { return nil }
        #if DEBUG
        if isPretending { return vitals?.programs.first { $0.id == p.id } }
        #endif
        guard let app = NSRunningApplication(processIdentifier: p.id.pid), !app.isTerminated, app.bundleURL?.path == p.bundle else { return nil }
        return vitals?.programs.first { $0.id == p.id } ?? p
    }

    func show(_ v: Vitals, isWhole: Bool) {
        // Room was made while the panel was open: the plate shows it.
        if self.isWhole, let old = vitals?.disk?.free, let new = v.disk?.free, new - old >= 2_000_000_000, question == nil {
            isWiped = true
            say(tr("\(Format.size(new - old)) joy böşadi"))
        }
        // The monitor sees only this moment; how fast the disk fills is known here.
        var v = v
        v.signs.forecast = history.forecast(total: v.disk?.total ?? 0)
        v.diagnosis = .of(v.signs)
        vitals = v
        self.isWhole = isWhole
        guard isWhole else { return }
        // Asked about unsaved work, the person has answered there and the app is gone after all.
        if let q = word?.harsher, case .force(let p) = q.work, !isOpen(p) {
            if question == q { question = nil; cursor = nil }
            say(BarText.freed(p.memory))
        }
        if let until = awakeUntil, until < .now { awakeUntil = nil }
        changed?()
    }

    #if DEBUG
    func pose(_ v: Vitals, slow: Slow, history: DiskHistory, trash: Int64, seconds: [Second], moment: @escaping (Second) -> Moment, growers: [DiskSum]) {
        isPretending = true
        self.history = history; self.growers = growers
        show(v, isWhole: true)
        self.slow = slow; self.trash = trash; waiting = trash / 14
        madeUp = (seconds, moment)
        now = .now
        beat()
    }
    /// Does to the made-up Mac what the answer would do to a real one.
    private func pretend(toDo work: Question.Work) {
        guard var v = vitals else { return }
        var freed: Int64 = 0
        switch work {
        case .quit(let p) where ProcessInfo.processInfo.environment["CHINNI_BAR_STUCK"] != nil: stuck(p); return
        case .quit(let p), .force(let p):
            freed = p.memory
            v.programs.removeAll { $0.id == p.id }
        case .end(let ids, let memory), .kill(let ids, let memory):
            freed = memory
            v.listeners.removeAll { ids.contains($0.process) }
        case .sleep: return
        }
        v.memory.apps -= freed
        v.signs.programs = v.programs; v.signs.listeners = v.listeners; v.signs.memory.apps -= freed
        v.diagnosis = .of(v.signs)
        Task { try? await Task.sleep(for: .milliseconds(450)); withAnimation(.snappy(duration: 0.35)) { show(v, isWhole: true) }; say(BarText.freed(freed)) }
    }
    #endif

    // MARK: Going around

    /// With `second` the page opens at that moment. A second that is held already stays held.
    func go(_ page: Page, from spot: String? = nil, at second: Second? = nil) {
        origin = frames[spot ?? page.rawValue]
        question = nil
        cursor = nil
        rows = []
        opened = nil
        word = nil
        if let second { hold(second) }
        self.page = page
    }
    func back() {
        question = nil
        cursor = nil
        page = nil
        if let pin, now.timeIntervalSince(pin.at) > Self.reach { hold(nil) }
    }

    // MARK: Asking first

    func ask(quit p: Program) {
        question = Question(id: "program-\(p.id.pid)", text: BarText.ask(p), yes: tr("Ha, yopilsin"), work: .quit(p))
    }
    func ask(stop l: [Listener], id: String? = nil) {
        guard let first = l.first else { return }
        question = Question(id: id ?? "port-\(first.id)", text: BarText.ask(l), yes: tr("Ha, töxtatilsin"), work: .end(l.map(\.process), memory: l.reduce(0) { $0 + $1.memory }))
    }
    func ask(end part: Bench.Part, of bench: Bench) {
        question = Question(id: "part-\(bench.id)-\(part.tool.rawValue)", text: BarText.ask(part, bench), yes: tr("Ha, töxtatilsin"), work: .end(part.heads, memory: part.memory))
    }
    func askSleep() {
        question = Question(id: "sleep", text: BarText.askSleep(vitals), yes: tr("Ha, uxlasin"), work: .sleep)
    }

    /// The step the sentence proposes. It asks first and then does it, without a detour.
    func take(_ step: Diagnosis.Step) {
        switch step {
        case .none, .wait: break
        case .clean: BarControl.openMain("check")
        case .history: BarControl.openMain("history")
        case .close(let p): ask(quit: p)
        case .stop(let l): ask(stop: l, id: "forgotten")
        case .look(let b): go(.work); opened = b.id
        }
    }

    /// The word under it stays until this is answered.
    func ask(_ harsher: Question) {
        fading?.cancel()
        question = harsher
    }

    func answer(_ yes: Bool) {
        guard let q = question else { return }
        question = nil
        cursor = nil
        if q == word?.harsher { word = nil }
        guard yes else { return }
        #if DEBUG
        if isPretending { pretend(toDo: q.work); return }
        #endif
        Task {
            switch q.work {
            case .quit(let p): await quit(p)
            case .end(let ids, let memory): await end(ids, memory)
            case .force(let p): await force(p)
            case .kill(let ids, let memory): await force(ids, memory)
            case .sleep: await Task.detached { StayAwake.sleepNow() }.value
            }
        }
    }

    // MARK: Doing

    func say(_ text: String, _ sign: Word.Sign = .done, step: Diagnosis.Step? = nil, harsher: Question? = nil) {
        word = Word(text: text, sign: sign, step: step, harsher: harsher)
        fading?.cancel()
        // What did not work, or asks for something, takes longer to read. What is under way is followed by its end.
        fading = Task { try? await Task.sleep(for: .seconds(sign != .done ? 30 : step == nil ? 8 : 12)); if !Task.isCancelled { word = nil } }
    }

    /// The person wiped the dust off with the pointer. The disk itself is as full as before, so that is offered next.
    func plateIsClean() {
        guard !isWiped else { return }
        isWiped = true
        if question == nil { say(tr("Lagan yaltiradi. Endi diskni ham tozalaymizmi?"), step: .clean) }
    }

    private func quit(_ p: Program) async {
        let name = BarText.name(p)
        // An app is asked the way ⌘Q asks it, so it can still offer to save. If that is refused, nothing harsher follows.
        guard let app = NSRunningApplication(processIdentifier: p.id.pid), app.bundleURL?.path == p.bundle, app.terminate() else {
            say(tr("macOS buni töxtatişga ruxsat bermadi"), .trouble)
            return
        }
        say(tr("\(name) yopilyapti"), .busy)
        for _ in 0..<20 where !app.isTerminated { try? await Task.sleep(for: .milliseconds(250)) }
        app.isTerminated ? say(BarText.freed(p.memory)) : stuck(p)
    }
    private func stuck(_ p: Program) {
        say(tr("\(BarText.name(p)) hali oçiq. Balki saqlaş haqida sörayotgandir."), .trouble,
            harsher: Question(id: "force", text: BarText.askForce(p), yes: tr("Ha, majburan yopilsin"), work: .force(p)))
    }
    private func isOpen(_ p: Program) -> Bool {
        #if DEBUG
        if isPretending { return vitals?.programs.contains { $0.id == p.id } ?? false }
        #endif
        guard let app = NSRunningApplication(processIdentifier: p.id.pid) else { return false }
        return !app.isTerminated && app.bundleURL?.path == p.bundle
    }

    /// Only after a second yes, which says what may be lost.
    private func force(_ p: Program) async {
        guard isOpen(p), let app = NSRunningApplication(processIdentifier: p.id.pid) else { say(BarText.freed(p.memory)); return }
        guard app.forceTerminate() else { say(tr("macOS buni töxtatişga ruxsat bermadi"), .trouble); return }
        say(tr("\(BarText.name(p)) yopilyapti"), .busy)
        for _ in 0..<20 where !app.isTerminated { try? await Task.sleep(for: .milliseconds(250)) }
        app.isTerminated ? say(BarText.freed(p.memory)) : say(tr("\(BarText.name(p)) majburan ham yopilmadi. Macʼni qayta yoqiş yordam beradi."), .trouble)
    }
    private func force(_ ids: [Running.ID], _ memory: Int64) async {
        await Task.detached { Stopper.force(ids) }.value
        try? await Task.sleep(for: .milliseconds(500))
        await Task.detached { Stopper.left(ids).isEmpty }.value ? say(BarText.freed(memory)) : say(tr("macOS buni töxtatişga ruxsat bermadi"), .trouble)
    }

    private func end(_ ids: [Running.ID], _ memory: Int64) async {
        let answers = await Task.detached { Stopper.ask(ids) }.value
        guard answers.contains(where: { $0 == .asked || $0 == .rested }) else {
            say(answers.allSatisfy { $0 == .gone } ? tr("Allaqaçon yopilgan ekan") : tr("macOS buni töxtatişga ruxsat bermadi"), .trouble)
            return
        }
        say(tr("Töxtatilyapti"), .busy)
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(250))
            if await Task.detached(operation: { Stopper.left(ids).isEmpty }).value {
                say(answers.contains(.rested) ? tr("\(BarText.freed(memory)). Mac qayta yonganda özi yana yonadi.") : BarText.freed(memory))
                return
            }
        }
        // A database that is cut off may lose what it was writing, so that is not offered.
        let bases = Set((vitals?.listeners ?? []).filter { $0.tool == .database }.map(\.process) + (vitals?.benches ?? []).flatMap(\.tools).filter { $0.tool == .database }.flatMap(\.heads))
        say(tr("Töxtaşi söraldi, hali tugamadi"), .trouble,
            harsher: ids.contains(where: bases.contains) ? nil : Question(id: "force", text: tr("Majburan töxtatilsinmi? Tugamagan işi yöqoladi."), yes: tr("Ha, majburan töxtatilsin"), work: .kill(ids, memory: memory)))
    }

    func eject(_ g: Gadget) {
        guard let volume = g.volume, leaving.insert(g.id).inserted else { return }
        // A big disk writes down for many seconds what it still holds. The panel goes on meanwhile.
        Task {
            defer { leaving.remove(g.id) }
            do {
                #if DEBUG
                if isPretending { try await Task.sleep(for: .seconds(3)); slow?.gadgets.removeAll { $0.id == g.id } } else { try await Self.letGo(volume) }
                #else
                try await Self.letGo(volume)
                #endif
                say(tr("\(g.name) uzildi, endi sugursangiz böladi"))
            } catch {
                let who = ((error as NSError).userInfo[NSFileManagerUnmountDissentingProcessIdentifierErrorKey] as? NSNumber).flatMap { NSRunningApplication(processIdentifier: $0.int32Value)?.localizedName }
                say(who.map { tr("\(g.name) band. Undagi faylni \($0) oçib turibdi.") } ?? tr("\(g.name) band. Undagi oçiq fayllarni yoping."), .trouble)
            }
            #if DEBUG
            if isPretending { return }
            #endif
            slow = await monitor.slow()
        }
    }
    /// All the volumes of the disk, and then the disk itself.
    nonisolated static func letGo(_ volume: URL) async throws { try await FileManager.default.unmountVolume(at: volume, options: [.allPartitionsAndEjectDisk, .withoutUI]) }

    func measureSpeed() {
        if case .measuring = speed { return }
        let before = speed
        speed = .measuring(since: .now)
        measuring = Task {
            var found: SpeedTest?
            #if DEBUG
            if isPretending { try? await Task.sleep(for: .seconds(6)); found = SpeedTest(down: 214e6, up: 96e6, delay: 28) } else { found = await SpeedTest.run() }
            #else
            found = await SpeedTest.run()
            #endif
            // Stopped by hand: what was known before still holds.
            speed = Task.isCancelled ? before == .failed ? .unknown : before : found.map(Speed.known) ?? .failed
        }
    }
    func stopMeasuring() { measuring?.cancel() }
    var isMeasuring: Bool { if case .measuring = speed { true } else { false } }

    /// `hours` nil means until told otherwise.
    func stayAwake(_ hours: Double?) {
        stay.hold(hours.map { $0 * 3600 }, reason: "Çinni")
        awakeUntil = stay.until
    }
    func letSleep() {
        stay.release()
        awakeUntil = nil
    }

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        say(tr("Nusxa olindi: \(text)"))
    }

    func setLogin(_ on: Bool) {
        startsAtLogin = on
        asksAboutLogin = false
        store.askedAboutLogin = true
        store.startsAtLogin = on
        Task {
            defer { BarControl.tellChanged() }
            guard await !BarControl.setLogin(on) else { return }
            startsAtLogin = !on
            store.startsAtLogin = !on
            say(tr("macOS ruxsat bermadi. Tizim sozlamalarida Kiriş obyektlariga qarang."), .trouble)
        }
    }

    // MARK: Arranging

    private func keep(_ write: (BarStore) -> Void) {
        #if DEBUG
        if isPretending { return }
        #endif
        write(store)
    }

    /// Puts one where the other stands.
    func move(_ p: Page, before q: Page) {
        guard let from = tiles.firstIndex(of: p), let to = tiles.firstIndex(of: q) else { return }
        tiles.insert(tiles.remove(at: from), at: to)
        keep { $0.tiles = tiles.map(\.rawValue) }
    }
    func move(_ l: Line, before q: Line) {
        guard let from = lines.firstIndex(of: l), let to = lines.firstIndex(of: q) else { return }
        lines.insert(lines.remove(at: from), at: to)
        keep { $0.lines = lines.map(\.rawValue) }
    }
    func setShown(_ id: String, _ on: Bool) {
        if on { hidden.remove(id) } else { hidden.insert(id) }
        keep { $0.hidden = hidden.sorted() }
    }

    // MARK: Keys

    enum Key { case up, down, left, right, enter, space }

    /// Everything on the first page in the order the keyboard walks through it.
    private var spots: [String] { shownTiles.map(\.rawValue) + shownLines.map { "line-" + $0.rawValue } }

    func key(_ k: Key) {
        if question != nil {
            switch k {
            case .left, .right, .up, .down: cursor = cursor == "yes" ? "no" : "yes"
            case .enter, .space: if cursor == "yes" || cursor == "no" { answer(cursor == "yes") } else { cursor = "no" }
            }
            return
        }
        if cursor == "chart", k == .left || k == .right { steps += k == .right ? 1 : -1; return }
        let all = page == nil ? spots : rows, tileCount = page == nil ? shownTiles.count : 0
        guard let at = cursor.flatMap({ all.firstIndex(of: $0) }) else {
            if k == .left, page != nil { back() } else { cursor = all.first }
            return
        }
        switch k {
        case .left where page != nil: back()
        case .left: if at < tileCount, at % 2 == 1 { cursor = all[at - 1] }
        case .right: if at + 1 < tileCount, at % 2 == 0 { cursor = all[at + 1] }
        case .up: if at >= tileCount + 1 || tileCount == 0 { cursor = all[max(0, at - 1)] } else if at >= 2 { cursor = all[at - 2] }
        case .down: cursor = at + 2 < tileCount ? all[at + 2] : at < tileCount ? all[min(all.count - 1, tileCount)] : all[min(all.count - 1, at + 1)]
        case .enter, .space: isDeed = k == .space; pressed += 1
        }
    }
    /// Space takes the action beside the spot, Return opens the spot.
    @ObservationIgnored private(set) var isDeed = false
}

extension DiskSpace {
    /// So little that macOS itself begins to suffer.
    var isTight: Bool { free < max(5_000_000_000, total / 50) }
}

/// Kept with the main app's own settings, so both see the same.
@MainActor struct BarStore {
    nonisolated(unsafe) private let d: UserDefaults
    nonisolated init() { d = BarControl.isHelper ? UserDefaults(suiteName: BarControl.mainID) ?? .standard : .standard }

    /// The person wants it in the menu bar.
    var wanted: Bool {
        get { d.object(forKey: "bar.wanted") as? Bool ?? true }
        nonmutating set { d.set(newValue, forKey: "bar.wanted") }
    }
    var startsAtLogin: Bool {
        get { d.bool(forKey: "bar.login") }
        nonmutating set { d.set(newValue, forKey: "bar.login") }
    }
    /// Where the app stood when it was registered for that.
    nonisolated static let place = "bar.place"
    var place: String? {
        get { d.string(forKey: Self.place) }
        nonmutating set { d.set(newValue, forKey: Self.place) }
    }
    var askedAboutLogin: Bool {
        get { d.bool(forKey: "bar.askedLogin") }
        nonmutating set { d.set(newValue, forKey: "bar.askedLogin") }
    }
    var beside: BarModel.Beside {
        get { d.string(forKey: "bar.beside").flatMap(BarModel.Beside.init) ?? .space }
        nonmutating set { d.set(newValue.rawValue, forKey: "bar.beside") }
    }
    var tiles: [String] {
        get { d.stringArray(forKey: "bar.tiles") ?? [] }
        nonmutating set { d.set(newValue, forKey: "bar.tiles") }
    }
    var lines: [String] {
        get { d.stringArray(forKey: "bar.lines") ?? [] }
        nonmutating set { d.set(newValue, forKey: "bar.lines") }
    }
    /// Set in the main app; nil leaves it to what is on this Mac.
    var showsDeveloper: Bool? { d.object(forKey: AppModel.developerKey) as? Bool }
    var hidden: [String] {
        get { d.stringArray(forKey: "bar.hidden") ?? [] }
        nonmutating set { d.set(newValue, forKey: "bar.hidden") }
    }
    /// `BarControl.stamp` of the running menu bar, so that an updated or moved app knows to start it again.
    var version: String? {
        get { d.string(forKey: "bar.version") }
        nonmutating set { d.set(newValue, forKey: "bar.version") }
    }
    var isDiaryDue: Bool { DiaryWork.isDue(d) }
    /// What the daily look at worktrees last found, in bytes.
    var pile: Int64 { Int64(d.integer(forKey: "watch.pile")) }
    nonisolated var history: DiskHistory {
        get {
            let flat = d.array(forKey: "disk.history") as? [Int] ?? []
            return DiskHistory(stride(from: 0, to: flat.count - 1, by: 2).map { .init(day: flat[$0], free: Int64(flat[$0 + 1])) })
        }
        nonmutating set { d.set(newValue.days.flatMap { [$0.day, Int($0.free)] }, forKey: "disk.history") }
    }
}
