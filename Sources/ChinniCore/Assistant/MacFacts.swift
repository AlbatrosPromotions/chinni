import Foundation

/// Everything the AI may learn about this Mac, one row at a time: what kind of thing, folder names, sizes and dates.
/// Names of single files and their contents are never in here. The real things stay in `target`, on this Mac.
public struct MacFacts: Sendable, Equatable {
    public enum Topic: String, CaseIterable, Sendable { case disk, agents, developer, junk, large, apps, copies, map, load }
    public enum Target: Sendable, Equatable {
        /// Told only so that it is known. Nothing can be done with it.
        case nothing
        case items([CleanItem])
        case program(Program)
        case server(Listener)
    }

    public struct Row: Sendable, Equatable, Identifiable {
        /// The short name the AI uses to point at it. Cubeam gives it, so a made-up one leads nowhere.
        public let id: String
        public let topic: Topic
        /// For the person: the same facts in their own language.
        public let label: Phrase
        public let place: String?
        public let size: Int64?
        /// Memory is counted in powers of two.
        public var isMemory = false
        public let used: Date?
        public let target: Target
        let fields: [JSON.Field]

        /// What was agreed to be sent. Figures may change until the next question, names may not.
        public var consent: String { [topic.rawValue, label.text(in: .en), place ?? ""].joined(separator: "\u{1F}") }
        /// Exactly this goes out.
        public var text: String { JSON.object([.init("id", .string(id))] + fields).text }
    }

    public var rows: [Row] = []
    public init() {}
    public init(rows: [Row]) { self.rows = rows }

    public func row(_ id: String) -> Row? { rows.first { $0.id == id } }

    // MARK: Collecting

    public struct Source: Sendable {
        public var disk: DiskSpace?
        public var agents: [CleanItem] = [], developer: [CleanItem] = [], junk: [CleanItem] = [], large: [CleanItem] = []
        public var apps: [InstalledApp] = []
        /// Only if the person has already looked at them: finding copies takes a while.
        public var copies: (sets: Int, extra: Int64)?
        public var map: DiskMap?
        public var load: Load?
        public var home: URL
        public init(home: URL) { self.home = home }
    }

    /// How the Mac is doing right now, asked only for questions about that.
    public struct Load: Sendable {
        public var vitals: Vitals
        /// The names of programs as the rest of Cubeam says them.
        public var name: @Sendable (Program) -> String
        public init(_ vitals: Vitals, name: @escaping @Sendable (Program) -> String) { self.vitals = vitals; self.name = name }
    }

    /// More rows cost more and help little: the rest goes as one row.
    static let most = (safe: 10, look: 16)

