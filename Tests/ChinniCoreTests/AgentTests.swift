import Foundation
import Testing
@testable import ChinniCore

private let one = "11111111-1111-4111-8111-111111111111", two = "22222222-2222-4222-8222-222222222222", three = "33333333-3333-4333-8333-333333333333"

private extension Sandbox {
    var temp: URL { workspace.temporary.appending(path: "claude-\(getuid())") }

    /// A file, or everything in a folder, last changed so many days ago.
    @discardableResult
    func old(_ path: String, days: Double, bytes: Int = 1_200_000, text: String? = nil, in base: URL? = nil) throws -> URL {
        let url = try file(path, bytes: bytes, in: base)
        if let text { try text.write(to: url, atomically: true, encoding: .utf8) }
        // The folders it lies in as well: a new file in them counts as use.
        var u = url
        for _ in path.split(separator: "/") { try touch(u, days: days); u.deleteLastPathComponent() }
        return url
    }
    func touch(_ url: URL, days: Double) throws { try fm.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -days * 86_400)], ofItemAtPath: url.path) }
    func scanAgents(running: Set<String> = []) async throws -> [CleanItem] { try await AgentScanner(workspace, runningApps: running).scan { _ in } }
    func path(_ item: CleanItem) -> String { item.url.path.replacingOccurrences(of: workspace.home.path + "/", with: "") }

    /// A chat of Claude Code held in `folder`, with the log of a helper agent and a long answer of a tool.
    @discardableResult
    func chat(_ id: String, in folder: String, days: Double) throws -> URL {
        let slug = ".claude/projects/\(AgentScanner.slug(folder))"
        let url = try old("\(slug)/\(id).jsonl", days: days)
        let line = Data("{\"type\":\"user\",\"cwd\":\"\(folder)\"}\n".utf8)
        try (line + Data(repeating: 32, count: 1_200_000)).write(to: url)
        try touch(url, days: days)
        try old("\(slug)/\(id)/subagents/agent-a1.jsonl", days: days)
        try old("\(slug)/\(id)/tool-results/x.txt", days: days)
        return url
    }
}

@Suite struct AgentTests {
    @Test func oldChatsAreOfferedByProjectAndNeverTicked() async throws {
        let s = try Sandbox(), project = s.workspace.home.path + "/Projects/dokon"
        let old = try s.chat(one, in: project, days: 40), oldInWorktree = try s.chat(two, in: project + "/.claude/worktrees/savat", days: 50)
        let recent = try s.chat(three, in: project, days: 10)
        let memory = try s.old(".claude/projects/\(AgentScanner.slug(project))/memory/MEMORY.md", days: 90)
        let items = try await s.scanAgents(), chats = try #require(items.first { $0.group == AgentScanner.chats })
        #expect(items.count { $0.group == AgentScanner.chats } == 1 && items.count { $0.group == AgentScanner.helpers } == 1)
        #expect(chats.name == "Claude Code: dokon" && chats.verdict == .review && !items.contains(where: \.preselected))
        #expect(chats.note.text(in: .uz).hasPrefix("2 ta suhbat"))

        let removed = try await s.remover().moveToTrash(chats)
        #expect(!s.exists(old) && !s.exists(oldInWorktree) && s.exists(recent) && s.exists(memory))
        // The logs of the helpers are a row of their own.
        let helpers = try #require(items.first { $0.group == AgentScanner.helpers }), log = old.deletingPathExtension().appending(path: "subagents/agent-a1.jsonl")
        #expect(s.exists(log))
        #expect(removed.others.count == 1 && s.exists(removed.trashed))
        try s.remover().erase(removed)
        #expect(!s.exists(removed.trashed) && !s.exists(removed.others[0]))

        _ = try await s.remover().moveToTrash(helpers)
        #expect(!s.exists(log) && !s.exists(recent.deletingPathExtension().appending(path: "subagents")) && s.exists(recent) && s.exists(memory))
    }

