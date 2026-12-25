import Darwin
import Foundation

public struct WorktreeScanner: Sendable {
    /// A worktree touched more recently than this is never preselected.
    static let quietPeriod: TimeInterval = 3 * 86_400

    static let smallestCache: Int64 = 10_000_000

    let workspace: Workspace
    let git: Git
    public init(_ workspace: Workspace, git: Git) { self.workspace = workspace; self.git = git }

    /// Looks through `repositories`, or through the whole home folder when none are given.
    public func scan(_ repositories: [URL]? = nil, progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress)
        let repositories = if let repositories { repositories } else { try await findRepositories(meter) }
        let busy = Self.workingDirectories()
        var jobs: [(URL, URL, Git.Listed)] = []
        for repo in repositories where Self.hasWorktrees(repo) {
            for w in (try? git.linkedWorktrees(of: repo)) ?? [] where FileManager.default.fileExists(atPath: w.path) {
                jobs.append((repo, URL(filePath: w.path), w))
            }
        }
        let items = try await concurrentMap(jobs) { repo, url, listed -> [CleanItem] in
            meter.note(path: url.path)
            guard SafetyGuard.isInside(SafetyGuard.canonical(url), workspace.home) else { return [] }
            let measure = try TreeWalker.measure(url)
            let state = inspect(url, repository: repo, listed: listed, nested: measure.nestedRepositories, busy: busy)
            meter.note(path: url.path, bytes: measure.size, items: 1)
            let quiet = Date().timeIntervalSince(state.lastActivity) > Self.quietPeriod
            let mayPreselect = quiet && Self.isAgentMade(url)
            var rows = [CleanItem(
                url: url, kind: .worktree(repository: repo),
                name: url.lastPathComponent, group: .plain(repo.lastPathComponent),
                note: state.note, size: measure.size, lastUsed: state.lastActivity,
                verdict: state.verdict,
                preselected: mayPreselect)]
            // The worktree has to stay, but what tools can rebuild inside it does not.
            if state.verdict == .review {
                let caches = try state.caches.map { ($0, try TreeWalker.measure($0).size) }.filter { $0.1 >= Self.smallestCache }
                rows += caches.sorted { $0.1 > $1.1 }.map { folder, size in
                    CleanItem(url: folder, kind: .buildCache(worktree: url),
                              name: String(folder.path.dropFirst(url.path.count + 1)), group: .plain(repo.lastPathComponent),
                              note: "Qayta yiğiladi, worktree joyida qoladi", size: size, lastUsed: state.lastActivity,
                              verdict: .safe, preselected: mayPreselect)
                }
            }
            return rows
        }
        return items.sorted { ($0.first?.size ?? 0) > ($1.first?.size ?? 0) }.flatMap { $0 }
    }

    /// Folders in which Claude Code, Codex, Cursor, Grok and Windsurf make worktrees of their own.
    private static let claudeFolders = ["/.claude/worktrees/", "/.claude-worktrees/"]
    private static let agentFolders = claudeFolders + [".codex", ".cursor", ".grok", ".windsurf"].map { "/\($0)/worktrees/" }
    public static func isAgentMade(_ url: URL) -> Bool { agentFolders.contains { url.path.contains($0) } }

    /// The project a path belongs to, also when it leads into a worktree inside that project.
    static func project(of path: String) -> String {
        for folder in claudeFolders { if let r = path.range(of: folder) { return String(path[..<r.lowerBound]) } }
        return path
    }

    // MARK: Finding repositories

    private static let skipped: Set<String> = ["node_modules", "vendor", "Pods", "Library", "DerivedData", "build", "dist", "target"]

    /// Every repository in the home folder, also those without worktrees yet.
    public func repositories(progress: @escaping ProgressHandler) async throws -> [URL] {
        try await findRepositories(ProgressMeter(progress))
    }

    private static func hasWorktrees(_ repository: URL) -> Bool {
        (try? FileManager.default.contentsOfDirectory(atPath: repository.path + "/.git/worktrees"))?.isEmpty == false
    }

    private func findRepositories(_ meter: ProgressMeter) async throws -> [URL] {
        let top = (try? FileManager.default.contentsOfDirectory(at: workspace.home, includingPropertiesForKeys: nil)) ?? []
        let starts = top.filter { !$0.lastPathComponent.hasPrefix(".") && !Self.skipped.contains($0.lastPathComponent) }
        let found = try await concurrentMap(starts) { start -> [URL] in
            var repos: [URL] = []
            try TreeWalker.walk(start) { e in
                guard e.isDirectory else { return .go }
                if e.name == ".git" {
                    repos.append(URL(filePath: e.path).deletingLastPathComponent())
                    return .skipChildren
                }
                if e.level > 6 || e.name.hasPrefix(".") || Self.skipped.contains(e.name) { return .skipChildren }
                meter.note(path: e.path)
                return .go
            }
            return repos
        }
        return found.flatMap { $0 }.sorted { $0.path < $1.path }
    }

    // MARK: Deciding what is safe

    struct State { var verdict: Verdict; var note: Phrase; var lastActivity: Date; var caches: [URL] = [] }

    /// Fresh look at one worktree, also used right before it is removed.
    func inspectAgain(_ url: URL, repository: URL) throws -> State {
        let real = SafetyGuard.canonical(url).path
        guard let listed = try git.linkedWorktrees(of: repository).first(where: {
            SafetyGuard.canonical(URL(filePath: $0.path)).path == real
        }) else { throw SafetyError.notAWorktree }
        let nested = try TreeWalker.measure(url).nestedRepositories
        return inspect(url, repository: repository, listed: listed, nested: nested, busy: Self.workingDirectories())
    }

    func inspect(_ url: URL, repository: URL, listed: Git.Listed, nested: [String], busy: [String]) -> State {
        let activity = lastActivity(url)
        var ignored = Ignored()
        func state(_ v: Verdict, _ note: Phrase) -> State { State(verdict: v, note: note, lastActivity: activity, caches: ignored.caches) }
        let real = SafetyGuard.canonical(url).path
        if busy.contains(where: { $0 == real || $0.hasPrefix(real + "/") }) { return state(.blocked, "Hozir işlatilmoqda") }
        if listed.locked { return state(.blocked, "Git uni qulflab qöygan") }
        do {
            // Commits that no branch, tag or remote keeps would vanish with the worktree.
            let orphaned = try git.count(["HEAD", "--not", "--branches", "--tags", "--remotes"], in: url)
            if orphaned > 0 { return state(.blocked, "\(orphaned) ta commit faqat şu yerda bor") }

            ignored = try ignoredContents(url, repository: repository)
            let status = try git.run(["status", "--porcelain", "-z", "--untracked-files=normal"], in: url)
            let changed = status.split(separator: "\0").count
            if changed > 0 { return state(.review, "Saqlanmagan özgarişlar: \(changed) ta fayl") }

            let gitFolder = URL(filePath: try git.run(["rev-parse", "--absolute-git-dir"], in: url).trimmingCharacters(in: .newlines))
            for unfinished in ["MERGE_HEAD", "rebase-merge", "rebase-apply", "CHERRY_PICK_HEAD", "REVERT_HEAD", "BISECT_LOG"]
            where FileManager.default.fileExists(atPath: gitFolder.appending(path: unfinished).path) {
                return state(.review, "Tugallanmagan merge yoki rebase bor")
            }
            if !nested.isEmpty { return state(.review, "Içida boşqa repozitoriy bor") }

            if let file = ignored.unique {
                return state(.review, "Gitʼda yöq fayl bor: \(file)")
            }
            let unpushed = try git.count(["HEAD", "--not", "--remotes"], in: url)
            if unpushed > 0 { return state(.review, "\(unpushed) ta commit serverga yuborilmagan, branchʼda qoladi") }
            return state(.safe, "Hammasi serverda saqlangan")
        } catch {
            return state(.review, "Git holatini öqib bölmadi")
        }
    }

    /// Folders only a tool would create, wherever they are.
    private static let toolFolders: Set<String> = [
        "node_modules", ".build", "Pods", "DerivedData", ".next", ".nuxt", ".output", ".venv", "venv", "__pycache__",
        ".pytest_cache", ".mypy_cache", ".ruff_cache", ".gradle", ".turbo", ".parcel-cache", ".vite", ".svelte-kit",
        ".angular", ".expo", ".dart_tool", ".swiftpm", ".kotlin", "xcuserdata", ".phpunit.cache",
    ]
    /// Common words, so each needs its build file next to it. A bare `out` may hold hours of generated work.
    private static let outputFolders: [String: [String]] = [
        "build": ["package.json", "build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts", "pubspec.yaml", "CMakeLists.txt"],
        "dist": ["package.json"],
        "out": ["next.config.js", "next.config.mjs", "next.config.ts"],
        "target": ["Cargo.toml", "pom.xml"],
        "vendor": ["composer.json", "go.mod"],
        "coverage": ["package.json", "phpunit.xml", "composer.json"],
    ]
    private static let toolFiles: Set<String> = [
        ".DS_Store", "Thumbs.db", ".phpunit.result.cache", ".php-cs-fixer.cache", ".eslintcache", "next-env.d.ts",
        ".flutter-plugins", ".flutter-plugins-dependencies",
    ]

    /// `listed` means git named this folder itself, rather than some folder above it.
    static func isCacheFolder(_ folder: URL, listed: Bool) -> Bool {
        let name = folder.lastPathComponent
        if toolFolders.contains(name) { return true }
        // These names are too common to trust without the project that owns them next to them.
        func beside(_ path: String, up levels: Int = 1) -> Bool {
            var base = folder
            for _ in 0..<levels { base.deleteLastPathComponent() }
            return FileManager.default.fileExists(atPath: base.appending(path: path).path)
        }
        if listed, let builders = outputFolders[name] { return builders.contains { beside($0) } }
        switch name {
        case "Library", "Temp", "Obj", "Logs", ".utmp": return beside("ProjectSettings/ProjectVersion.txt") // Unity
        case "framework": return folder.path.hasSuffix("/storage/framework") && beside("artisan", up: 2) // Laravel
        default: return false
        }
    }
    private static func isToolFile(_ name: String) -> Bool {
        toolFiles.contains(name) || [".log", ".tsbuildinfo", ".pyc"].contains { name.hasSuffix($0) }
    }

    struct Ignored { var caches: [URL] = []; var unique: String? }

    /// Sorts what `git status` hides into folders tools can rebuild, and the first file that exists nowhere else.
    /// Comparing with the main folder stops at a budget; what was not compared counts as unique.
    private func ignoredContents(_ url: URL, repository: URL) throws -> Ignored {
        let text = try git.run(["ls-files", "--others", "--ignored", "--exclude-standard", "--directory", "-z"], in: url)
        var budget: Int64 = 60_000_000, result = Ignored()
        func differs(_ relative: String, size: Int64) -> Bool {
            budget -= size + 4096
            return budget < 0 || !FileManager.default.contentsEqual(atPath: url.appending(path: relative).path,
                                                                    andPath: repository.appending(path: relative).path)
        }
        for path in text.split(separator: "\0") {
            try TreeWalker.walk(url.appending(path: path.hasSuffix("/") ? String(path.dropLast()) : String(path))) { e in
                if e.isDirectory {
                    let folder = URL(filePath: e.path)
                    guard Self.isCacheFolder(folder, listed: e.level == 0) else { return .go }
                    result.caches.append(folder)
                    return .skipChildren
                }
                if result.unique != nil || Self.isToolFile(e.name) { return .go }
                let relative = String(e.path.dropFirst(url.path.count).drop { $0 == "/" })
                if differs(relative, size: e.allocated) { result.unique = relative }
                return .go
            }
        }
        return result
    }

    /// Checked again right before a cache folder is moved.
    func confirmCache(_ folder: URL, in worktree: URL) throws {
        let real = SafetyGuard.canonical(worktree).path
        if Self.workingDirectories().contains(where: { $0 == real || $0.hasPrefix(real + "/") }) { throw SafetyError.changedSinceScan("hozir işlatilmoqda") }
        let path = folder.path
        guard (try? git.run(["check-ignore", "-q", "--", path], in: worktree)) != nil,
              try git.run(["ls-files", "-z", "--", path], in: worktree).isEmpty
        else { throw SafetyError.changedSinceScan("git endi bu papkani kuzatadi") }
    }

    /// Latest of: checkout, commit, top-level edit, Claude conversation in that folder.
    private func lastActivity(_ url: URL) -> Date {
        func modified(_ u: URL) -> Date {
            ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date) ?? .distantPast
        }
        var dates = [modified(url)]
        if let link = try? String(contentsOf: url.appending(path: ".git"), encoding: .utf8), link.hasPrefix("gitdir: ") {
            let folder = URL(filePath: link.dropFirst(8).trimmingCharacters(in: .whitespacesAndNewlines))
            dates += ["HEAD", "index", "logs/HEAD"].map { modified(folder.appending(path: $0)) }
        }
        let key = String(url.path.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        let sessions = workspace.home.appending(path: ".claude/projects/\(key)")
        dates += ((try? FileManager.default.contentsOfDirectory(at: sessions, includingPropertiesForKeys: nil)) ?? []).map(modified)
        return dates.max() ?? .distantPast
    }

    /// Current folder of every process of this person, to spot worktrees that are in use.
    static func workingDirectories() -> [String] {
        var pids = [pid_t](repeating: 0, count: 8192)
        let bytes = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        guard bytes > 0 else { return [] }
        return pids.prefix(Int(bytes) / MemoryLayout<pid_t>.size).compactMap { pid in
            var info = proc_vnodepathinfo()
            let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
            guard pid > 0, proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
            return withUnsafeBytes(of: &info.pvi_cdir.vip_path) { raw in
                String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
            }
        }
    }
}