    public init(_ s: Source, now: Date = .now, isFolder: (URL) -> Bool = MacFacts.isFolder) {
        let home = s.home.path
        func days(_ d: Date?) -> [JSON.Field] {
            guard let d, d > Date(timeIntervalSince1970: 86_400) else { return [] }
            return [.init("unused_days", .number(Double(max(0, Int(now.timeIntervalSince(d) / 86_400)))))]
        }
        func sum(_ items: [CleanItem]) -> Int64 { items.reduce(0) { $0 + $1.size } }

        if let d = s.disk {
            rows.append(Row(id: "disk", topic: .disk, label: "Diskdagi böş joy", place: nil, size: d.free, used: nil, target: .nothing,
                            fields: [.init("what", .string("startup disk")), Self.gb("free_gb", d.free), Self.gb("total_gb", d.total)]))
        }

        /// The biggest ones by name, the rest together, safe ones apart from those that need a look.
        func list(_ topic: Topic, _ mark: String, _ items: [CleanItem], _ row: (CleanItem, String) -> Row) {
            let open = items.filter { $0.verdict != .blocked && $0.size > 0 }.sorted { $0.size > $1.size }
            let safe = open.filter { $0.verdict == .safe }, look = open.filter { $0.verdict == .review }
            var n = 0
            for item in (safe.prefix(Self.most.safe) + look.prefix(Self.most.look)).sorted(by: { $0.size > $1.size }) {
                n += 1
                rows.append(row(item, "\(mark)\(n)"))
            }
            for (rest, isSafe) in [(safe.dropFirst(Self.most.safe), true), (look.dropFirst(Self.most.look), false)] where !rest.isEmpty {
                let all = Array(rest)
                rows.append(Row(id: "\(mark)_rest_\(isSafe ? "safe" : "look")", topic: topic, label: isSafe ? "Yana \(all.count) tasi, bexatar" : "Yana \(all.count) tasi, körib çiqiladi",
                                place: nil, size: sum(all), used: nil, target: .items(all),
                                fields: [.init("what", .string("\(all.count) more, smaller ones")), Self.gb("gb", sum(all)), .init("state", .string(isSafe ? "safe" : "look"))]))
            }
        }
        func state(_ i: CleanItem) -> [JSON.Field] {
            let why = i.note.withoutNames
            return [.init("state", .string(i.verdict == .safe ? "safe" : "look"))] + (why.isEmpty ? [] : [.init("why", .string(why))])
                + (i.skipsTrash ? [.init("no_trash", .bool(true))] : [])
        }

        list(.agents, "w", s.agents) { i, id in
            let project: String, what: String
            switch i.kind {
            case .buildCache(let w): project = "\(i.group.key)/\(w.lastPathComponent)"; what = "build cache inside a git worktree"
            case .worktree: project = i.group.key; what = "git worktree"
            default:
                // Named by Cubeam after a program, a project folder or a model. Where the row is a single file, that file's own name is cut off.
                let isFile = i.kind == .agent && !isFolder(i.url), name = Self.tidy(isFile ? Self.without(i.url.lastPathComponent, in: i.name) : i.name)
                return Row(id: id, topic: .agents, label: name.isEmpty ? "Bitta fayl" : .plain(name), place: Self.tidy(i.group.text), size: i.size, used: i.lastUsed, target: .items([i]),
                           fields: [.init("what", .string("left by AI coding agents: \(Self.tidy(i.group.text(in: .en)))"))] + (name.isEmpty ? [] : [.init("name", .string(name))]) + [Self.gb("gb", i.size)] + days(i.lastUsed) + state(i))
            }
            let name = Self.tidy(i.name), place = Self.tidy(project)
            return Row(id: id, topic: .agents, label: .plain(name), place: place, size: i.size, used: i.lastUsed, target: .items([i]),
                       fields: [.init("what", .string(what)), .init("folder", .string(name)), .init("project", .string(place)), Self.gb("gb", i.size)] + days(i.lastUsed) + state(i))
        }
        list(.developer, "d", s.developer) { i, id in
            // Simulators, Docker and the fixed list of caches carry names made by tools, not by the person; anything else may be a single file.
            let isNamed = switch i.kind { case .simulator, .tool: true; default: isFolder(i.url) }
            let kind = Self.tidy(i.group.text(in: .en)), label: Phrase = isNamed ? .plain(Self.tidy(i.name)) : "Bitta fayl"
            return Row(id: id, topic: .developer, label: label, place: Self.tidy(i.group.text), size: i.size, used: i.lastUsed, target: .items([i]),
                       fields: [.init("what", .string("\(kind) data"))] + (isNamed ? [.init("folder", .string(Self.tidy(i.name)))] : []) + [Self.gb("gb", i.size)] + days(i.lastUsed) + state(i))
        }
        list(.junk, "j", s.junk) { i, id in
            let isNamed = isFolder(i.url), label: Phrase = isNamed ? .plain(Self.tidy(i.name)) : "Bitta fayl"
            return Row(id: id, topic: .junk, label: label, place: Self.tidy(i.group.text), size: i.size, used: i.lastUsed, target: .items([i]),
                       fields: [.init("what", .string(Self.tidy(i.group.text(in: .en))))] + (isNamed ? [.init("folder", .string(Self.tidy(i.name)))] : []) + [Self.gb("gb", i.size)] + days(i.lastUsed) + state(i))
        }
        list(.large, "f", s.large) { i, id in
            let type = Self.type(i.url), folder = Self.folder(i.url.deletingLastPathComponent(), home: home)
            return Row(id: id, topic: .large, label: type.isEmpty ? "Bitta fayl" : "\(".\(type)") fayl", place: folder, size: i.size, used: i.lastUsed, target: .items([i]),
                       fields: [.init("what", .string("one large file")), .init("type", .string(type)), .init("in_folder", .string(folder)), Self.gb("gb", i.size)] + days(i.lastUsed) + [.init("state", .string("look"))])
        }

        let apps = s.apps.filter { $0.app.verdict != .blocked }.sorted { $0.total > $1.total }
        for (n, a) in apps.prefix(20).enumerated() {
            let name = Self.tidy(a.app.name)
            rows.append(Row(id: "a\(n + 1)", topic: .apps, label: .plain(name), place: nil, size: a.total, used: a.app.lastUsed, target: .items([a.app] + a.leftovers),
                            fields: [.init("what", .string("installed app with its leftovers")), .init("name", .string(name)), Self.gb("gb", a.total)] + days(a.app.lastUsed) + [.init("state", .string("look"))]))
        }
        if apps.count > 20 {
            let rest = apps.dropFirst(20), size = rest.reduce(0) { $0 + $1.total }
            rows.append(Row(id: "a_rest", topic: .apps, label: "Yana \(rest.count) ta ilova", place: nil, size: size, used: nil, target: .nothing,
                            fields: [.init("what", .string("\(rest.count) more installed apps, cannot be pointed at")), Self.gb("gb", size)]))
        }

        if let c = s.copies, c.sets > 0 {
            rows.append(Row(id: "copies_total", topic: .copies, label: "Bir neça marta saqlangan \(c.sets) ta fayl", place: nil, size: c.extra, used: nil, target: .nothing,
                            fields: [.init("what", .string("\(c.sets) files saved more than once")), Self.gb("extra_gb", c.extra)]))
        }

        if let map = s.map {
            var folders: [(name: String, size: Int64)] = []
            for top in map.root.children where top.kind == .home || top.kind == .folder {
                for f in top.kind == .home ? top.children : [top] where f.canOpen { folders.append((Self.folder(URL(filePath: f.path), home: home), f.size)) }
            }
            for (n, f) in folders.sorted(by: { $0.size > $1.size }).prefix(14).enumerated() where f.size > 500_000_000 {
                rows.append(Row(id: "m\(n + 1)", topic: .map, label: .plain(f.name), place: nil, size: f.size, used: nil, target: .nothing,
                                fields: [.init("what", .string("folder total, for orientation only")), .init("folder", .string(f.name)), Self.gb("gb", f.size)]))
            }
        }

        if let l = s.load { rows += Self.load(l, now: now) }
    }

