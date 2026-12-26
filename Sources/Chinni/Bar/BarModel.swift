import AppKit
import ChinniCore
import Observation
import SwiftUI
import Synchronization

/// What the menu bar knows and does. While the panel is closed the recorder goes on writing down every second, and once in twenty seconds the icon is brought up to date.
@MainActor @Observable
final class BarModel {
    /// nil is the cube of the whole Mac.
    enum Page: String, CaseIterable {
        case processor, memory, network, disk, battery, projects, settings
        /// The four that stand at the sides of the cube. The disk is always the pillar in front.
        static let sides: [Page] = [.processor, .memory, .network, .battery]
    }
    /// What stands next to the icon in the menu bar.
    enum Beside: String, CaseIterable { case space, load, heat, none }

    /// Something is about to be stopped, and waits for a yes.
    struct Question: Equatable {
        enum Work: Equatable { case end([Running.ID], name: String), force(Program), kill([Running.ID]), sleep, rejoin }
        var title: String, line = "", yes: String, work: Work
    }
    /// What has just been done, in the place of the sentence.
    struct Note {
        /// Still at it, done, or did not work.
        enum Sign { case busy, done, trouble }
        var title: String, line = "", sign = Sign.done, deeds: [BarDeed] = []
    }
    /// How far back the line of time goes, in seconds.
    enum Stretch: Double, CaseIterable { case minutes = 300, hour = 3600, week = 604_800 }
    enum Speed: Equatable { case unknown, measuring(SpeedTest.Run), known(SpeedTest), failed }
    enum Outside: Equatable { case unknown, asking, known(String), failed }

    private(set) var vitals: Vitals?
    private(set) var slow: Slow?
    private(set) var glance = Glance()
    /// Goes on every second while the panel is open, and the line of time with it.
    private(set) var now = Date.now
    /// The past second the person is looking at. nil is the present.
    private(set) var pin: Second?
    /// The one under the pointer.
    private(set) var peek: Second?
    /// Who was at work in the one of the two that is shown.
    private(set) var past: Moment?
    /// Who has been at work just now. Refreshed every few seconds, so that the names can be read.
    private(set) var lately: Moment?
    /// The last time the Mac did not answer, as far back as the short line goes.
    private(set) var freeze: Freeze?
    @ObservationIgnored private var seenFreeze = Date.distantPast
    var stretch = Stretch.minutes { didSet { if stretch != oldValue { peek = nil; if pin.map({ now.timeIntervalSince($0.at) > stretch.rawValue }) == true { hold(nil) } } } }
    private(set) var history: DiskHistory
    /// The free space of the last eight days, and the day under the pointer.
    var week: [DiskHistory.Day] { let from = DiskHistory.day() - 7; return history.days.filter { $0.day >= from } }
    var day: Int?
    /// Project copies nobody needs, as the daily look found them.
    var pile: Int64 {
        #if DEBUG
        if isPretending { return 6_100_000_000 }
        #endif
        return store.pile
    }
    /// Who added most to the disk in the last week.
    private(set) var growers: [DiskSum] = []
    private(set) var trash: Int64?
    /// How much of it Chinni itself moved there. Only that can be erased from here.
    private(set) var waiting: Int64 = 0
    /// What the main window last found that can go.
    private(set) var junk: JunkNote?
    private(set) var speed = Speed.unknown
    /// Bits a second in the direction being measured, twice a second.
    private(set) var live = 0.0
    private(set) var outside = Outside.unknown
    @ObservationIgnored private var outsideOf = ""
    private(set) var isJoining = false
    /// Disks being let go right now.
    private(set) var leaving: Set<String> = []
    private(set) var awakeUntil: Date?
    /// Set when the first full look of an opening has come in.
    private(set) var isWhole = false
    /// The one thing worth saying now.
    private(set) var headline = Matter.fine
    @ObservationIgnored private var nextKind: Int?
    /// Open apps nobody uses, and servers nobody is connected to.
    private(set) var idle: [Idler] = []
    /// Those the person wants to keep.
    private(set) var kept: Set<Running.ID> = []
    /// Shown as closed for a moment after they were.
    private(set) var closed: [Idler]?

    private(set) var page: Page?
    /// The page as a line of time with everybody at work, instead of its cube.
    private(set) var isAll = false
    /// Which piece the new cube grows out of.
    private(set) var from: InsideFacts.Spot?
    var question: Question?
    private(set) var note: Note?
    /// The button of the disk page works on the Trash.
    var picksTrash = false
    /// The piece under the pointer.
    var over: InsideFacts.Spot?
    /// The row under the pointer.
    var chosen: String?
    private(set) var copied: String?
    /// Projects whose parts are laid out.
    var opened: Set<String> = []

    /// The place the keyboard is at.
    var cursor: String?
    /// Goes up when Return or the space bar is pressed.
    private(set) var pressed = 0
    /// Every place the keyboard can reach, and where it is in the panel.
    @ObservationIgnored var places: [String: CGRect] = [:]

