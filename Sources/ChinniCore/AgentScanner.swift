import Darwin
import Foundation

/// What AI coding agents leave behind, apart from their worktrees, which `WorktreeScanner` judges.
///
/// Ticked beforehand: caches, versions a newer one replaced, and temporary files no chat touched for days.
/// Left to the person: chats, the logs of helper agents, models. Never listed at all: sign-ins, settings, memory, plans,
/// skills, plugins, and the databases in which Cursor and Codex keep the list of their chats.
///
/// Every path comes from the patterns below, and `SafetyGuard` checks it against the same patterns again.
public struct AgentScanner: Sendable {
    public static let chats: Phrase = "Eski suhbatlar", helpers: Phrase = "Yordamçi agentlar yozuvlari"
    public static let scratch: Phrase = "Vaqtinça fayllar", caches: Phrase = "Keş va eski versiyalar", models: Phrase = "Modellar va muhitlar"

    /// Days without a change. Claude Code itself keeps terminal chats for 30 days, but those of its Mac app for ever.
    static let oldChat = 30.0, oldHelper = 7.0, oldScratch = 3.0, freshScratch = 1.0
    /// Projects with less than this share one row.
    static let smallProject: Int64 = 20_000_000
    static let smallest: Int64 = 1_000_000

    let workspace: Workspace
    let runningApps: Set<String>
    public init(_ workspace: Workspace, runningApps: Set<String>) {
        self.workspace = workspace
        self.runningApps = runningApps
    }

    // MARK: Where things are

    private static let hex4 = "[0-9a-f][0-9a-f][0-9a-f][0-9a-f]"
    static let uuid = "\(hex4)\(hex4)-\(hex4)-\(hex4)-\(hex4)-\(hex4)\(hex4)\(hex4)"

    /// A program whose caches go together as one row.
    struct Program: Sendable {
        let name: String
        var owners: [String] = []
        let patterns: [String]
    }

    static let programs: [Program] = {
        // Chromium and VS Code name these folders, whichever program is built on them. Sign-ins lie in other ones.
        let parts = ["Cache", "Cache.noindex", "Code Cache", "GPUCache", "GPUPersistentCache", "GraphiteDawnCache", "DawnGraphiteCache", "DawnWebGPUCache",
                     "ShaderCache", "GrShaderCache", "CachedData", "CachedExtensionVSIXs", "CachedProfilesData", "component_crx_cache", "logs"]
        func app(_ name: String, _ id: String, folder: String? = nil, caches: [String] = []) -> Program {
            Program(name: name, owners: [id], patterns: parts.map { "Library/Application Support/\(folder ?? name)/\($0)" }
                + ([id, "\(id).ShipIt"] + caches).map { "Library/Caches/\($0)" })
        }
        return [
            Program(name: "Claude Code", patterns: ["debug", "logs", "statsig", "todos", "image-cache"].map { ".claude/\($0)" } + ["Library/Caches/claude-cli-nodejs"]),
            app("Claude", "com.anthropic.claudefordesktop"),
            app("Codex", "com.openai.codex", caches: ["Codex"]),
            app("Cursor", "com.todesktop.230313mzl4w4u92"),
            app("Windsurf", "com.exafunction.windsurf"),
            app("Antigravity", "com.google.antigravity", caches: ["antigravity", "antigravity-updater"]),
            app("Antigravity IDE", "com.google.antigravity-ide"),
            Program(name: "opencode", patterns: [".cache/opencode", ".local/share/opencode/log"]),
            Program(name: "Hugging Face", patterns: [".cache/huggingface/xet"]),
        ]
    }()

    /// One folder or file, one row.
    struct Spot: Sendable {
        let pattern: String
        let group: Phrase
        let note: Phrase
        var name: String?
        var verdict = Verdict.review
        var owners: [String] = []
        /// Several versions lie side by side and only those nobody uses are offered.
        var isVersion = false
    }

