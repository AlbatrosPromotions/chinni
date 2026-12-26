import Darwin
import Foundation

/// A developer's tool at work, named the way its user would name it.
public enum Tool: String, Sendable, CaseIterable {
    case claude, codex, cursor, node, vite, next, nuxt, expo, php, python, ruby, java, gradle, go, cargo, swift, xcode, docker, database, shell, other
    public var title: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .cursor: "Cursor"
        case .node: "Node"
        case .vite: "Vite"
        case .next: "Next.js"
        case .nuxt: "Nuxt"
        case .expo: "Expo"
        case .php: "PHP"
        case .python: "Python"
        case .ruby: "Ruby"
        case .java: "Java"
        case .gradle: "Gradle"
        case .go: "Go"
        case .cargo: "Rust"
        case .swift: "Swift"
        case .xcode: "Xcode"
        case .docker: "Docker"
        case .database: "Baza"
        case .shell: "Terminal"
        case .other: ""
        }
    }

    /// Tools that answer on a port because somebody wanted them to.
    var serves: Bool { ![.claude, .codex, .cursor, .shell, .swift, .xcode, .cargo, .other].contains(self) }

    /// `words` are what it was started with.
    static func of(name: String, path: String, words: @autoclosure () -> [String]) -> Tool {
        let n = name.lowercased()
        // With a capital letter it is the app with windows, another program.
        if name == "claude" || path.contains("/claude/versions/") || path.contains("/claude-code/") { return .claude }
        if n == "codex" { return .codex }
        // macOS has a CursorUIViewService of its own.
        if n == "cursor" || n.hasPrefix("cursor ") || n.hasPrefix("cursor-") { return .cursor }
        if ["zsh", "bash", "sh", "fish", "login", "tmux"].contains(n) { return .shell }
        if n.hasPrefix("swift") || n == "sourcekit-lsp" { return .swift }
        if n.hasPrefix("xc") || n == "xcodebuild" || n == "clang" || n == "ld" || n == "ibtoold" || n == "actool" { return .xcode }
        if ["postgres", "mysqld", "mariadbd", "redis-server", "mongod", "valkey-server"].contains(n) { return .database }
        if n.contains("docker") || n.hasPrefix("com.docker") || n == "orbstack helper" || n == "colima" || n == "limactl" { return .docker }
        if n.hasPrefix("php") { return .php }
        if n.hasPrefix("ruby") { return .ruby }
        if n == "cargo" || n == "rustc" { return .cargo }
        if n == "go" { return .go }
        if n.hasPrefix("python") { return .python }
        if n == "java" || n == "kotlin" { return words().contains { $0.contains("gradle") } ? .gradle : .java }
        if ["node", "bun", "deno", "esbuild", "npm", "pnpm", "yarn"].contains(n) {
            for w in words().dropFirst() {
                let last = (w as NSString).lastPathComponent
                if last.hasPrefix("claude") || w.contains("claude-code") { return .claude }
                if last.hasPrefix("codex") { return .codex }
                if last.hasPrefix("vite") || w.contains("/vite/") { return .vite }
                if last == "next" || w.contains("/next/dist/") { return .next }
                if last.hasPrefix("nuxt") || w.contains("/nuxt/bin/") { return .nuxt }
                if last == "expo" || w.contains("/@expo/") || last == "metro" { return .expo }
            }
            return .node
        }
        return .other
    }
}

/// A port somebody can knock on, and who answers.
public struct Listener: Sendable, Equatable, Identifiable {
    public var id: String { "\(process.pid):\(port)" }
    public var port: Int
    public var process: Running.ID
    public var tool: Tool
    public var name: String
    /// nil when it was not started in a project.
    public var project: String?
    public var started: Date
    public var memory: Int64
    /// Somebody is connected right now.
    public var isUsed: Bool
    /// Only this Mac can reach it.
    public var isLocal: Bool
    /// Who starts it again when it ends.
    public enum Keeper: Sendable, Equatable {
        case nobody
        /// It is one of the person's login items, so macOS does, now or at the next login.
        case macOS
        /// Another program that is a login item itself.
        case another
    }
    public var keeper = Keeper.nobody
    /// The local address that Herd or Valet passes on to this port, such as `shop.test`.
    public var site: String?
    /// Started long ago and nobody is connected.
    public func isIdle(now: Date = .now) -> Bool { !isUsed && now.timeIntervalSince(started) > 86_400 }
    /// Idle, and by the look of it nobody will miss it. A database may be what several sites wait for,
    /// and a server that starts with the Mac or stands behind a local address was set up on purpose.
    public func isForgotten(now: Date = .now) -> Bool {
        isIdle(now: now) && tool != .database && tool != .docker && keeper == .nobody && site == nil
    }
    public init(port: Int, process: Running.ID, tool: Tool, name: String, project: String?, started: Date, memory: Int64, isUsed: Bool, isLocal: Bool) {
        self.port = port; self.process = process; self.tool = tool; self.name = name; self.project = project
        self.started = started; self.memory = memory; self.isUsed = isUsed; self.isLocal = isLocal
    }
}