    /// Upper left, lower left, upper right, lower right.
    private(set) var sides: [Page]
    var beside: Beside { didSet { keep { $0.beside = beside }; changed?() } }
    private(set) var startsAtLogin: Bool
    var asksAboutLogin: Bool

    /// The icon has to be drawn anew.
    @ObservationIgnored var changed: (() -> Void)?
    @ObservationIgnored let store: BarStore
    @ObservationIgnored private let monitor = Monitor()
    @ObservationIgnored private let recorder = Recorder()
    @ObservationIgnored private let stay = StayAwake()
    @ObservationIgnored private let front = LastFront()
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var beating: Task<Void, Never>?
    @ObservationIgnored private var resting: Task<Void, Never>?
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored private var measuring: Task<Void, Never>?
    @ObservationIgnored private var notedAt = Date.distantPast
    @ObservationIgnored private var slowAt = Date.distantPast
    @ObservationIgnored private var closedAt = Date.distantPast
    @ObservationIgnored private var beats = 0
    @ObservationIgnored private var looks = 0
    @ObservationIgnored private var isOpen = false
    /// Asked to close, and still open when last looked at.
    @ObservationIgnored private var refused: Program?
    #if DEBUG
    @ObservationIgnored var isPretending = false
    @ObservationIgnored private var madeUp: (seconds: [Second], moment: (Second) -> Moment)?
    #endif

    init(store: BarStore = BarStore()) {
        self.store = store
        beside = store.beside
        history = store.history
        startsAtLogin = store.startsAtLogin
        asksAboutLogin = !store.askedAboutLogin
        sides = Self.arrange(store.sides)
        junk = store.junk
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

    private static func arrange(_ names: [String]) -> [Page] {
        let known = names.compactMap(Page.init).filter(Page.sides.contains)
        return Set(known).count == 4 && known.count == 4 ? known : Page.sides
    }
    func swap(_ a: Page, _ b: Page) {
        guard let i = sides.firstIndex(of: a), let j = sides.firstIndex(of: b) else { return }
        sides.swapAt(i, j)
        keep { $0.sides = sides.map(\.rawValue) }
    }

    var disk: DiskSpace? { vitals?.disk ?? glance.disk }
    var used: Double { disk.map { Double($0.used) / Double(max(1, $0.total)) } ?? 0 }
    var forecast: DiskHistory.Forecast { history.forecast(total: disk?.total ?? 0) }
    var load: Double { (isWhole ? vitals?.load.total : nil) ?? glance.load }
    var forgotten: [Listener] { Diagnosis.forgotten(vitals?.listeners ?? []) }
    var gadgets: [Gadget] { slow?.gadgets ?? [] }
    /// Projects and servers mean something only to people who code; the main app decides it the same way.
    private(set) var isForDeveloper = true
    private func lookForDeveloper() {
        let chosen = store.showsDeveloper
        Task { [weak self] in
            // Forty files are asked for, and a busy disk answers when it likes.
            let now = if let chosen { chosen } else { await Task.detached(priority: .userInitiated) { DeveloperScanner.isUsed(in: .live) }.value }
            if let self, isForDeveloper != now { isForDeveloper = now }
        }
    }
    /// The icon comes apart when there is something to say.
    var hasTrouble: Bool {
        if isOpen, isWhole { return headline.isTrouble }
        var s = Diagnosis.Signs()
        s.disk = glance.disk
        s.forecast = forecast
        return Matter.of(s, freeze: unseen).isTrouble
    }
    private var unseen: Freeze? { freeze.flatMap { $0.began > seenFreeze && -$0.began.timeIntervalSinceNow < Stretch.minutes.rawValue ? $0 : nil } }

    // MARK: Looking

    func rest() {
        recorder.start()
        front.start()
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
        if !isOpen { freeze = recorder.freezes(last: Stretch.minutes.rawValue).first }
        if let free = glance.disk?.free, -notedAt.timeIntervalSinceNow > 1800 {
            notedAt = .now
            history = store.history
            history.note(free, on: DiskHistory.day())
            store.history = history
            keepDiary()
        }
        changed?()
    }

    @ObservationIgnored private var isKeeping = false
    @ObservationIgnored private var keptAt = Date.distantPast
    /// Once a day the main app is asked to write down who took the space. It reads quietly, so nobody notices.
    /// On a busy Mac a reading can run out of its quarter of an hour: the next one waits, or it would work all day long.
    private func keepDiary() {
        guard !isKeeping, -keptAt.timeIntervalSinceNow > 6 * 3600, store.isDiaryDue else { return }
        (isKeeping, keptAt) = (true, .now)
        Task {
            await BarControl.keepDiary()
            isKeeping = false
        }
    }

    func open() {
        LanguageChoice.apply()
        lookForDeveloper()
        isOpen = true
        junk = store.junk
        cursor = nil; peek = nil; over = nil; chosen = nil
        awakeUntil = stay.isHolding ? stay.until : nil
        // A click beside the panel closes it, often by mistake. Whoever comes right back finds everything as it was.
        if -closedAt.timeIntervalSinceNow > 60 { page = nil; isAll = false; from = nil; question = nil; note = nil; pin = nil; past = nil; stretch = .minutes; kept = []; closed = nil; picksTrash = false; idle = [] }
        beats = 0
        nextKind = nil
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
                let v = await monitor.look(), open = self?.front.open ?? [], before = self?.idle ?? []
                let idle = await Task.detached(priority: .userInitiated) { Self.idle(v, open, before) }.value
                guard !Task.isCancelled else { return }
                self?.show(v, idle: idle, isWhole: true)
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
        if page == .network { lookOutside() }
    }

    nonisolated private static func idle(_ v: Vitals, _ open: [LastFront.App], _ before: [Idler]) -> [Idler] {
        let seen = Dictionary(open.lazy.filter { !$0.waits }.map { ($0.pid, $0.seen) }, uniquingKeysWith: { $1 }), all = Idle.find(v, .init(seen: seen), after: before)
        guard !all.isEmpty else { return [] }
        // Asking about sound and unsaved work costs a little, so only when somebody is left to ask about.
        let sounding = Idle.sounding()
        return all.filter { i in
            guard case .app(let p) = i else { return true }
            return !sounding.contains(p.id.pid) && !Idle.isUnsaved(p.id.pid)
        }
    }

    func close() {
        watching?.cancel()
        watching = nil
        beating?.cancel()
        beating = nil
        isWhole = false
        isOpen = false
        places = [:]
        closedAt = .now
    }

    // MARK: Looking back

    /// The last seconds, oldest first. Whoever reads them is drawn anew every second.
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
        if let madeUp {
            freeze = madeUp.seconds.last { $0.isFrozen }.map { Freeze(began: $0.at.addingTimeInterval(-$0.span), length: $0.span - 0.5, moment: madeUp.moment($0)) }
            lately = madeUp.seconds.last.map(madeUp.moment)
            return
        }
        #endif
        now = .now
        freeze = recorder.freezes(last: Stretch.minutes.rawValue).first
        // A row does not run away from under the pointer.
        if beats % 3 == 0, chosen == nil { lately = recorder.moment(at: now) }
        beats += 1
        // It has wandered off the line.
        if let pin, now.timeIntervalSince(pin.at) > stretch.rawValue { hold(nil) }
        // Who was at work in the last seconds may be known only a little later.
        if let s = pin ?? peek, -s.at.timeIntervalSinceNow < 15 { past = recorder.moment(of: s) }
    }