    private static func load(_ l: Load, now: Date) -> [Row] {
        let v = l.vitals, m = v.memory
        var out: [Row] = []
        let verdict = switch v.diagnosis.cause {
        case .fine: "nothing stands out"
        case .memory: "memory is short"
        case .heat: "hot, so it slowed itself down"
        case .disk: "the disk is nearly full"
        case .processor: "the processor is busy"
        case .housekeeping: "macOS is doing work that ends by itself"
        case .lowPower: "low power mode is on"
        case .filling(let days, _): "at this pace the disk is full in \(days) days"
        }
        var fields: [JSON.Field] = [
            .init("what", .string("how this Mac is doing right now")), .init("verdict_of_cubeam", .string(verdict)),
            .init("processor_percent", .number((v.signs.load * 100).rounded())), memory("memory_gb", m.total), memory("memory_used_gb", m.used), memory("moved_to_disk_gb", m.swap),
            .init("memory_pressure", .string(m.pressure == .calm ? "normal" : m.pressure == .tight ? "high" : "critical")),
        ]
        if let chip = v.sensors.chip { fields.append(.init("chip_celsius", .number(chip.rounded()))) }
        if let b = v.battery { fields += [.init("battery_percent", .number(Double(b.charge))), .init("plugged_in", .bool(b.isPluggedIn))] }
        if let booted = v.booted { fields.append(.init("days_since_restart", .number(Double(max(0, Int(now.timeIntervalSince(booted) / 86_400)))))) }
        out.append(Row(id: "load", topic: .load, label: "Protsessor, xotira va batareya holati", place: nil, size: nil, used: nil, target: .nothing, fields: fields))

        // Whoever weighs most by memory, and whoever keeps the processor busiest.
        var seen: Set<Running.ID> = []
        let heavy = (v.programs.sorted { $0.memory > $1.memory }.prefix(8) + v.programs.sorted { $0.cpu > $1.cpu }.prefix(4)).filter { seen.insert($0.id).inserted }
        for (n, p) in heavy.enumerated() {
            let name = tidy(l.name(p)), canQuit = p.canBeAskedToQuit
            var row = Row(id: "p\(n + 1)", topic: .load, label: .plain(name), place: nil, size: p.memory, used: nil, target: canQuit ? .program(p) : .nothing,
                          fields: [.init("what", .string(p.isSystem ? "part of macOS" : "running program")), .init("name", .string(name)), memory("memory_gb", p.memory),
                                   .init("processor_cores", .number((p.cpu * 10).rounded() / 10)), .init("can_quit", .bool(canQuit))])
            row.isMemory = true
            out.append(row)
        }
        for (n, s) in Diagnosis.forgotten(v.listeners, now: now).sorted(by: { $0.memory > $1.memory }).prefix(6).enumerated() {
            let name = tidy(s.tool == .other ? s.name : s.tool.title), project = s.project.map { tidy($0) }
            var row = Row(id: "s\(n + 1)", topic: .load, label: .plain(name), place: project, size: s.memory, used: s.started, target: .server(s),
                          fields: [.init("what", .string("local server nobody has used for days")), .init("name", .string(name))] + (project.map { [.init("project", .string($0))] } ?? [])
                              + [memory("memory_gb", s.memory), .init("running_days", .number(Double(max(0, Int(now.timeIntervalSince(s.started) / 86_400)))))])
            row.isMemory = true
            out.append(row)
        }
        return out
    }