    static var spots: [Spot] {
        let again: Phrase = "Yuklab olingan model, qayta yuklaş uzoq çöziladi"
        func version(_ pattern: String, _ name: String) -> Spot {
            Spot(pattern: pattern, group: caches, note: "Eski versiya, örniga yangisi kelgan", name: name, verdict: .safe, isVersion: true)
        }
        func model(_ pattern: String, _ name: String? = nil) -> Spot { Spot(pattern: pattern, group: models, note: again, name: name) }
        return [
            version(".local/share/claude/versions/[0-9]*", "Claude Code"),
            version("Library/Application Support/Claude/claude-code/[0-9]*", tr("Claude Code (Claude ilovasida)")),
            version("Library/Application Support/Claude/claude-code-vm/[0-9]*", tr("Claude Code (Cowork uçun)")),
            version(".local/share/cursor-agent/versions/[0-9]*", "Cursor Agent"),
            Spot(pattern: ".claude/file-history", group: caches, note: "Claude özgartirgan fayllarning avvalgi nusxalari, rewind uçun", name: tr("Claude Code: fayllar tarixi")),
            Spot(pattern: ".local/share/opencode/snapshot", group: caches, note: "opencode özgarişlarni qaytariş uçun saqlagan nusxalar", name: tr("opencode: fayllar tarixi")),
            Spot(pattern: ".codeium/ws-browser", group: caches, note: "Sinov brauzerlari, keyin qölda qayta yuklanadi", name: tr("Windsurf brauzeri"), owners: ["com.exafunction.windsurf"]),
            Spot(pattern: ".cache/codex-runtimes", group: models, note: "Codex işlatadigan dasturlar, kerak bölsa qayta yuklanadi", name: tr("Codex muhiti"), owners: ["com.openai.codex"]),
            model(".lmstudio/models/*/*"), model(".cache/lm-studio/models/*/*"),
            // Not the folder above: the sign-in to Hugging Face is a file in it.
            model(".cache/huggingface/hub/models--*"), model(".cache/huggingface/hub/datasets--*"),
            model(".cache/torch", tr("PyTorch modellari")), model(".cache/modelscope", tr("ModelScope modellari")), model(".cache/whisper", tr("Whisper modellari")),
            model("Library/Application Support/nomic.ai/GPT4All/*.gguf"),
        ]
    }

    /// Old chats of tools that keep them outside projects. Everything carrying one chat's id goes with it.
    static let chatPlaces: [(tool: String, patterns: [String])] = [
        ("Codex", [".codex/sessions/*/*/*/rollout-*", ".codex/archived_sessions/rollout-*"]),
        ("Windsurf", [".codeium/windsurf/cascade/\(uuid)*"]),
        ("Antigravity", ["conversations", "brain", "annotations", "browser_recordings"].map { ".gemini/antigravity/\($0)/\(uuid)*" }),
        ("Antigravity IDE", ["conversations", "brain", "annotations", "browser_recordings"].map { ".gemini/antigravity-ide/\($0)/\(uuid)*" }),
        ("Gemini CLI", [".gemini/tmp/*/chats/session-*"]),
        ("Copilot CLI", [".copilot/session-state/\(uuid)*"]),
    ]
    static let claudeChats = ".claude/projects/*/\(uuid)*.jsonl*"
    static let claudeHelpers = [".claude/projects/*/\(uuid)/subagents", ".claude/projects/*/\(uuid)/tool-results"]
    static var claudeScratch: String { "claude-\(getuid())/*/*" }
    static let ollamaModels = ".ollama/models", ollamaManifests = ".ollama/models/manifests/*/*/*/*", ollamaBlobs = ".ollama/models/blobs/sha256-*"
    static let machine = "Library/Application Support/Claude/vm_bundles/claudevm.bundle"
    /// The chats of Cowork and what ties them to this Mac. The rest of the machine is downloaded again.
    static let machineKeeps: Set<String> = ["sessiondata.img", "macAddress", "gvisorMacAddress", "machineIdentifier", "vmIP"]