    /// Stops at a second that has passed, or goes back to the present.
    func hold(_ s: Second?) {
        question = nil
        if s != nil { drop() }
        pin = s
        peek = nil
        past = s.flatMap(moment)
        // Whoever looks at the past has seen what happened there.
        if s != nil, let freeze { seenFreeze = max(seenFreeze, freeze.began) }
    }
    /// The pointer is over that second. One that is held stays.
    func point(_ s: Second?) {
        guard peek != s else { return }
        peek = s
        if pin == nil { past = s.flatMap(moment) }
    }

    /// The app as it is now, if it is still open and may be closed from here.
    func running(_ p: Program) -> Program? {
        guard p.canClose else { return nil }
        #if DEBUG
        if isPretending { return vitals?.programs.first { $0.id == p.id } }
        #endif
        guard let app = NSRunningApplication(processIdentifier: p.id.pid), !app.isTerminated, app.bundleURL?.path == p.bundle else { return nil }
        return vitals?.programs.first { $0.id == p.id } ?? p
    }

    func show(_ v: Vitals, idle found: [Idler] = [], isWhole: Bool) {
        // Room was made while the panel was open.
        if self.isWhole, let old = vitals?.disk?.free, let new = v.disk?.free, new - old >= 2_000_000_000, question == nil, note == nil {
            say(tr("\(Format.size(new - old)) böşadi"), tr("Disk"))
        }
        // The monitor sees only this moment; how fast the disk fills is known here.
        var v = v
        v.signs.forecast = history.forecast(total: v.disk?.total ?? 0)
        v.diagnosis = .of(v.signs)
        vitals = v
        self.isWhole = isWhole
        looks += 1
        guard isWhole else { return }
        if idle != found { idle = found }
        kept.formIntersection(found.map(\.id))
        settle()
        // Asked about unsaved work, the person has answered there and the app is gone after all.
        if let p = refused, !isStillOpen(p) {
            refused = nil
            if case .force = question?.work { question = nil; cursor = nil }
            say(tr("\(BarText.name(p)) yopildi"), deeds: [reopen([p])])
        }
        if let until = awakeUntil, until < .now { awakeUntil = nil }
        if page == .network { lookOutside() }
        changed?()
    }

    /// One busy second does not change the sentence: another kind of trouble has to be there twice.
    private func settle(atOnce: Bool = false) {
        guard let v = vitals else { return }
        let next = Matter.of(v.signs, freeze: unseen, idle: idle, gadgets: gadgets)
        if atOnce || next.kind == headline.kind || nextKind == next.kind || nextKind == nil {
            if headline != next { headline = next }
            nextKind = next.kind
        } else { nextKind = next.kind }
    }