    // MARK: Words

    /// "Claude Code 2.1.310" is "Claude Code" when the file is called "2.1.310".
    private static func without(_ file: String, in name: String) -> String {
        name.hasSuffix(file) ? name.dropLast(file.count).trimmingCharacters(in: CharacterSet(charactersIn: " /")) : name
    }
    private static func rounded(_ v: Double) -> Double { v >= 10 ? v.rounded() : v >= 1 ? (v * 10).rounded() / 10 : (v * 1000).rounded() / 1000 }
    private static func gb(_ key: String, _ bytes: Int64) -> JSON.Field { .init(key, .number(rounded(Double(bytes) / 1e9))) }
    private static func memory(_ key: String, _ bytes: Int64) -> JSON.Field { .init(key, .number(rounded(Double(bytes) / 1_073_741_824))) }

    /// A name can hold anything, even text meant to look like something else. One line of visible letters, not too long.
    static func tidy(_ s: String, limit: Int = 80) -> String {
        let seen = s.precomposedStringWithCanonicalMapping.unicodeScalars.map { u -> Unicode.Scalar in
            switch u.properties.generalCategory {
            case .control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .surrogate, .unassigned: " "
            default: u
            }
        }
        let line = String(String.UnicodeScalarView(seen)).split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return line.count > limit ? line.prefix(limit - 1) + "…" : line
    }
    /// Without the person's own name, which is the name of their home folder, and without the middle of a long path.
    static func folder(_ url: URL, home: String) -> String {
        let path = url.path
        var parts = path == home ? ["~"] : path.hasPrefix(home + "/") ? ["~"] + path.dropFirst(home.count + 1).split(separator: "/").map(String.init) : [""] + path.split(separator: "/").map(String.init)
        if parts.count > 5 { parts = parts.prefix(3) + ["…"] + parts.suffix(1) }
        return tidy(parts.joined(separator: "/"), limit: 120)
    }
    /// Only endings that are plainly a type: after the last dot of "Shartnoma v2.Akmal bilan" stands a name.
    static func type(_ url: URL) -> String {
        let e = url.pathExtension.lowercased()
        return e.count <= 14 && e.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) } ? e : ""
    }
    public static func isFolder(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
    }

    /// Which half of the facts a question needs. Both when it does not say.
    public static func scope(of question: String) -> (space: Bool, load: Bool) {
        let words = SmartQuery.fold(question).split { !$0.isLetter }.map(String.init)
        func has(_ starts: [String], _ whole: Set<String> = []) -> Bool { words.contains { w in whole.contains(w) || starts.contains { w.hasPrefix($0) } } }
        let load = has(["sekin", "qizi", "qizib", "qotib", "qotyap", "osil", "batare", "quvvat", "tezla", "tezroq", "protsessor", "operativ", "ventilyator", "shovqin",
                        "medlen", "tormoz", "gree", "goryac", "batar", "zavis", "protses", "bistre", "uskor", "shumit", "zaryad",
                        "slow", "heat", "batter", "freez", "stuck", "faster", "speed", "beachball", "overheat"], ["lag", "lags", "hot", "fan", "fans", "ram", "cpu", "swap"])
        let space = has(["joy", "disk", "toz", "supur", "och", "olib", "fayl", "worktree", "papka", "ilova", "kesh", "katta", "eski", "video", "rasm",
                         "mest", "ocis", "udal", "papk", "prilojen", "kes", "star", "bols", "foto",
                         "space", "clean", "delet", "remov", "stor", "file", "folder", "app", "cache", "old", "large", "big", "photo"], ["gb", "gigabayt", "free"])
        return (space || !load, load)
    }
}

extension Program {
    /// An app with a window of its own that ⌘Q would close. Never a part of macOS, a developer's tool in the middle of its work, or Cubeam.
    public var canBeAskedToQuit: Bool { !isSystem && tool == nil && bundle.hasSuffix(".app") && !isOwn }
    /// This app, whatever its file is called: it was Chinni.app until 0.9.1, an update leaves it that name, and anybody may give it another.
    var isOwn: Bool {
        let name = (bundle as NSString).lastPathComponent
        return name.hasPrefix("Cubeam") || name.hasPrefix("Chinni") || Bundle(path: bundle)?.bundleIdentifier?.hasPrefix("uz.chinni.app") == true
    }
}

extension Phrase {
    /// In English, figures kept, names of files and branches left out.
    var withoutNames: String { isPlain ? "" : withNamesHidden.text(in: .en) }
}
