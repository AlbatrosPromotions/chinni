import AppKit
import ChinniCore
import SwiftUI

/// The person's own AI looks at what Çinni knows and proposes a plan. It can only point at rows it was shown;
/// ticking, confirming and removing stay where they always were.
@MainActor @Observable
final class AssistantModel {
    enum Stage: Equatable { case connect, ask, gather, review, waiting, plan }

    private(set) var stage: Stage
    var question = ""
    /// What is being answered, or was.
    private(set) var asked = ""
    /// Goes up each time ⌘K asks for the keyboard.
    var focus = 0
    /// Why the last try failed, said under the field.
    private(set) var trouble: Phrase?
    private(set) var troubleIsKey = false

    @ObservationIgnored weak var app: AppModel?
    @ObservationIgnored private var task: Task<Void, Never>?
    private var section: SectionModel { app![.assistant] }

    init() {
        let known = AIProvider.allCases.filter(Self.keys.has)
        connected = known
        let last = UserDefaults.standard.string(forKey: "ai.provider").flatMap(AIProvider.init)
        let p = last.flatMap { known.contains($0) ? $0 : nil } ?? known.first
        provider = p
        model = Self.remembered(p ?? .claude)
        spending = Spending(UserDefaults.standard.dictionary(forKey: "ai.spent") as? [String: Double] ?? [:])
        stage = p == nil ? .connect : .ask
    }

    // MARK: The key

    private(set) var connected: [AIProvider]
    private(set) var provider: AIProvider?
    private(set) var model: AIModel
    /// Only until it is checked and put into the Keychain.
    var pasted = "" { didSet { if pasted != oldValue { trouble = nil } } }
    /// Said by the person when the key itself does not tell.
    var owner: AIProvider?
    private(set) var isChecking = false

    var pastedKind: PastedKey { PastedKey(pasted) }
    var pastedOwner: AIProvider? { switch pastedKind { case .key(let p): p; case .unknown: owner; default: nil } }

    func connect() {
        guard let p = pastedOwner, !isChecking else { return }
        let key = PastedKey.clean(pasted)
        isChecking = true
        trouble = nil
        task = Task {
            let failure = await AIClient(p, key: key, base: Self.server).check()
            isChecking = false
            guard !Task.isCancelled else { return }
            if let failure { trouble = failure.text(p); return }
            guard Self.keys.save(key, for: p) else { trouble = "macOS kalitni Keychainʼga yozişga ruxsat bermadi."; return }
            pasted = ""
            owner = nil
            connected = AIProvider.allCases.filter { connected.contains($0) || $0 == p }
            use(p)
            stage = .ask
            focus += 1
        }
    }

    /// Another provider must be asked about anew: what one may see is not agreed for the other.
    func use(_ p: AIProvider, _ m: AIModel? = nil) {
        if p != provider { approved = [] }
        provider = p
        model = m ?? Self.remembered(p)
        trouble = nil
        UserDefaults.standard.set(p.rawValue, forKey: "ai.provider")
        if let m { UserDefaults.standard.set(m.id, forKey: "ai.model.\(p.rawValue)") }
    }
    private static func remembered(_ p: AIProvider) -> AIModel { p.model(UserDefaults.standard.string(forKey: "ai.model.\(p.rawValue)")) }

    func addKey() { stop(); trouble = nil; stage = .connect; section.phase = .intro }
    func leaveConnecting() {
        pasted = ""
        // The page is told that it went away only after it has faded, and by then a question may already be running.
        guard stage == .connect else { return }
        task?.cancel()
        isChecking = false
        trouble = nil
        if provider != nil { stage = .ask; section.phase = .intro }
    }
    func forget(_ p: AIProvider) {
        stop()
        Self.keys.remove(p)
        connected.removeAll { $0 == p }
        if provider == p {
            provider = nil
            if let next = connected.first { use(next) }
        }
        startOver()
    }

    // MARK: Money

    private(set) var spending: Spending
    /// A question with a usual list, for the price shown before anything is known.
    static func usual(_ m: AIModel) -> Double { m.estimate(letters: 17_000) }
    var estimate: Double { model.estimate(letters: ask.letters) }

    private func spend(_ dollars: Double) {
        spending.add(dollars)
        UserDefaults.standard.set(spending.months, forKey: "ai.spent")
    }

    // MARK: What will be sent

    private(set) var facts = MacFacts()
    private(set) var scope = (space: true, load: false)
    private(set) var turns: [Asked] = []
    /// Agreed to in this conversation, and taken out in it.
    private var approved: Set<String> = []
    private var refused: Set<String> = []