/// What one project keeps running.
public struct Bench: Sendable, Equatable, Identifiable {
    public var id: String { folder }
    /// The repository, or a made-up address such as `simulators`.
    public var folder: String
    public var name: String
    public var cpu: Double
    public var memory: Int64
    /// Claude Code sessions in it.
    public var sessions: Int
    /// Worktrees with something running, the main folder not counted.
    public var worktrees: Int
    /// The rest, by weight.
    public var tools: [Part]
    public struct Part: Sendable, Equatable {
        public var tool: Tool, count: Int, memory: Int64, cpu: Double
        /// The outermost ones; their helpers go with them.
        public var heads: [Running.ID]
        public init(tool: Tool, count: Int, memory: Int64, cpu: Double, heads: [Running.ID] = []) {
            self.tool = tool; self.count = count; self.memory = memory; self.cpu = cpu; self.heads = heads
        }
    }
    public init(folder: String, name: String, cpu: Double, memory: Int64, sessions: Int, worktrees: Int, tools: [Part]) {
        self.folder = folder; self.name = name; self.cpu = cpu; self.memory = memory; self.sessions = sessions; self.worktrees = worktrees; self.tools = tools
    }
    public static let simulators = "simulators", containers = "containers"
}

/// Finds which project every tool belongs to. One queue owns it.
final class Workshop {
    struct Role { var tool: Tool; var project: String? }
    struct Place: Equatable { var repository: String; var worktree: String? }
    private var places: [String: Place?] = [:]
    private var tools: [Running.ID: Tool] = [:]
    private var folders: [Running.ID: (at: TimeInterval, place: Place?)] = [:]
    private let home = FileManager.default.homeDirectoryForCurrentUser.path

    private let keepers = Keepers()