    /// The only shapes a path of each sort may have, below the home folder or, for `scratch`, the temporary one.
    static func patterns(_ sort: Pieces.Sort) -> [String] {
        switch sort {
        case .chats: [claudeChats] + chatPlaces.flatMap(\.patterns)
        case .helpers: claudeHelpers
        case .scratch: [claudeScratch]
        case .cache: programs.flatMap(\.patterns)
        case .ollama: [ollamaManifests, ollamaBlobs]
        case .machine: ["\(machine)/*", "\(machine)/.*.origin"]
        }
    }

    /// Whether the disk map should lead from here to this section.
    public static func covers(_ path: String, home: String) -> Bool {
        let p = path + "/"
        return WorktreeScanner.isAgentMade(URL(filePath: p + "x")) || [".claude", ".codex", ".ollama", ".lmstudio", ".gemini", ".cache/huggingface", "Library/Application Support/Claude"].contains { p.hasPrefix("\(home)/\($0)/") }
    }

    /// Folders directly in `parent` that other sections leave alone.
    static func claimed(in parent: String) -> Set<String> {
        let depth = parent.split(separator: "/").count
        return Set((programs.flatMap(\.patterns) + spots.map(\.pattern)).filter { $0.hasPrefix(parent + "/") }.map { String($0.split(separator: "/")[depth]) })
    }

    // MARK: The gate

    static func spot(of url: URL, in w: Workspace) -> Spot? {
        guard let path = relative(url, to: w.home) else { return nil }
        return spots.first { Pattern.fits(path, $0.pattern) }
    }

    static func allows(_ url: URL, _ sort: Pieces.Sort, in w: Workspace) -> Bool {
        guard let path = relative(url, to: sort == .scratch ? w.temporary : w.home), patterns(sort).contains(where: { Pattern.fits(path, $0) }) else { return false }
        return sort != .machine || !machineKeeps.contains(url.lastPathComponent)
    }

    /// nil when a link on the way leads elsewhere.
    private static func relative(_ url: URL, to base: URL) -> String? {
        let path = SafetyGuard.canonical(url).path, root = Workspace.real(base).path + "/"
        return path == url.path && path.hasPrefix(root) ? String(path.dropFirst(root.count)) : nil
    }

    // MARK: Looking