    var topics: [(topic: MacFacts.Topic, rows: [MacFacts.Row])] {
        let all = Dictionary(grouping: facts.rows, by: \.topic)
        return MacFacts.Topic.allCases.compactMap { t in all[t].map { (t, $0) } }
    }
    func goes(_ row: MacFacts.Row) -> Bool { !refused.contains(row.consent) }
    var going: [MacFacts.Row] { facts.rows.filter(goes) }
    /// Rows nobody has agreed to yet, when others were agreed to before.
    var fresh: Int { approved.isEmpty ? 0 : facts.rows.count { !approved.contains($0.consent) && !refused.contains($0.consent) } }

    func toggle(_ rows: [MacFacts.Row]) {
        let names = rows.map(\.consent)
        if rows.contains(where: goes) { refused.formUnion(names) } else { refused.subtract(names) }
    }

    var ask: AIAsk { AIAsk(model: model.id, rules: Plan.rules, message: AIAsk.message(question: asked, earlier: turns, rows: going, language: app?.language ?? .current)) }

    /// From the field to the list of what will be sent, or straight on when all of it was agreed to before.
    func start(_ sentence: String? = nil) {
        let q = (sentence ?? question).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, stage == .ask || stage == .plan else { return }
        asked = q
        question = q
        trouble = nil
        scope = MacFacts.scope(of: q)
        gather()
    }
    func widen(space: Bool = false, load: Bool = false) {
        scope = (scope.space || space, scope.load || load)
        gather()
    }

    private func gather() {
        guard let app else { return }
        task?.cancel()
        stage = .gather
        section.phase = .intro
        task = Task {
            if scope.space { await app.readRest(for: .assistant) }
            guard !Task.isCancelled else { return }
            section.phase = .intro
            let vitals = scope.load ? await lookAtMac() : nil
            guard !Task.isCancelled else { return }
            facts = collect(vitals)
            if !approved.isEmpty, fresh == 0 { send() } else { stage = .review; section.phase = .results }
        }
    }

    private func collect(_ vitals: Vitals?) -> MacFacts {
        guard let app else { return MacFacts() }
        var s = MacFacts.Source(home: app.workspace.home)
        s.disk = app.disk
        if scope.space {
            s.worktrees = app[.worktrees].items
            s.developer = app[.developer].items
            s.junk = app[.junk].items
            s.large = app[.large].items
            s.apps = app[.apps].apps
            let sets = app[.copies].groups.flatMap(\.sets)
            if !sets.isEmpty { s.copies = (sets.count, sets.reduce(0) { $0 + $1.size }) }
            s.map = app.map.map
        }
        if let vitals {
            let names = Dictionary(vitals.programs.map { ($0.id, BarText.name($0)) }, uniquingKeysWith: { a, _ in a })
            s.load = MacFacts.Load(vitals) { names[$0.id] ?? $0.name }
        }
        return MacFacts(s)
    }

    @ObservationIgnored private lazy var monitor = Monitor()
    private func lookAtMac() async -> Vitals {
        #if DEBUG
        if let mood = ProcessInfo.processInfo.environment["CHINNI_VITALS"] { return BarDebug.vitals(mood) }
        #endif
        monitor.begin()
        _ = await monitor.look()
        // How busy each program is shows only between two looks.
        try? await Task.sleep(for: .seconds(1.5))
        return await monitor.look()
    }

    // MARK: The answer

    private(set) var draft = Plan.Draft()
    private(set) var plan: Plan?
    private(set) var began = Date.now

    func send() {
        guard let provider, let key = Self.keys.key(provider) else {
            fail("Kalit Keychainʼda topilmadi. Uni qaytadan qöying.", isKey: true)
            return
        }
        let offer = going, ask = ask, model = model
        approved.formUnion(offer.map(\.consent))
        draft = Plan.Draft()
        began = .now
        stage = .waiting
        section.phase = .intro
        task = Task {
            var text = "", used: (input: Int?, output: Int?) = (nil, nil), failure: AIFailure?
            var drawn = ContinuousClock.now
            for await event in AIClient(provider, key: key, base: Self.server).ask(ask) {
                switch event {
                case .text(let more):
                    text += more
                    // The eye does not need every letter apart.
                    if drawn.duration(to: .now) > .milliseconds(70) { drawn = .now; draft = Plan.draft(text) }
                case .restart: text = ""; draft = Plan.Draft()
                case .usage(let i, let o): used = (i ?? used.input, o ?? used.output)
                case .finished: break
                case .failed(let f): failure = f
                }
            }
            let stopped = Task.isCancelled
            // Refused before it began: nothing was billed. Stopped halfway: the provider bills what it had written.
            if used.input != nil || !text.isEmpty || stopped {
                spend(model.cost(input: used.input ?? AIModel.tokens(letters: ask.letters), output: max(used.output ?? 0, AIModel.tokens(letters: text.count))))
            }
            guard !stopped else { return }
            if let failure { fail(failure.text(provider), isKey: failure.isAboutKey); return }
            guard let plan = Plan.read(text, offer: offer) else { fail(AIFailure.garbled.text(provider), isKey: false); return }
            show(plan)
        }
    }