    /// `rate` is the share of one core each process uses.
    func look(_ all: [Running], rate: [Running.ID: Double]) -> (benches: [Bench], listeners: [Listener], roles: [pid_t: Role]) {
        let mine = all.filter(\.isMine)
        let now = ProcessInfo.processInfo.systemUptime
        var placed: [Running.ID: Place] = [:]
        let byPid = Dictionary(mine.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
        var freshFolders: [Running.ID: (at: TimeInterval, place: Place?)] = [:], freshTools: [Running.ID: Tool] = [:]
        for p in mine {
            // A shell walks about, but slowly enough for a look every ten seconds.
            var f = folders[p.id]
            if f == nil || now - f!.at > 10 { f = (now, ProcessTable.folder(of: p.pid).flatMap(place)) }
            freshFolders[p.id] = f
            if let place = f?.place { placed[p.id] = place }
        }
        folders = freshFolders
        // A helper that moved elsewhere still belongs to whoever started it.
        func inherited(_ p: Running) -> Place? {
            var q = p, steps = 0
            while steps < 12 {
                if let place = placed[q.id] { return place }
                guard q.parent > 1, let up = byPid[q.parent], up.id.start <= q.id.start else { return nil }
                q = up; steps += 1
            }
            return nil
        }
        var groups: [String: [(Running, Tool, String?)]] = [:]
        for p in mine {
            let tool = tools[p.id] ?? Tool.of(name: p.name, path: p.path, words: ProcessTable.words(of: p.pid))
            freshTools[p.id] = tool
            if let place = inherited(p) { groups[place.repository, default: []].append((p, tool, place.worktree)) }
            else if p.path.contains("/CoreSimulator/") || Program.showsSimulators(p.name) { groups[Bench.simulators, default: []].append((p, tool, nil)) }
            else if tool == .docker || p.path.contains("com.apple.Virtualization.VirtualMachine") { groups[Bench.containers, default: []].append((p, tool, nil)) }
        }
        tools = freshTools

        let benches = groups.map { folder, list -> Bench in
            var parts: [Tool: Bench.Part] = [:]
            for (p, tool, _) in list {
                parts[tool, default: .init(tool: tool, count: 0, memory: 0, cpu: 0)].count += 1
                parts[tool]!.memory += p.memory
                parts[tool]!.cpu += rate[p.id] ?? 0
                if byPid[p.parent].flatMap({ freshTools[$0.id] }) != tool { parts[tool]!.heads.append(p.id) }
            }
            return Bench(folder: folder, name: (folder as NSString).lastPathComponent,
                         cpu: list.reduce(0) { $0 + (rate[$1.0.id] ?? 0) }, memory: list.reduce(0) { $0 + $1.0.memory },
                         // A session starts helpers of the same name; only the outermost counts.
                         sessions: list.filter { p, t, _ in t == .claude && byPid[p.parent].flatMap { freshTools[$0.id] } != .claude }.count,
                         worktrees: Set(list.compactMap(\.2)).count,
                         tools: parts.values.sorted { $0.memory > $1.memory })
        }
        // An empty shell left in a folder is not work.
        .filter { $0.memory > 20_000_000 || $0.sessions > 0 }
        .sorted { $0.memory > $1.memory }

        let knocked = Self.ports(mine)
        keepers.refresh(for: Set(knocked.map(\.pid)), now: now)
        let listeners = knocked.compactMap { found -> Listener? in
            guard let p = byPid[found.pid], let tool = freshTools[p.id] else { return nil }
            let place = inherited(p)
            // Apps and agents talk to themselves through ports all day; only servers are worth a line.
            // From 49152 up macOS hands out ports by itself, so nobody chose those.
            guard found.port < 49_152, tool.serves || p.name == "nginx" || (place != nil && tool == .other) else { return nil }
            var l = Listener(port: found.port, process: p.id, tool: tool, name: p.name, project: place.map { ($0.repository as NSString).lastPathComponent },
                             started: p.started, memory: p.memory, isUsed: found.isUsed, isLocal: found.isLocal)
            l.keeper = keepers.keeper(of: p, among: byPid)
            l.site = keepers.sites[found.port]
            return l
        }
        var roles = self.roles(mine)
        for p in mine where roles[p.pid] != nil { roles[p.pid]!.project = inherited(p).map { ($0.repository as NSString).lastPathComponent } }
        return (benches, listeners.sorted { ($0.port, $0.process.pid) < ($1.port, $1.process.pid) }, roles)
    }

    /// Which programs are a developer's tools.
    func roles(_ mine: [Running]) -> [pid_t: Role] {
        var out: [pid_t: Role] = [:]
        if tools.count > mine.count * 2 { let alive = Set(mine.map(\.id)); tools = tools.filter { alive.contains($0.key) } }
        for p in mine {
            let tool = tools[p.id] ?? Tool.of(name: p.name, path: p.path, words: ProcessTable.words(of: p.pid))
            tools[p.id] = tool
            if tool != .other, tool != .shell { out[p.pid] = Role(tool: tool) }
        }
        return out
    }

    // MARK: Projects

    private func place(_ folder: String) -> Place? {
        guard Self.isWork(folder, home: home) else { return nil }
        if let known = places[folder] { return known }
        let found = Self.place(folder, home: home)
        if places.count > 4000 { places.removeAll() }
        places[folder] = found
        return found
    }

    /// Repositories that belong to installed tools (Homebrew, a shell theme) are nobody's project.
    static func isWork(_ folder: String, home: String) -> Bool {
        if folder.hasPrefix("/Volumes/") { return true }
        guard folder.hasPrefix(home + "/") else { return false }
        let first = folder.dropFirst(home.count + 1).prefix { $0 != "/" }
        return !first.hasPrefix(".") && first != "Library"
    }

    /// Goes up to the nearest repository. A worktree is counted with the repository it came from.
    static func place(_ folder: String, home: String) -> Place? {
        var at = folder
        let files = FileManager.default
        while at != "/", at != home, !at.isEmpty {
            var isFolder: ObjCBool = false
            let git = at + "/.git"
            if files.fileExists(atPath: git, isDirectory: &isFolder) {
                if isFolder.boolValue { return Place(repository: at, worktree: nil) }
                // Claude keeps its worktrees inside the repository, so the path alone tells.
                if let r = at.range(of: "/.claude/worktrees/") { return Place(repository: String(at[..<r.lowerBound]), worktree: at) }
                // "gitdir: /path/to/repo/.git/worktrees/name". Opening a file in these folders would make macOS ask the person.
                if !["Desktop", "Documents", "Downloads", "Library/Mobile Documents"].contains(where: { at.hasPrefix(home + "/" + $0 + "/") }),
                   let line = try? String(contentsOfFile: git, encoding: .utf8), let r = line.range(of: "/.git/worktrees/"), line.hasPrefix("gitdir: ") {
                    return Place(repository: String(line[line.index(line.startIndex, offsetBy: 8)..<r.lowerBound]), worktree: at)
                }
                return Place(repository: at, worktree: nil)
            }
            at = (at as NSString).deletingLastPathComponent
        }
        return nil
    }

    // MARK: Ports

    private struct Found { var pid: pid_t, port: Int, isUsed: Bool, isLocal: Bool }

    private static func ports(_ mine: [Running]) -> [Found] {
        var open: [String: Found] = [:], busy: Set<Int> = []
        let each = MemoryLayout<proc_fdinfo>.stride
        var list = [proc_fdinfo](repeating: proc_fdinfo(), count: 512)
        for p in mine {
            let need = Int(proc_pidinfo(p.pid, PROC_PIDLISTFDS, 0, nil, 0)) / each
            if need > list.count { list = [proc_fdinfo](repeating: proc_fdinfo(), count: need + 64) }
            let n = Int(proc_pidinfo(p.pid, PROC_PIDLISTFDS, 0, &list, Int32(list.count * each))) / each
            for fd in list.prefix(max(0, n)) where fd.proc_fdtype == PROX_FDTYPE_SOCKET {
                var s = socket_fdinfo()
                let size = Int32(MemoryLayout<socket_fdinfo>.size)
                guard proc_pidfdinfo(p.pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &s, size) == size, s.psi.soi_kind == SOCKINFO_TCP else { continue }
                let tcp = s.psi.soi_proto.pri_tcp, port = Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport)))
                if tcp.tcpsi_state == TSI_S_LISTEN {
                    let v4 = tcp.tcpsi_ini.insi_vflag & UInt8(INI_IPV4) != 0
                    let local = v4 ? tcp.tcpsi_ini.insi_laddr.ina_46.i46a_addr4.s_addr == UInt32(INADDR_LOOPBACK).bigEndian
                        : withUnsafeBytes(of: tcp.tcpsi_ini.insi_laddr.ina_6) { $0.dropLast().allSatisfy { $0 == 0 } && $0.last == 1 }
                    // The same port on IPv4 and IPv6, or shared by workers of one server, is one door.
                    let key = "\(p.pid):\(port)"
                    open[key] = Found(pid: p.pid, port: port, isUsed: false, isLocal: local && open[key]?.isLocal != false)
                } else if tcp.tcpsi_state == TSI_S_ESTABLISHED { busy.insert(port) }
            }
        }
        var byPort: [Int: Found] = [:]
        for f in open.values.sorted(by: { $0.pid < $1.pid }) where byPort[f.port] == nil { byPort[f.port] = f }
        return byPort.values.map { Found(pid: $0.pid, port: $0.port, isUsed: busy.contains($0.port), isLocal: $0.isLocal) }
    }
}