    public func scan(progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress), names = projectNames(), live = liveSessions()
        async let folders = folders(meter), programs = programs(meter), models = ollama(meter), machine = coworkMachine(meter)
        async let chats = rows(.chats, names, live, meter), helpers = rows(.helpers, names, live, meter), scratch = rows(.scratch, names, live, meter)
        return try await (folders + programs + models + machine + chats + helpers + scratch).sorted { $0.size > $1.size }
    }

    private func list(_ pattern: String) -> [String] { Pattern.list(pattern, in: workspace.home) }

    private func isOpen(_ owners: [String]) -> Bool { !runningApps.isDisjoint(with: owners) }
    private static let closeFirst: Phrase = "Ilova hozir oçiq, avval yoping", busy: Phrase = "Hozir işlatilmoqda, işi tugagaç tozalang"

    private func item(_ url: URL, _ kind: CleanItem.Kind, _ name: String, _ group: Phrase, _ note: Phrase, _ size: Int64, _ newest: Date,
                      _ verdict: Verdict, warning: Phrase? = nil, _ meter: ProgressMeter) -> CleanItem {
        meter.note(path: url.path, bytes: size, items: 1)
        let verdict = warning == nil ? verdict : .review
        return CleanItem(url: url, kind: kind, name: name, group: group, note: warning ?? note, size: size,
                         lastUsed: newest == .distantPast ? nil : newest, verdict: verdict, preselected: verdict == .safe)
    }

    private func folders(_ meter: ProgressMeter) async throws -> [CleanItem] {
        let jobs = Self.spots.flatMap { spot in unused(list(spot.pattern), of: spot).map { ($0, spot) } }, open = OpenFiles.now()
        return try await concurrentMap(jobs) { path, spot -> CleanItem? in
            let url = URL(filePath: path), measure = try TreeWalker.measure(url)
            guard measure.size >= Self.smallest else { return nil }
            return item(url, .agent, Self.name(url, spot), spot.group, spot.note, measure.size, measure.newest, spot.verdict,
                        warning: isOpen(spot.owners) ? Self.closeFirst : open.touch(url) ? Self.busy : nil, meter)
        }.compactMap { $0 }
    }

    private static func name(_ url: URL, _ spot: Spot) -> String {
        let last = url.lastPathComponent
        if spot.isVersion { return "\(spot.name ?? "") \(last)" }
        if let name = spot.name { return name }
        // "models--Qwen--Qwen3-8B" is Qwen/Qwen3-8B.
        for head in ["models--", "datasets--"] where last.hasPrefix(head) { return String(last.dropFirst(head.count)).replacing("--", with: "/") }
        return spot.pattern.hasSuffix("/*/*") ? "\(url.deletingLastPathComponent().lastPathComponent)/\(last)" : last
    }

    /// Leaves out the newest version, the one the `claude` command starts, one that is running, and any that came these days.
    private func unused(_ paths: [String], of spot: Spot) -> [String] {
        guard spot.isVersion else { return paths }
        let sorted = paths.sorted { ($0 as NSString).lastPathComponent.compare(($1 as NSString).lastPathComponent, options: .numeric) == .orderedAscending }
        let commands = ["claude", "cursor-agent", "agent"].map { Workspace.real(workspace.home.appending(path: ".local/bin/\($0)")).path }
        let open = OpenFiles.now()
        return sorted.dropLast().filter { path in
            !commands.contains { $0 == path || $0.hasPrefix(path + "/") } && !open.touch(URL(filePath: path)) && Self.age(Self.changed(path)) > Self.oldScratch
        }
    }

    private static func row(of program: Program) -> String { "/agents/cache/\(program.name)" }

    private func programs(_ meter: ProgressMeter) async throws -> [CleanItem] {
        let open = OpenFiles.now()
        return try await concurrentMap(Self.programs) { program -> CleanItem? in
            let found = try program.patterns.flatMap(list).map { ($0, try TreeWalker.measure(URL(filePath: $0))) }
            let size = found.reduce(0) { $0 + $1.1.size }
            guard size >= Self.smallest, let biggest = found.max(by: { $0.1.size < $1.1.size }) else { return nil }
            let warning = isOpen(program.owners) ? Self.closeFirst : found.contains { open.touch(URL(filePath: $0.0)) } ? Self.busy : nil
            return item(URL(filePath: biggest.0), .pieces(Pieces(.cache, id: Self.row(of: program), found.map { .init(path: $0.0, size: $0.1.size) })),
                        tr("\(program.name) keşi"), Self.caches, "\(program.name) özi qayta yaratadi", size, found.map(\.1.newest).max() ?? .distantPast, .safe, warning: warning, meter)
        }.compactMap { $0 }
    }

    // MARK: Chats, helpers and temporary files

    /// What belongs to one chat.
    private struct Unit { var row: String, name: String, folder: String, chat: String?, paths: [String] = [], witnesses: [String] = [] }
    private struct Judged: Sendable { var row: String, name: String, folder: String, pieces: [Pieces.Piece], newest: Date, hasRepository: Bool }

    private func units(_ sort: Pieces.Sort, _ names: [String: Project]) -> [Unit] {
        var out: [String: Unit] = [:]
        func add(_ path: String, key: String, _ make: @autoclosure () -> Unit) { out[key, default: make()].paths.append(path) }
        func claude(_ slug: String, chat: String?) -> Unit {
            let p = names[slug] ?? guess(slug)
            return Unit(row: p.id, name: p.name.isEmpty ? "Claude Code" : "Claude Code: \(p.name)", folder: p.folder, chat: chat)
        }
        switch sort {
        case .chats:
            for path in list(Self.claudeChats) {
                let parts = path.split(separator: "/").suffix(2).map(String.init), chat = String(parts[1].prefix(36))
                add(path, key: parts[0] + chat, claude(parts[0], chat: chat))
            }
            for place in Self.chatPlaces {
                for path in place.patterns.flatMap(list) {
                    let name = (path as NSString).lastPathComponent, chat = Pattern.fits(name, Self.uuid + "*") ? String(name.prefix(36)) : path
                    add(path, key: place.tool + chat, Unit(row: place.tool, name: place.tool, folder: (path as NSString).deletingLastPathComponent, chat: nil))
                }
            }
        case .helpers:
            for path in Self.claudeHelpers.flatMap(list) {
                let parts = path.split(separator: "/").suffix(3).map(String.init), key = parts[0] + parts[1]
                add(path, key: key, claude(parts[0], chat: parts[1]))
                out[key]?.witnesses = [(path as NSString).deletingLastPathComponent + ".jsonl"]
            }
        case .scratch:
            for path in Pattern.list(Self.claudeScratch, in: workspace.temporary) {
                var st = stat()
                guard lstat(path, &st) == 0, st.st_uid == getuid(), (st.st_mode & S_IFMT) == S_IFDIR else { continue }
                let parts = path.split(separator: "/").suffix(2).map(String.init)
                var unit = claude(parts[0], chat: parts[1])
                unit.folder = (path as NSString).deletingLastPathComponent
                add(path, key: path, unit)
            }
        case .cache, .ollama, .machine: break
        }
        return Array(out.values)
    }

    /// Measures the chats and leaves out those that are open now or changed lately.
    private func judge(_ units: [Unit], _ sort: Pieces.Sort, _ live: Set<String>, _ meter: ProgressMeter?) async throws -> [Judged] {
        let least = switch sort { case .chats: Self.oldChat; case .helpers: Self.oldHelper; default: Self.freshScratch }
        // The quick look comes first: most chats are ruled out by one date.
        let possible = units.filter { u in !(u.chat.map(live.contains) ?? false) && (u.paths + u.witnesses).allSatisfy { Self.age(Self.changed($0)) > least } }
        let open = OpenFiles.now()
        return try await concurrentMap(possible) { u -> Judged? in
            var pieces: [Pieces.Piece] = [], newest = u.witnesses.map(Self.changed).max() ?? .distantPast, nested = false
            for path in u.paths {
                let m = try TreeWalker.measure(URL(filePath: path))
                pieces.append(.init(path: path, size: m.size))
                newest = max(newest, m.newest)
                nested = nested || !m.nestedRepositories.isEmpty
            }
            if newest == .distantPast { newest = u.paths.map(Self.changed).max() ?? .distantPast }
            meter?.note(path: u.folder)
            guard Self.age(newest) > least, !u.paths.contains(where: { open.touch(URL(filePath: $0)) }) else { return nil }
            return Judged(row: u.row, name: u.name, folder: u.folder, pieces: pieces, newest: newest, hasRepository: nested)
        }.compactMap { $0 }
    }

    private func rows(_ sort: Pieces.Sort, _ names: [String: Project], _ live: Set<String>, _ meter: ProgressMeter) async throws -> [CleanItem] {
        let judged = try await judge(units(sort, names), sort, live, meter)
        guard sort == .scratch else { return group(judged, sort, .review, meter) }
        // Temporary files nobody touched for days go first. A repository among them may hold work, so it waits for the person.
        let plain = judged.filter { !$0.hasRepository }, isOld: (Judged) -> Bool = { Self.age($0.newest) > Self.oldScratch }
        return group(plain.filter(isOld), sort, .safe, meter) + group(plain.filter { !isOld($0) }, sort, .review, meter)
            + group(judged.filter(\.hasRepository), sort, .review, meter)
    }

    private func group(_ judged: [Judged], _ sort: Pieces.Sort, _ verdict: Verdict, _ meter: ProgressMeter) -> [CleanItem] {
        func size(_ j: [Judged]) -> Int64 { j.reduce(0) { $0 + $1.pieces.reduce(0) { $0 + $1.size } } }
        func row(_ id: String, _ name: String, _ all: [Judged]) -> CleanItem {
            let count = all.count, newest = all.map(\.newest).max() ?? .distantPast
            let note: Phrase = switch sort {
            case .chats: "\(count) ta suhbat, 30 kundan beri tegilmagan. Öçsa, qaytib kirib bölmaydi"
            case .helpers: "\(count) ta suhbatdan. Suhbatlarning özi joyida qoladi"
            default: verdict == .safe ? "\(count) ta suhbatdan qolgan, kamida 3 kundan beri tegilmagan" : all.contains(where: \.hasRepository) ? "Içida repozitoriy bor, avval körib çiqing" : "Yaqinda işlatilgan, suhbat davom etayotgan bölişi mumkin"
            }
            let title = switch sort { case .chats: Self.chats; case .helpers: Self.helpers; default: Self.scratch }
            return item(URL(filePath: all.max { size([$0]) < size([$1]) }!.folder), .pieces(Pieces(sort, id: "/agents/\(sort.rawValue)/\(verdict)\(all.contains(where: \.hasRepository) ? "/repository" : "")/\(id)", all.flatMap(\.pieces))),
                        name, title, note, size(all), newest, verdict, meter)
        }
        let projects = Dictionary(grouping: judged, by: \.row)
        // Whatever needs a look of its own is never put together with others.
        let small = judged.contains(where: \.hasRepository) ? [:] : projects.filter { size($0.value) < Self.smallProject }
        var out = projects.filter { small.count < 2 || small[$0.key] == nil }.map { row($0.key, $0.value[0].name, $0.value) }
        if small.count >= 2 { out.append(row("*", tr("Boşqa \(small.count) ta loyiha"), small.values.flatMap { $0 })) }
        return out.filter { $0.size >= Self.smallest }
    }

    // MARK: Projects

    struct Project: Sendable { var id: String, name: String, folder: String }

    /// Claude Code names a folder after the project's path with every sign replaced, so the path itself is read from a chat.
    /// Chats held in a worktree belong to the project the worktree is from.
    func projectNames() -> [String: Project] {
        var out: [String: Project] = [:]
        for folder in list(".claude/projects/*") {
            let slug = (folder as NSString).lastPathComponent
            let chat = Pattern.list("\(Self.uuid)*.jsonl", in: URL(filePath: folder)).first
            guard let chat, let file = FileHandle(forReadingAtPath: chat), let data = try? file.read(upToCount: 65_536),
                  let match = String(decoding: data, as: UTF8.self).firstMatch(of: /"cwd":"((?:[^"\\]|\\.)*)"/),
                  let path = try? JSONDecoder().decode(String.self, from: Data("\"\(match.1)\"".utf8)) else { out[slug] = guess(slug); continue }
            let root = WorktreeScanner.project(of: path)
            out[slug] = Project(id: root, name: root == workspace.home.path ? tr("uy papkasi") : (root as NSString).lastPathComponent, folder: folder)
        }
        return out
    }

    /// For a project whose chats are gone.
    private func guess(_ slug: String) -> Project {
        // A path always starts with a sign. Newer versions put temporary files under "s", which names no project.
        let own = slug.hasPrefix("-") ? slug.components(separatedBy: "--claude-worktrees-")[0] : "", home = Self.slug(workspace.home.path)
        let name = own.hasPrefix(home + "-") ? String(own.dropFirst(home.count + 1)) : own == home ? tr("uy papkasi") : own
        return Project(id: own, name: name, folder: workspace.home.appending(path: ".claude/projects/\(slug)").path)
    }

    static func slug(_ path: String) -> String { String(path.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }) }

    /// Chats that a running Claude Code has open, however long ago somebody wrote in them.
    private func liveSessions() -> Set<String> {
        struct Session: Decodable { var pid: Int32, sessionId: String }
        return Set(list(".claude/sessions/*.json").compactMap { path in
            guard let data = FileManager.default.contents(atPath: path), let s = try? JSONDecoder().decode(Session.self, from: data) else { return nil }
            return kill(s.pid, 0) == 0 || errno == EPERM ? s.sessionId : nil
        })
    }

    private static func changed(_ path: String) -> Date {
        var st = stat()
        return lstat(path, &st) == 0 ? Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec)) : .distantPast
    }
    private static func age(_ date: Date) -> Double { Date().timeIntervalSince(date) / 86_400 }

    // MARK: Models and machines

    /// Ollama cuts models into pieces that several of them can share. Only what no other model needs goes with one.
    private func ollama(_ meter: ProgressMeter?) async throws -> [CleanItem] {
        struct Manifest: Decodable { struct Layer: Decodable { var digest: String }; var config: Layer?, layers: [Layer] }
        var models: [(names: [String], manifests: [String], blobs: Set<String>)] = []
        for path in list(Self.ollamaManifests) {
            guard let data = FileManager.default.contents(atPath: path) else { continue }
            // One that cannot be read may need any of the pieces.
            guard let m = try? JSONDecoder().decode(Manifest.self, from: data) else { return [] }
            let blobs = Set((m.layers + [m.config].compactMap { $0 }).map { $0.digest.replacing(":", with: "-") }), parts = path.split(separator: "/").suffix(3).map(String.init)
            let name = (parts[0] == "library" ? "" : parts[0] + "/") + parts[1] + ":" + parts[2]
            // Two names of one model go together, or neither would ever free anything.
            if let i = models.firstIndex(where: { $0.blobs == blobs }) { models[i].names.append(name); models[i].manifests.append(path) } else { models.append(([name], [path], blobs)) }
        }
        let folder = workspace.home.appending(path: Self.ollamaModels), open = OpenFiles.now()
        return models.enumerated().compactMap { i, model in
            let others = models.enumerated().reduce(into: Set<String>()) { if $1.offset != i { $0.formUnion($1.element.blobs) } }
            let paths = model.manifests + model.blobs.subtracting(others).sorted().map { folder.appending(path: "blobs/\($0)").path }
            let pieces = paths.compactMap { path -> Pieces.Piece? in
                guard let m = try? TreeWalker.measure(URL(filePath: path)), m.size > 0 else { return nil }
                return .init(path: path, size: m.size)
            }
            let size = pieces.reduce(0) { $0 + $1.size }
            guard size >= Self.smallest, let first = model.manifests.first else { return nil }
            let busy = pieces.contains { open.touch(URL(filePath: $0.path)) }
            let row = CleanItem(url: URL(filePath: first), kind: .pieces(Pieces(.ollama, id: "/agents/ollama/\(model.names[0])", pieces)), name: "Ollama: \(model.names.joined(separator: ", "))", group: Self.models,
                                note: busy ? Self.busy : "Yuklab olingan model, qayta yuklaş uzoq çöziladi", size: size, lastUsed: Self.changed(first), verdict: .review)
            meter?.note(path: first, bytes: size, items: 1)
            return row
        }
    }

    /// The Linux machine Claude downloads for Cowork. Its chats are a separate file, and that one stays.
    private func coworkMachine(_ meter: ProgressMeter) async throws -> [CleanItem] {
        let found = Self.patterns(.machine).flatMap(list).filter { !Self.machineKeeps.contains(($0 as NSString).lastPathComponent) }
        let pieces = try found.map { Pieces.Piece(path: $0, size: try TreeWalker.measure(URL(filePath: $0)).size) }, size = pieces.reduce(0) { $0 + $1.size }
        guard size >= Self.smallest else { return [] }
        let app = isOpen(Self.claudeApp)
        return [item(workspace.home.appending(path: Self.machine), .pieces(Pieces(.machine, id: "/agents/machine/claude", pieces)), tr("Claude Cowork muhiti"), Self.models,
                     "Suhbatlar joyida qoladi. Cowork oçilsa, taxminan 2 GB qayta yuklanadi", size, found.map(Self.changed).max() ?? .distantPast, .review,
                     warning: app ? Self.closeFirst : nil, meter)]
    }
    private static let claudeApp = ["com.anthropic.claudefordesktop"]

    // MARK: Right before removal

    /// A single folder: its program is closed, nothing reads it, and a version is still not the one in use.
    func confirm(_ url: URL) throws {
        guard let spot = Self.spot(of: url, in: workspace) else { throw SafetyError.outsideAllowedArea }
        if isOpen(spot.owners) { throw SafetyError.appIsRunning }
        if OpenFiles.now().touch(url) { throw SafetyError.inUse }
        if spot.isVersion, !unused(list(spot.pattern), of: spot).contains(url.path) { throw SafetyError.inUse }
    }

    /// The pieces that may still go. A chat somebody came back to after the scan is left out.
    func confirm(_ pieces: Pieces) async throws -> [Pieces.Piece] {
        var left = pieces.parts
        switch pieces.sort {
        case .chats, .helpers, .scratch:
            let wanted = Set(left.map(\.path)), units = units(pieces.sort, [:]).filter { !wanted.isDisjoint(with: $0.paths) }
            let valid = Set(try await judge(units, pieces.sort, liveSessions(), nil).flatMap { $0.pieces.map(\.path) })
            left.removeAll { !valid.contains($0.path) }
        case .cache, .machine:
            let owners = pieces.sort == .machine ? Self.claudeApp : Self.programs.first { Self.row(of: $0) == pieces.id }?.owners ?? []
            if isOpen(owners) { throw SafetyError.appIsRunning }
            let open = OpenFiles.now()
            if left.contains(where: { open.touch(URL(filePath: $0.path)) }) { throw SafetyError.inUse }
        case .ollama:
            // A model downloaded meanwhile may need the same pieces.
            let now = try await ollama(nil).first { $0.id == pieces.id }
            guard case .pieces(let fresh) = now?.kind else { throw SafetyError.missing }
            if now?.note == Self.busy { throw SafetyError.inUse }
            guard Set(left.map(\.path)).isSubset(of: fresh.parts.map(\.path)) else { throw SafetyError.changedSinceScan("boşqa model ham şu fayllardan foydalanadi") }
        }
        var st = stat()
        left.removeAll { lstat($0.path, &st) != 0 }
        guard !left.isEmpty else { throw pieces.parts.contains { lstat($0.path, &st) == 0 } ? SafetyError.inUse : SafetyError.missing }
        return left
    }
}