    @Test func aChatSomebodyCameBackToStays() async throws {
        let s = try Sandbox(), project = s.workspace.home.path + "/Projects/dokon"
        let resumed = try s.chat(one, in: project, days: 40), old = try s.chat(two, in: project, days: 40)
        let items = try await s.scanAgents().filter { $0.group == AgentScanner.chats }
        try s.touch(resumed, days: 0)
        let removed = try await s.remover().moveToTrash(try #require(items.first))
        #expect(s.exists(resumed) && !s.exists(old))
        // Only what went is counted.
        #expect(removed.item.size < items[0].size)
    }

    @Test func anOpenChatIsNotOffered() async throws {
        let s = try Sandbox(), project = s.workspace.home.path + "/Projects/dokon"
        try s.chat(one, in: project, days: 40)
        try s.old(".claude/sessions/1.json", days: 0, text: "{\"pid\":\(getpid()),\"sessionId\":\"\(one)\"}")
        #expect(try await s.scanAgents().isEmpty)
        // Left by a crash: no such process.
        try s.old(".claude/sessions/1.json", days: 0, text: "{\"pid\":99999999,\"sessionId\":\"\(one)\"}")
        #expect(try await s.scanAgents().count == 2)
    }

    @Test func temporaryFilesGoOnlyWhenForgotten() async throws {
        let s = try Sandbox()
        let forgotten = try s.old("-p/\(one)/scratchpad/a", days: 5, in: s.temp), lately = try s.old("-q/\(two)/scratchpad/a", days: 2, in: s.temp)
        let today = try s.old("-q/\(three)/scratchpad/a", days: 0.1, in: s.temp)
        try s.old("-r/\(one)/scratchpad/clone/a", days: 9, in: s.temp); try s.old("-r/\(one)/scratchpad/clone/.git/HEAD", days: 9, bytes: 10, in: s.temp)
        let items = try await s.scanAgents()
        #expect(items.count == 3 && items.allSatisfy { $0.group == AgentScanner.scratch })
        #expect(items.filter(\.preselected).map(\.url.lastPathComponent) == ["-p"])
        #expect(items.first { $0.url.lastPathComponent == "-r" }?.note == "Içida repozitoriy bor, avval körib çiqing")
        for item in items where item.preselected { _ = try await s.remover().moveToTrash(item) }
        #expect(!s.exists(forgotten) && s.exists(lately) && s.exists(today))
    }

    @Test func onlyVersionsNobodyUsesAreOffered() async throws {
        let s = try Sandbox(), folder = ".local/share/claude/versions"
        for v in ["2.1.9", "2.1.10", "2.1.11", "2.1.100"] { try s.old("\(folder)/\(v)", days: 20) }
        let bin = s.workspace.home.appending(path: ".local/bin")
        try s.fm.createDirectory(at: bin, withIntermediateDirectories: true)
        try s.fm.createSymbolicLink(at: bin.appending(path: "claude"), withDestinationURL: s.workspace.home.appending(path: "\(folder)/2.1.10"))
        let items = try await s.scanAgents()
        #expect(Set(items.map(\.name)) == ["Claude Code 2.1.9", "Claude Code 2.1.11"] && items.allSatisfy(\.preselected))
        // The command was pointed at another version after the scan.
        try s.fm.removeItem(at: bin.appending(path: "claude"))
        try s.fm.createSymbolicLink(at: bin.appending(path: "claude"), withDestinationURL: s.workspace.home.appending(path: "\(folder)/2.1.11"))
        await #expect(throws: SafetyError.inUse) { try await s.remover().moveToTrash(try #require(items.first { $0.name.hasSuffix("2.1.11") })) }
        _ = try await s.remover().moveToTrash(try #require(items.first { $0.name.hasSuffix("2.1.9") }))
        #expect(!s.exists(s.workspace.home.appending(path: "\(folder)/2.1.9")))
    }

    @Test func cachesOfOneAppGoTogetherAndSignInsStay() async throws {
        let s = try Sandbox(), app = "Library/Application Support/Cursor"
        let cache = try s.old("\(app)/Cache/a", days: 1), data = try s.old("\(app)/CachedData/a", days: 1), download = try s.old("Library/Caches/com.todesktop.230313mzl4w4u92.ShipIt/a", days: 1)
        let kept = try ["\(app)/Cookies", "\(app)/User/globalStorage/state.vscdb", "\(app)/Local Storage/x", ".codex/auth.json", ".claude/settings.json", ".cache/huggingface/token"].map { try s.old($0, days: 99) }
        let items = try await s.scanAgents(), item = try #require(items.first)
        #expect(items.count == 1 && item.preselected && item.name == "Cursor keşi")
        #expect(try await s.scanAgents(running: ["com.todesktop.230313mzl4w4u92"]).first?.preselected == false)
        await #expect(throws: SafetyError.appIsRunning) { try await s.remover(running: ["com.todesktop.230313mzl4w4u92"]).moveToTrash(item) }
        // Listed here and nowhere else.
        let developer = try await DeveloperScanner(s.workspace, runningApps: []).scan { _ in }, junk = try await JunkScanner(s.workspace, runningApps: []).scan { _ in }
        #expect(developer.isEmpty && junk.isEmpty)
        _ = try await s.remover().moveToTrash(item)
        #expect(![cache, data, download].contains(where: s.exists) && kept.allSatisfy(s.exists))
    }

    @Test func modelsShareTheirPieces() async throws {
        let s = try Sandbox(), root = ".ollama/models"
        func model(_ name: String, _ blobs: [String]) throws -> URL {
            let layers = blobs.map { "{\"digest\":\"sha256:\($0)\"}" }.joined(separator: ",")
            return try s.old("\(root)/manifests/registry.ollama.ai/library/\(name)", days: 9, text: "{\"layers\":[\(layers)]}")
        }
        let a = try s.old("\(root)/blobs/sha256-aa", days: 9), b = try s.old("\(root)/blobs/sha256-bb", days: 9), both = try s.old("\(root)/blobs/sha256-cc", days: 9)
        let first = try model("qwen3/8b", ["aa", "cc"]), second = try model("llama4/latest", ["bb", "cc"]), again = try model("llama4/8b", ["cc", "bb"])
        let hub = try s.old(".cache/huggingface/hub/models--Qwen--Qwen3-8B/blobs/x", days: 9), studio = try s.old(".lmstudio/models/google/gemma-4/x.gguf", days: 9)
        let items = try await s.scanAgents()
        #expect(items.count == 4 && items.allSatisfy { $0.group == AgentScanner.models && $0.verdict == .review })
        #expect(Set(items.map(\.name)).isSuperset(of: ["Ollama: qwen3:8b", "Qwen/Qwen3-8B", "google/gemma-4"]))
        _ = try await s.remover().moveToTrash(try #require(items.first { $0.name == "Ollama: qwen3:8b" }))
        #expect(!s.exists(a) && !s.exists(first) && [b, both, second, again, hub, studio].allSatisfy(s.exists))
        for item in try await s.scanAgents() { _ = try await s.remover().moveToTrash(item) }
        #expect(![b, both, second, again, hub, studio].contains(where: s.exists))
    }

    @Test func coworkKeepsItsChats() async throws {
        let s = try Sandbox(), folder = AgentScanner.machine
        let disk = try s.old("\(folder)/rootfs.img", days: 1), mark = try s.old("\(folder)/.rootfs.img.origin", days: 1, bytes: 40)
        let chats = try s.old("\(folder)/sessiondata.img", days: 1), id = try s.old("\(folder)/machineIdentifier", days: 1, bytes: 70)
        let item = try #require(try await s.scanAgents().first)
        #expect(item.verdict == .review)
        await #expect(throws: SafetyError.appIsRunning) { try await s.remover(running: ["com.anthropic.claudefordesktop"]).moveToTrash(item) }
        _ = try await s.remover().moveToTrash(item)
        #expect(!s.exists(disk) && !s.exists(mark) && s.exists(chats) && s.exists(id))
    }

    @Test func theGateKnowsOnlyTheseShapes() throws {
        let s = try Sandbox(), home = s.workspace.home.path, g = SafetyGuard(s.workspace), slug = ".claude/projects/-p"
        for p in ["\(slug)/memory/MEMORY.md", "\(slug)/\(one).jsonl", "\(slug)/\(one)/subagents/a", ".claude/settings.json", ".codex/auth.json", "\(AgentScanner.machine)/sessiondata.img", "Documents/a"] { try s.file(p) }
        try s.fm.createSymbolicLink(at: s.workspace.home.appending(path: ".claude/projects/-link"), withDestinationURL: s.workspace.home.appending(path: slug))
        func pieces(_ sort: Pieces.Sort, _ paths: [String]) -> CleanItem {
            CleanItem(url: s.workspace.home, kind: .pieces(Pieces(sort, id: "x", paths.map { .init(path: home + "/" + $0, size: 1) })), name: "", group: "", size: 1, verdict: .review)
        }
        for bad in [pieces(.chats, []), pieces(.chats, ["\(slug)/memory"]), pieces(.chats, ["\(slug)/memory/MEMORY.md"]), pieces(.chats, ["\(slug)/\(one).jsonl", "Documents/a"]),
                    pieces(.chats, ["\(slug)/\(one)"]), pieces(.chats, [slug]), pieces(.chats, ["\(slug)/../-p/\(one).jsonl"]), pieces(.chats, [".claude/projects/-link/\(one).jsonl"]),
                    pieces(.helpers, ["\(slug)/\(one).jsonl"]), pieces(.cache, [".claude/settings.json"]), pieces(.cache, [".codex/auth.json"]),
                    pieces(.machine, ["\(AgentScanner.machine)/sessiondata.img"]), pieces(.scratch, ["Documents/a"])] {
            #expect(throws: SafetyError.self) { try g.check(bad) }
        }
        for good in [pieces(.chats, ["\(slug)/\(one).jsonl"]), pieces(.helpers, ["\(slug)/\(one)/subagents"])] { #expect(throws: Never.self) { try g.check(good) } }
        for bad in ["Documents/a", slug, ".cache/huggingface", ".claude"] {
            #expect(throws: SafetyError.self) { try g.check(CleanItem(url: s.workspace.home.appending(path: bad), kind: .agent, name: "", group: "", size: 1, verdict: .safe)) }
        }
    }

    @Test func allPiecesOrNone() async throws {
        let s = try Sandbox(), project = s.workspace.home.path + "/Projects/dokon"
        let a = try s.chat(one, in: project, days: 40), b = try s.chat(two, in: project + "/.claude/worktrees/x", days: 40)
        let item = try #require(try await s.scanAgents().first { $0.group == AgentScanner.chats })
        // One of the two folders does not let anything out.
        let locked = b.deletingLastPathComponent()
        try s.fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        await #expect(throws: (any Error).self) { try await s.remover().moveToTrash(item) }
        try s.fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path)
        #expect(s.exists(a) && s.exists(b))
    }
}