    private func show(_ plan: Plan) {
        guard let app else { return }
        self.plan = plan
        acts = [:]
        let items = plan.steps.flatMap(\.items), ids = Set(items.map(\.id))
        // Çinni's own rule decides what starts ticked, never the AI.
        section.show(items, apps: app[.apps].apps.filter { ids.contains($0.app.id) })
        turns.append(Asked(question: asked, answer: plan.answer, steps: plan.steps.map(\.title)))
        question = ""
        stage = .plan
        section.phase = .results
        app.gleam += 1
    }

    private func fail(_ p: Phrase, isKey: Bool) {
        trouble = p
        troubleIsKey = isKey
        question = asked
        // A plan that is already on screen stays there.
        stage = plan == nil ? .ask : .plan
        section.phase = plan == nil ? .intro : .results
    }

    /// Hangs up, and goes back to where the question was written.
    func stop() {
        task?.cancel()
        guard [.gather, .review, .waiting].contains(stage) else { return }
        question = asked
        stage = plan == nil ? .ask : .plan
        section.phase = plan == nil ? .intro : .results
    }

    /// A new conversation. What may be sent is asked about again.
    func startOver() {
        task?.cancel()
        plan = nil
        turns = []
        approved = []
        refused = []
        trouble = nil
        question = ""
        asked = ""
        section.show([])
        section.phase = .intro
        stage = provider == nil ? .connect : .ask
        focus += 1
    }

    // MARK: Steps that are not about files

    enum Act: Equatable { case busy, done, said(Phrase) }
    private(set) var acts: [Running.ID: Act] = [:]

    /// Asked the way ⌘Q asks it, so the app can still offer to save. Nothing harsher follows.
    func quit(_ p: Program) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["CHINNI_VITALS"] != nil { acts[p.id] = .done; return }
        #endif
        guard let running = NSRunningApplication(processIdentifier: p.id.pid), running.bundleURL?.path == p.bundle, running.terminate() else {
            acts[p.id] = .said("macOS buni töxtatişga ruxsat bermadi")
            return
        }
        acts[p.id] = .busy
        Task {
            for _ in 0..<24 where !running.isTerminated { try? await Task.sleep(for: .milliseconds(250)) }
            acts[p.id] = running.isTerminated ? .done : .said("\(BarText.name(p)) hali oçiq. Balki saqlaş haqida sörayotgandir.")
        }
    }

    func end(_ l: Listener) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["CHINNI_VITALS"] != nil { acts[l.process] = .done; return }
        #endif
        acts[l.process] = .busy
        let id = l.process
        Task {
            let answer = await Task.detached { Stopper.ask(id) }.value
            if answer == .refused { acts[id] = .said("macOS buni töxtatişga ruxsat bermadi"); return }
            for _ in 0..<12 {
                if await Task.detached(operation: { Stopper.left([id]).isEmpty }).value { acts[id] = .done; return }
                try? await Task.sleep(for: .milliseconds(250))
            }
            acts[id] = .said("Töxtaşi söraldi, hali tugamadi")
        }
    }

    // MARK: Trying it out

    #if DEBUG
    /// A pretend server on this Mac. Then the Keychain is left alone too.
    static let server = ProcessInfo.processInfo.environment["CHINNI_AI_URL"].flatMap(URL.init(string:)).flatMap { ["127.0.0.1", "localhost"].contains($0.host()) ? $0 : nil }
    private static let keys: any KeyStore = server != nil || ProcessInfo.processInfo.environment["CHINNI_SANDBOX"] != nil ? Pocket() : Vault.live
    #else
    static let server: URL? = nil
    private static let keys: any KeyStore = Vault.live
    #endif
}

private protocol KeyStore: Sendable {
    func save(_ key: String, for p: AIProvider) -> Bool
    func has(_ p: AIProvider) -> Bool
    func key(_ p: AIProvider) -> String?
    func remove(_ p: AIProvider)
}
extension Vault: KeyStore {}

#if DEBUG
/// Forgets everything when the app closes.
private final class Pocket: KeyStore, @unchecked Sendable {
    private var all: [AIProvider: String] = [:]
    init() {
        if let p = ProcessInfo.processInfo.environment["CHINNI_AI"].flatMap(AIProvider.init) { all[p] = "pretend-key-for-a-pretend-server" }
    }
    func save(_ key: String, for p: AIProvider) -> Bool { all[p] = key; return true }
    func has(_ p: AIProvider) -> Bool { all[p] != nil }
    func key(_ p: AIProvider) -> String? { all[p] }
    func remove(_ p: AIProvider) { all[p] = nil }
}
#endif
