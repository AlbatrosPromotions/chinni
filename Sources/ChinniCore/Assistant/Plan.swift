import Foundation

/// What the AI proposed, after Cubeam has checked every pointer in it. Texts are the AI's; things, sizes and what may be done with them are Cubeam's.
public struct Plan: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// Things to move to the Trash, through the same list, question and checks as everywhere else.
        case clean([CleanItem])
        /// Another section of Cubeam, where the person goes on by hand.
        case open(String)
        case quit([Program])
        case stop([Listener])
        /// Words only.
        case advice
    }
    public struct Step: Sendable, Equatable, Identifiable {
        public let id: Int
        public let kind: Kind
        public let title: String, why: String
        public var items: [CleanItem] { if case .clean(let i) = kind { i } else { [] } }
    }

    public var answer: String
    /// Free space the person asked for, in bytes.
    public var goal: Int64?
    public var steps: [Step]
    public var followups: [String]
    /// Pointers that led nowhere. Such a thing was never offered, so it was left out.
    public var ignored: Int
    public init(answer: String, goal: Int64? = nil, steps: [Step] = [], followups: [String] = [], ignored: Int = 0) {
        self.answer = answer; self.goal = goal; self.steps = steps; self.followups = followups; self.ignored = ignored
    }

    /// Sections a step may lead to, by the words the AI is given.
    static let places = ["agents", "developer", "junk", "large", "copies", "apps", "map"]

    // MARK: Reading the answer

    /// nil when it is not the shape that was asked for.
    public static func read(_ text: String, offer: [MacFacts.Row]) -> Plan? {
        guard let j = JSON(text), let answer = j["answer"]?.string, case .array(let raw)? = j["steps"] else { return nil }
        let targets = Dictionary(offer.map { ($0.id, $0.target) }, uniquingKeysWith: { a, _ in a })
        var plan = Plan(answer: tidy(answer, 900))
        if let gb = j["goal_gb"]?.number, gb > 0, gb <= 20_000 { plan.goal = Int64(gb * 1e9) }

        var taken: Set<String> = []
        // A worktree goes whole or only its caches do, whichever was named first.
        var whole: Set<String> = [], partly: Set<String> = [], named: Set<String> = []
        for s in raw.prefix(8) {
            let title = tidy(s["title"]?.string ?? "", 90), why = tidy(s["why"]?.string ?? "", 260)
            let ids = (s["ids"]?.array ?? []).compactMap(\.string).filter { taken.insert($0).inserted || places.contains($0) }
            var kind: Kind?, found = 0
            switch s["kind"]?.string {
            case "clean":
                var items: [CleanItem] = []
                for id in ids {
                    guard case .items(let all)? = targets[id] else { continue }
                    found += 1
                    for i in all where i.verdict != .blocked {
                        if let parent = i.parentID { if whole.contains(parent) { continue }; partly.insert(parent) } else {
                            if partly.contains(i.id) { continue }
                            whole.insert(i.id)
                        }
                        // One folder can stand in two rows, as a cache and as what an app left. It is counted once, where it was named first.
                        let paths = if case .pieces(let p) = i.kind { p.parts.map(\.path) } else { [i.id] }
                        if !named.isSuperset(of: paths) { items.append(i) }
                        named.formUnion(paths)
                    }
                }
                if !items.isEmpty { kind = .clean(items) }
            case "quit":
                let all = ids.compactMap { id -> Program? in if case .program(let p)? = targets[id], p.canBeAskedToQuit { p } else { nil } }
                found = all.count
                if !all.isEmpty { kind = .quit(all) }
            case "stop":
                let all = ids.compactMap { id -> Listener? in if case .server(let l)? = targets[id] { l } else { nil } }
                found = all.count
                if !all.isEmpty { kind = .stop(all) }
            case "open":
                if let place = ids.first(where: places.contains) { kind = .open(place); found = ids.count }
            case "advice":
                found = ids.count
                if !title.isEmpty { kind = .advice }
            default: break
            }
            plan.ignored += ids.count - found
            // A step that was to do something and has nothing left to do it with would only confuse.
            guard let kind, !title.isEmpty else { continue }
            plan.steps.append(Step(id: plan.steps.count, kind: kind, title: title, why: why))
        }
        plan.followups = (j["followups"]?.array ?? []).compactMap(\.string).map { tidy($0, 70) }.filter { !$0.isEmpty }.prefix(3).map(\.self)
        return plan
    }

    /// The part that can be shown while the rest is still being written.
    public struct Draft: Sendable, Equatable {
        public var answer = "", titles: [String] = []
        public init() {}
    }
    public static func draft(_ text: String) -> Draft {
        var d = Draft()
        guard let j = JSON.partial(text) else { return d }
        d.answer = tidy(j["answer"]?.string ?? "", 900)
        d.titles = (j["steps"]?.array ?? []).prefix(8).compactMap { $0["title"]?.string }.map { tidy($0, 90) }.filter { !$0.isEmpty }
        return d
    }

    /// Plain words: no marks of formatting, no hidden letters, and the old spelling of ö and ğ brought to the new one.
    static func tidy(_ s: String, _ limit: Int) -> String {
        var t = s.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        if Language.current == .uz {
            for mark in ["ʻ", "‘", "'", "`", "’", "ʼ"] {
                for (old, new) in [("o", "ö"), ("O", "Ö"), ("g", "ğ"), ("G", "Ğ")] { t = t.replacingOccurrences(of: old + mark, with: new) }
            }
        }
        return MacFacts.tidy(t, limit: limit)
    }
}