/// Which servers were set up to run on their own. Asked again when a new port opens, else once in five minutes.
final class Keepers {
    /// The person's own login items by the process they run as.
    private(set) var services: [pid_t: String] = [:]
    /// Local addresses by the port they lead to.
    private(set) var sites: [Int: String] = [:]
    private var known: Set<pid_t> = [], at = -Double.infinity

    func refresh(for pids: Set<pid_t>, now: TimeInterval) {
        guard now - at > 300 || (!pids.isSubset(of: known) && now - at > 5) else { return }
        at = now
        known = pids
        services = Self.services(in: Shell.run("/bin/launchctl", ["list"], limit: 5) ?? "")
        let home = FileManager.default.homeDirectoryForCurrentUser
        sites = [:]
        for folder in ["Library/Application Support/Herd/config/valet/Nginx", ".config/valet/Nginx"] {
            for file in (try? FileManager.default.contentsOfDirectory(at: home.appending(path: folder), includingPropertiesForKeys: nil)) ?? [] {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
                for port in Self.ports(in: text) { sites[port] = file.lastPathComponent }
            }
        }
    }

    func keeper(of p: Running, among all: [pid_t: Running]) -> Listener.Keeper {
        if services[p.pid] != nil { return .macOS }
        var q = p, steps = 0
        while q.parent > 1, steps < 12, let up = all[q.parent] {
            if services[up.pid] != nil { return .another }
            q = up; steps += 1
        }
        return .nobody
    }

    /// Ordinary apps are in the list too, under names macOS gives them, and are not meant here.
    static func services(in list: String) -> [pid_t: String] {
        var out: [pid_t: String] = [:]
        for line in list.split(separator: "\n") {
            let words = line.split(separator: "\t")
            guard words.count == 3, let pid = pid_t(words[0]), !words[2].hasPrefix("application."), !words[2].hasPrefix("com.apple.") else { continue }
            out[pid] = String(words[2])
        }
        return out
    }
    static func ports(in nginx: String) -> [Int] {
        nginx.matches(of: /proxy_pass\s+https?:\/\/(?:127\.0\.0\.1|localhost|\[::1\]):(\d+)/).compactMap { Int($0.1) }
    }
}