    #if DEBUG
    func pose(_ v: Vitals, slow: Slow, history: DiskHistory, trash: Int64, junk: JunkNote?, idle: [Idler], seconds: [Second], moment: @escaping (Second) -> Moment, growers: [DiskSum]) {
        isPretending = true
        isOpen = true
        self.history = history; self.growers = growers
        self.slow = slow; self.trash = trash; self.junk = junk; waiting = trash / 2
        madeUp = (seconds, moment)
        now = .now
        beat()
        show(v, idle: idle, isWhole: true)
    }
    /// Does to the made-up Mac what would be done to a real one.
    private func pretend(without ids: [Running.ID]) {
        guard var v = vitals else { return }
        v.memory.apps -= v.programs.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.memory } + v.listeners.filter { ids.contains($0.process) }.reduce(0) { $0 + $1.memory }
            + idle.filter { ids.contains($0.id) }.reduce(0) { $0 + $1.memory }
        let busiest = v.programs.max { $0.cpu < $1.cpu }
        if let busiest, ids.contains(busiest.id), v.load.total > 0.6 { v.load = ProcessorLoad(user: 0.12, system: 0.04, cores: v.load.cores.map { $0 * 0.2 }) }
        v.programs.removeAll { ids.contains($0.id) }
        v.listeners.removeAll { ids.contains($0.process) }
        v.wakers.removeAll { w in ids.contains { $0.pid == w.pid } }
        v.signs.programs = v.programs; v.signs.listeners = v.listeners; v.signs.memory = v.memory; v.signs.load = v.load.total
        show(v, idle: idle.filter { !ids.contains($0.id) }, isWhole: true)
    }
    #endif

    // MARK: Going around

    /// With `second` the page opens at that moment.
    func go(_ page: Page?, all: Bool? = nil, at second: Second? = nil) {
        from = self.page != nil || page == nil ? nil : page == .disk ? .tank : page.flatMap(sides.firstIndex).map { .part(Self.seats[$0]) }
        question = nil
        drop()
        cursor = nil; over = nil; chosen = nil; peek = nil; pin = nil; past = nil
        picksTrash = false
        if page != .disk, stretch == .week { stretch = .minutes }
        isAll = all ?? (page == .processor || page == .projects)
        self.page = page
        if let second { hold(second) }
        if page == .network { lookOutside() }
    }
    /// Which quarter of the cube each side is: `BarBody` counts them lower left, lower right, upper left, upper right.
    static let seats = [2, 0, 3, 1]

    /// One step back: from a held second to the present, from everything to the cube, from there to the cube of the Mac. False when there is nowhere left.
    func back() -> Bool {
        if question != nil { question = nil; cursor = nil } else if pin != nil { hold(nil) } else if page == .projects { go(.processor) } else if isAll, page != .processor { go(page, all: false) } else if page != nil { go(nil) } else { return false }
        return true
    }
    var backTitle: String { page == .projects ? BarText.title(.processor) : isAll && page != .processor ? page.map(BarText.title) ?? "" : tr("Kub") }

    // MARK: Asking first

    func ask(stop l: [Listener]) {
        guard let first = l.first else { return }
        ask(BarText.ask(l), yes: tr("Töxtatiş"), .end(l.map(\.process), name: l.count == 1 ? BarText.name(.server(first)) : ""))
    }
    func ask(end part: Bench.Part, of bench: Bench) { ask(BarText.ask(part, bench), yes: tr("Töxtatiş"), .end(part.heads, name: BarText.name(part))) }
    func askSleep() { ask(BarText.askSleep(vitals), yes: tr("Uxlatiş"), .sleep) }
    /// The question itself is the sentence, and what it would cost is the line under it.
    private func ask(_ text: String, yes: String, _ work: Question.Work) {
        let (title, line) = BarText.split(text)
        cursor = nil
        question = Question(title: title, line: line, yes: yes, work: work)
    }

    func answer(_ yes: Bool) {
        guard let q = question else { return }
        question = nil
        cursor = nil
        guard yes else { return }
        drop()
        Task {
            switch q.work {
            case .end(let ids, let name): await end(ids, name)
            case .force(let p): await force(p)
            case .kill(let ids): await force(ids)
            case .rejoin: await rejoin()
            case .sleep:
                #if DEBUG
                if isPretending { return }
                #endif
                await Task.detached { StayAwake.sleepNow() }.value
            }
        }
    }

    // MARK: Doing

    func say(_ title: String, _ line: String = "", _ sign: Note.Sign = .done, deeds: [BarDeed] = [], for seconds: Double = 9) {
        note = Note(title: title, line: line, sign: sign, deeds: deeds)
        fading?.cancel()
        // What is under way is followed by its end.
        fading = Task { try? await Task.sleep(for: .seconds(sign == .busy ? 40 : sign == .trouble ? 20 : seconds)); if !Task.isCancelled { drop() } }
    }
    func drop() {
        fading?.cancel()
        if note != nil { note = nil }
        if closed != nil { closed = nil }
    }

    /// Waits until the Mac was looked at anew, twice: the first look may have begun before.
    private func lookAgain() async {
        #if DEBUG
        if isPretending { return }
        #endif
        let n = looks
        for _ in 0..<40 where looks < n + 2 { try? await Task.sleep(for: .milliseconds(200)) }
    }

    /// An app is asked the way ⌘Q asks it, so it can still offer to save. If that is refused, nothing harsher follows by itself.
    private func send(away p: Program) -> NSRunningApplication? {
        guard let app = NSRunningApplication(processIdentifier: p.id.pid), app.bundleURL?.path == p.bundle, app.terminate() else { return nil }
        return app
    }

    func quit(_ p: Program) {
        guard p.canClose else { return }
        let name = BarText.name(p), load = load, memory = vitals?.memory.used ?? 0
        hold(nil)
        say(tr("\(name) yopilyapti"), "", .busy)
        Task {
            #if DEBUG
            if isPretending {
                try? await Task.sleep(for: .milliseconds(500))
                if ProcessInfo.processInfo.environment["CHINNI_BAR_STUCK"] != nil { stuck(p); return }
                pretend(without: [p.id])
                tell(p, load: load, memory: memory)
                return
            }
            #endif
            guard let app = send(away: p) else { say(tr("\(name) yopilmadi"), tr("macOS ruxsat bermadi"), .trouble); return }
            for _ in 0..<20 where !app.isTerminated { try? await Task.sleep(for: .milliseconds(250)) }
            guard app.isTerminated else { stuck(p); return }
            say(tr("\(name) yopildi"), deeds: [reopen([p])], for: 14)
            await lookAgain()
            if note?.title == tr("\(name) yopildi") { tell(p, load: load, memory: memory) }
        }
    }
    /// What closing it really changed, measured and never guessed.
    private func tell(_ p: Program, load: Double, memory: Int64) {
        settle(atOnce: true)
        let freed = memory - (vitals?.memory.used ?? memory)
        let line = load - self.load > 0.15 ? tr("Protsessor \(BarText.percent(load)) dan \(BarText.percent(self.load)) ga tuşdi") : freed > 50_000_000 ? tr("\(Format.memory(freed)) xotira böşadi") : ""
        say(tr("\(BarText.name(p)) yopildi"), line, deeds: [reopen([p])], for: 14)
    }
    private func stuck(_ p: Program) {
        refused = p
        say(tr("\(BarText.name(p)) yopilmadi"), tr("Saqlaşni sörayotgandir"), .trouble, deeds: [BarDeed(tr("Majburan yopiş…")) { [weak self] in
            self?.cursor = nil
            self?.question = Question(title: tr("Majburan yopilsinmi?"), line: tr("Saqlanmagan iş yöqoladi"), yes: tr("Yopiş"), work: .force(p))
        }])
    }
    private func isStillOpen(_ p: Program) -> Bool {
        #if DEBUG
        if isPretending { return vitals?.programs.contains { $0.id == p.id } ?? false }
        #endif
        guard let app = NSRunningApplication(processIdentifier: p.id.pid) else { return false }
        return !app.isTerminated && app.bundleURL?.path == p.bundle
    }

    /// Only after a second yes, which says what may be lost.
    private func force(_ p: Program) async {
        let name = BarText.name(p)
        refused = nil
        #if DEBUG
        if isPretending { pretend(without: [p.id]); say(tr("\(name) yopildi"), deeds: [reopen([p])]); return }
        #endif
        if isStillOpen(p), let app = NSRunningApplication(processIdentifier: p.id.pid) {
            guard app.forceTerminate() else { say(tr("\(name) yopilmadi"), tr("macOS ruxsat bermadi"), .trouble); return }
            say(tr("\(name) yopilyapti"), "", .busy)
            for _ in 0..<20 where !app.isTerminated { try? await Task.sleep(for: .milliseconds(250)) }
            guard app.isTerminated else { say(tr("\(name) yopilmadi"), tr("Macʼni qayta yoqiş yordam beradi"), .trouble); return }
        }
        say(tr("\(name) yopildi"), deeds: [reopen([p])])
    }
    private func force(_ ids: [Running.ID]) async {
        await Task.detached { Stopper.force(ids) }.value
        try? await Task.sleep(for: .milliseconds(500))
        await Task.detached { Stopper.left(ids).isEmpty }.value ? say(tr("Töxtadi")) : say(tr("Töxtamadi"), tr("macOS ruxsat bermadi"), .trouble)
    }

    private func reopen(_ all: [Program]) -> BarDeed {
        BarDeed(tr("Qayta oçiş"), isSoft: true) { [weak self] in
            self?.drop()
            #if DEBUG
            if self?.isPretending == true { return }
            #endif
            for p in all where !p.bundle.isEmpty {
                let how = NSWorkspace.OpenConfiguration()
                how.activates = false
                NSWorkspace.shared.openApplication(at: URL(filePath: p.bundle), configuration: how) { _, _ in }
            }
        }
    }

    // MARK: Memory

    var chosenIdle: [Idler] { idle.filter { !kept.contains($0.id) } }
    func toggle(_ all: [Idler]) {
        let ids = all.map(\.id)
        if ids.allSatisfy(kept.contains) { kept.subtract(ids) } else { kept.formUnion(ids) }
    }

    /// From the first page, where everybody is named and nobody can be unticked.
    func relieveAll() { kept = []; relieve() }

    /// Closes what is ticked, politely, and says how much memory there really is afterwards.
    func relieve() {
        let all = chosenIdle, before = vitals?.memory.used ?? 0
        guard !all.isEmpty else { return }
        let apps = all.compactMap { if case .app(let p) = $0 { p } else { nil } }, servers = all.compactMap { if case .server(let l) = $0 { l.process } else { nil } }
        let shown = page == .memory ? idle : nil
        say(tr("Böşatilyapti"), all.map(BarText.name).joined(separator: ", "), .busy)
        Task {
            var left: [Program] = []
            #if DEBUG
            if isPretending { try? await Task.sleep(for: .milliseconds(500)); pretend(without: all.map(\.id)) } else { left = await sendAway(apps, servers) }
            #else
            left = await sendAway(apps, servers)
            #endif
            closed = shown
            await lookAgain()
            settle(atOnce: true)
            let freed = before - (vitals?.memory.used ?? before), gone = all.filter { i in !left.contains { $0.id == i.id } }
            guard !gone.isEmpty else { return stuck(left[0]) }
            let line = left.isEmpty ? gone.map(BarText.name).joined(separator: ", ") : tr("\(left.map(BarText.name).joined(separator: ", ")) yopilmadi, saqlaşni sörayotgandir")
            let back = apps.filter { a in !left.contains { $0.id == a.id } }
            say(freed > 50_000_000 ? tr("\(Format.memory(freed)) böşadi") : tr("Yopildi"), line, deeds: back.isEmpty ? [] : [reopen(back)], for: 14)
            closed = shown
        }
    }
    /// Those that would not go.
    private func sendAway(_ apps: [Program], _ servers: [Running.ID]) async -> [Program] {
        let asked = apps.map { ($0, send(away: $0)) }
        if !servers.isEmpty { _ = await Task.detached { Stopper.ask(servers) }.value }
        for _ in 0..<24 where !asked.allSatisfy({ $0.1?.isTerminated ?? true }) { try? await Task.sleep(for: .milliseconds(250)) }
        return asked.filter { $0.1.map { !$0.isTerminated } ?? true }.map(\.0)
    }

    private func end(_ ids: [Running.ID], _ name: String) async {
        let done = name.isEmpty ? tr("Töxtadi") : tr("\(name) töxtadi")
        #if DEBUG
        if isPretending { pretend(without: ids); say(done); return }
        #endif
        let answers = await Task.detached { Stopper.ask(ids) }.value
        guard answers.contains(where: { $0 == .asked || $0 == .rested }) else {
            answers.allSatisfy { $0 == .gone } ? say(done) : say(tr("Töxtamadi"), tr("macOS ruxsat bermadi"), .trouble)
            return
        }
        say(tr("Töxtatilyapti"), name, .busy)
        for _ in 0..<12 {
            try? await Task.sleep(for: .milliseconds(250))
            if await Task.detached(operation: { Stopper.left(ids).isEmpty }).value {
                say(done, answers.contains(.rested) ? tr("Mac qayta yonganda özi yana yonadi") : "")
                return
            }
        }
        // A database that is cut off may lose what it was writing, so that is not offered.
        let bases = Set((vitals?.listeners ?? []).filter { $0.tool == .database }.map(\.process) + (vitals?.benches ?? []).flatMap(\.tools).filter { $0.tool == .database }.flatMap(\.heads))
        say(tr("Hali töxtamadi"), tr("Işini tugatayotgandir"), .trouble, deeds: ids.contains(where: bases.contains) ? [] : [BarDeed(tr("Majburan töxtatiş…")) { [weak self] in
            self?.cursor = nil
            self?.question = Question(title: tr("Majburan töxtatilsinmi?"), line: tr("Tugamagan işi yöqoladi"), yes: tr("Töxtatiş"), work: .kill(ids))
        }])
    }

    // MARK: Disks, the network, sleep

    func eject(_ g: Gadget) {
        guard let volume = g.volume, leaving.insert(g.id).inserted else { return }
        // A big disk writes down for many seconds what it still holds. The panel goes on meanwhile.
        Task {
            defer { leaving.remove(g.id) }
            do {
                #if DEBUG
                if isPretending { try await Task.sleep(for: .seconds(2)); slow?.gadgets.removeAll { $0.id == g.id } } else { try await Self.letGo(volume) }
                #else
                try await Self.letGo(volume)
                #endif
                say(tr("\(g.name) uzildi"), tr("Sugursangiz böladi"))
            } catch {
                let who = ((error as NSError).userInfo[NSFileManagerUnmountDissentingProcessIdentifierErrorKey] as? NSNumber).flatMap { NSRunningApplication(processIdentifier: $0.int32Value)?.localizedName }
                say(tr("\(g.name) band"), who.map { tr("Undagi faylni \($0) oçib turibdi") } ?? tr("Undagi oçiq fayllarni yoping"), .trouble)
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
        if isMeasuring { return }
        let before = speed
        let start = SpeedTest.Run(since: .now)
        drop()
        speed = .measuring(start)
        measuring = Task {
            var run = start
            let down = await measure(.down)
            var up: SpeedTest.Reading?
            if let down, !Task.isCancelled {
                run.goUp(after: down.bits, at: .now)
                speed = .measuring(run)
                up = await measure(.up)
            }
            // Stopped by hand: what was known before still holds.
            speed = Task.isCancelled ? before == .failed ? .unknown : before : down.map { .known(SpeedTest(down: $0.bits, up: up?.bits, delay: $0.delay)) } ?? .failed
        }
    }
    private func measure(_ way: SpeedTest.Way) async -> SpeedTest.Reading? {
        live = 0
        #if DEBUG
        if isPretending {
            let full = way == .down ? 214e6 : 96e6
            for i in 1...16 where !Task.isCancelled { try? await Task.sleep(for: .milliseconds(500)); now = .now; live = full * (1 - exp(-Double(i) / 3)) * (1 + 0.04 * sin(Double(i) * 2)) }
            return SpeedTest.Reading(bits: full, delay: 28)
        }
        #endif
        let following = Task {
            var flow = await Task.detached { Flow() }.value
            while true {
                try? await Task.sleep(for: .milliseconds(500))
                if Task.isCancelled { return }
                let now = flow.read()
                live = (way == .down ? now.down : now.up) * 8
            }
        }
        defer { following.cancel() }
        return await SpeedTest.measure(way)
    }
    func stopMeasuring() { measuring?.cancel() }
    var isMeasuring: Bool { if case .measuring = speed { true } else { false } }

    /// Only while the page of the internet is open, and again only when the Mac is on another network.
    private func lookOutside() {
        guard let n = vitals?.network, n.link != .none else { outside = .unknown; outsideOf = ""; return }
        let network = "\(n.link) \(n.router ?? "") \(n.address ?? "") \(n.hasTunnel)"
        guard network != outsideOf, outside != .asking else { return }
        outsideOf = network
        outside = .asking
        Task {
            #if DEBUG
            if isPretending { try? await Task.sleep(for: .milliseconds(600)); outside = .known("203.0.113.47"); return }
            #endif
            outside = await OutsideAddress.ask().map(Outside.known) ?? .failed
        }
    }

    /// One press must not cut a call or a download without a word.
    func askRejoin() {
        guard !isJoining else { return }
        cursor = nil
        question = Question(title: tr("Wi‑Fi qayta ulansinmi?"), line: tr("Internet bir neça soniyaga uziladi"), yes: tr("Qayta ulaş"), work: .rejoin)
    }
    /// Off and on again: macOS then finds the network it knows by itself. The radio answers slowly, so it is never asked on the main thread.
    private func rejoin() async {
        guard !isJoining else { return }
        isJoining = true
        defer { isJoining = false }
        #if DEBUG
        if isPretending { try? await Task.sleep(for: .seconds(2)); return }
        #endif
        guard await WiFi.turn(on: false) else { return say(tr("Wi‑Fi qayta ulanmadi"), tr("macOS ruxsat bermadi"), .trouble) }
        try? await Task.sleep(for: .seconds(1))
        // It must never stay off because of this.
        for _ in 0..<5 {
            if await WiFi.turn(on: true) { break }
            try? await Task.sleep(for: .seconds(1))
        }
        // The last look may still be from before.
        await lookAgain()
        for _ in 0..<30 {
            if vitals?.network.link == .wifi, vitals?.network.address != nil { return }
            try? await Task.sleep(for: .milliseconds(500))
        }
        say(tr("Wi‑Fi qayta ulanmadi"), tr("Menyudagi Wi‑Fi belgisidan tarmoqni tanlang"), .trouble)
    }
    var wifiName: String? {
        #if DEBUG
        if isPretending { return BarDebug.word("Uy", "Дом", "Home") }
        #endif
        return vitals?.network.wifiName
    }

    /// `hours` nil means until told otherwise.
    func stayAwake(_ hours: Double?) {
        stay.hold(hours.map { $0 * 3600 }, reason: "Cubeam")
        awakeUntil = stay.until
    }
    func letSleep() {
        stay.release()
        awakeUntil = nil
    }

    func copy(_ text: String) {
        copied = text
        // A made-up address must not take the place of what the person has copied.
        #if DEBUG
        let isReal = !isPretending
        #else
        let isReal = true
        #endif
        if isReal {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        Task { try? await Task.sleep(for: .seconds(1.3)); if copied == text { copied = nil } }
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
            say(tr("macOS ruxsat bermadi"), tr("Tizim sozlamalarida Kiriş obyektlariga qarang"), .trouble)
        }
    }

    private func keep(_ write: (BarStore) -> Void) {
        #if DEBUG
        if isPretending { return }
        #endif
        write(store)
    }

    // MARK: Keys

    enum Key { case up, down, left, right, enter }
    /// The big line takes left and right for itself: they move the held second.
    static let line = "line"
    private(set) var steps = 0
    func move(by n: Int) { steps += n }

    func key(_ k: Key) {
        if k == .enter {
            if let cursor, places[cursor] != nil { pressed += 1 } else { cursor = question != nil ? "deed-1" : places["deed-0"] != nil ? "deed-0" : first }
            return
        }
        guard let at = cursor.flatMap({ places[$0] }) else { cursor = question != nil ? "deed-1" : first; return }
        if cursor == Self.line, k == .left || k == .right { steps += k == .right ? 1 : -1; return }
        // The nearest place on that side; one that lies more straight ahead is nearer.
        func way(_ r: CGRect) -> CGFloat? {
            // What lies under or beside any part of it counts as straight ahead.
            let x = r.midX - at.midX, y = r.midY - at.midY, offX = max(0, r.minX - at.maxX, at.minX - r.maxX), offY = max(0, r.minY - at.maxY, at.minY - r.maxY)
            let (ahead, aside) = k == .left || k == .right ? (k == .right ? x : -x, offY) : (k == .down ? y : -y, offX)
            return ahead > 4 && aside < ahead * 3 + 60 ? ahead + aside * 2 : nil
        }
        let next = places.filter { $0.key != cursor }.compactMap { id, r in way(r).map { (id, $0) } }.min { ($0.1, $0.0) < ($1.1, $1.0) }
        if let next { cursor = next.0 }
    }
    private var first: String? { places.min { (($0.value.minY / 10).rounded(), $0.value.minX) < (($1.value.minY / 10).rounded(), $1.value.minX) }?.key }
}

/// Something that can be done right where it is told.
struct BarDeed {
    let title: String
    var isSoft = false, isOff = false
    var help = ""
    let run: @MainActor () -> Void
    init(_ title: String, isSoft: Bool = false, isOff: Bool = false, help: String = "", run: @escaping @MainActor () -> Void) { (self.title, self.isSoft, self.isOff, self.help, self.run) = (title, isSoft, isOff, help, run) }
}

/// What the main window last found that can go, left there for the menu bar. After two weeks nobody knows whether it still holds.
struct JunkNote: Codable, Equatable {
    var at: Date, bytes: Int64
    var isStale: Bool { -at.timeIntervalSinceNow > 14 * 86_400 }
}

extension Program {
    /// An ordinary app of the person. What belongs to macOS or to a project is not closed from a list.
    var canClose: Bool { !isSystem && !holdsWork && !bundle.isEmpty && bundle != "/System/Library/CoreServices/Finder.app" && id.pid != getpid() }
}

extension Matter {
    var kind: Int { switch self { case .busy: 0; case .froze: 1; case .idle: 2; case .ill: 3; case .low: 4; case .fine: 5 } }
    var isTrouble: Bool {
        switch self {
        case .fine: false
        case .ill(let d): d.cause != .lowPower && d.cause != .fine
        default: true
        }
    }
}

/// When each app was last in front. macOS keeps no such list, so it is written down from the moment the menu bar starts.
@MainActor final class LastFront {
    private var times: [pid_t: Date] = [:]
    private var began = Date.now, observers: [any NSObjectProtocol] = []

    func start() {
        guard observers.isEmpty else { return }
        began = .now
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] n in
                let pid = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
                MainActor.assumeIsolated { if let pid { self?.times[pid] = .now } }
            })
        }
    }

    /// Ordinary apps that somebody opened to look at.
    var open: [App] {
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var out: [App] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isTerminated {
            guard let url = app.bundleURL, !url.path.hasPrefix("/System/Library/") else { continue }
            let pid = app.processIdentifier
            out.append(App(pid: pid, id: app.bundleIdentifier ?? "", url: url, seen: pid == front ? .now : times[pid] ?? max(began, app.launchDate ?? began)))
        }
        let there = Set(out.map(\.pid))
        times = times.filter { there.contains($0.key) }
        return out
    }

    struct App: Sendable {
        let pid: pid_t, id: String, url: URL, seen: Date
        /// Those that wait for messages are doing their work in the background. What an app is stands in a file of its own, so this is not asked on the main thread.
        var waits: Bool {
            if ["com.apple.mail", "com.apple.iCal", "com.apple.reminders", "com.microsoft.Outlook", "com.microsoft.teams2", "com.tinyspeck.slackmacgap", "com.readdle.SparkDesktop"].contains(id) { return true }
            if let old = Self.known.withLock({ $0[url] }) { return old }
            let new = Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String == "public.app-category.social-networking"
            Self.known.withLock { $0[url] = new }
            return new
        }
        private static let known = Mutex<[URL: Bool]>([:])
    }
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
    /// Which part stands at which side of the cube.
    var sides: [String] {
        get { d.stringArray(forKey: "bar.sides") ?? [] }
        nonmutating set { d.set(newValue, forKey: "bar.sides") }
    }
    var junk: JunkNote? {
        get { d.data(forKey: "bar.junk").flatMap { try? JSONDecoder().decode(JunkNote.self, from: $0) }.flatMap { $0.isStale ? nil : $0 } }
        nonmutating set { d.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "bar.junk") }
    }
    /// Set in the main app; nil leaves it to what is on this Mac.
    var showsDeveloper: Bool? { d.object(forKey: AppModel.developerKey) as? Bool }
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