/// Many files of one sort that make one row and go together.
public struct Pieces: Sendable, Equatable, Codable {
    public enum Sort: String, Sendable, Codable { case chats, helpers, scratch, cache, ollama, machine }
    struct Piece: Sendable, Equatable, Codable { var path: String, size: Int64 }
    public let sort: Sort
    public let id: String
    let parts: [Piece]
    public var count: Int { parts.count }
    init(_ sort: Sort, id: String, _ parts: [Piece]) { self.sort = sort; self.id = id; self.parts = parts }
}

/// Shell patterns, in which `*` never crosses a folder and never stands for a hidden name.
enum Pattern {
    static func fits(_ path: String, _ pattern: String) -> Bool { fnmatch(pattern, path, FNM_PATHNAME | FNM_PERIOD) == 0 }

    /// Everything that matches below `base`, links left out: one means the person keeps that thing somewhere else on purpose.
    static func list(_ pattern: String, in base: URL) -> [String] {
        let root = base.path.reduce(into: "") { if "\\*?[]{}~".contains($1) { $0 += "\\" }; $0.append($1) }
        var found = glob_t()
        defer { globfree(&found) }
        guard glob("\(root)/\(pattern)", GLOB_NOSORT, nil, &found) == 0 else { return [] }
        return (0..<Int(found.gl_pathc)).compactMap { i in
            guard let c = found.gl_pathv[i] else { return nil }
            var st = stat()
            guard lstat(c, &st) == 0, (st.st_mode & S_IFMT) != S_IFLNK else { return nil }
            return String(cString: c)
        }
    }
}

/// The kinds of things on the AI agents screen, which can be looked at one at a time.
public enum AgentFamily: CaseIterable, Sendable {
    case worktrees, chats, scratch, caches, models

    public static func of(_ item: CleanItem) -> AgentFamily {
        switch item.group {
        case AgentScanner.chats, AgentScanner.helpers: .chats
        case AgentScanner.scratch: .scratch
        case AgentScanner.caches: .caches
        case AgentScanner.models: .models
        default: .worktrees
        }
    }
    public var title: String {
        switch self {
        case .worktrees: tr("Loyiha nusxalari")
        case .chats: tr("Suhbatlar")
        case .scratch: tr("Vaqtinça")
        case .caches: tr("Keş")
        case .models: tr("Modellar")
        }
    }
}
