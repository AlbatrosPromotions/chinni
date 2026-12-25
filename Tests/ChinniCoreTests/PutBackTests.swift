import Foundation
import Testing
@testable import ChinniCore

@Suite struct PutBackTests {
    private func junk(_ url: URL) -> CleanItem { CleanItem(url: url, kind: .junk, name: "", group: "", size: 1, verdict: .safe) }

    @Test func goesBackToWhereItWas() async throws {
        let s = try Sandbox(), inside = try s.file("Library/Caches/dastur/a/b.txt", bytes: 300), folder = s.workspace.home.appending(path: "Library/Caches/dastur")
        let removed = try await s.remover().moveToTrash(junk(folder))
        #expect(!s.exists(folder))
        // Even when the folder around it has gone meanwhile.
        try FileManager.default.removeItem(at: folder.deletingLastPathComponent())
        try s.remover().putBack(removed)
        #expect(try Data(contentsOf: inside).count == 300)
        #expect(removed.isGone)
        #expect(throws: SafetyError.missing) { try s.remover().putBack(removed) }
    }

    /// A program that was opened again has made a new cache there.
    @Test func neverReplacesWhatIsThereNow() async throws {
        let s = try Sandbox(), inside = try s.file("Library/Caches/dastur/a.txt", bytes: 300), folder = inside.deletingLastPathComponent()
        let removed = try await s.remover().moveToTrash(junk(folder))
        try s.file("Library/Caches/dastur/new.txt", bytes: 5)
        #expect(throws: SafetyError.placeTaken) { try s.remover().putBack(removed) }
        #expect(s.exists(removed.trashed) && s.exists(folder.appending(path: "new.txt")) && !s.exists(inside))
    }

    @Test func onlyFromTheTrash() throws {
        let s = try Sandbox(), doc = try s.file("Documents/muhim.txt"), item = junk(s.workspace.home.appending(path: "Library/Caches/x"))
        #expect(throws: SafetyError.outsideAllowedArea) { try s.remover().putBack(Removed(item: item, trashed: doc)) }
        #expect(s.exists(doc))
    }

    @Test func manyPiecesOrNone() async throws {
        let s = try Sandbox(), project = s.workspace.home.path + "/Projects/dokon"
        let first = try s.chat("11111111-1111-4111-8111-111111111111", in: project, days: 40), second = try s.chat("22222222-2222-4222-8222-222222222222", in: project, days: 50)
        let chats = try #require(try await s.scanAgents().first { $0.group == AgentScanner.chats })
        let removed = try await s.remover().moveToTrash(chats)
        #expect(!s.exists(first) && !s.exists(second) && removed.moves.count == 2)
        try Data("x".utf8).write(to: second)
        #expect(throws: SafetyError.placeTaken) { try s.remover().putBack(removed) }
        #expect(!s.exists(first))
        try FileManager.default.removeItem(at: second)
        try s.remover().putBack(removed)
        #expect(s.exists(first) && s.exists(second))
    }

    @Test func worktreeWorksAsBefore() async throws {
        let s = try Sandbox(), repo = try s.repository(), w = try s.worktree("clean", in: repo)
        let item = try #require(try await s.scanWorktrees()["clean"]), remover = s.remover()
        let removed = try await remover.moveToTrash(item)
        try remover.putBack(removed)
        #expect(try s.git.run(["status", "--porcelain", "--branch"], in: w).contains("## clean"))
        // Settling afterwards must not touch what is back.
        remover.settle(removed)
        #expect(s.exists(w.appending(path: "a.txt")))
        #expect(try s.git.linkedWorktrees(of: repo).count == 1)
    }

    @Test func recordGoesWithTheResultPage() async throws {
        let s = try Sandbox(), repo = try s.repository(), w = try s.worktree("clean", in: repo)
        let item = try #require(try await s.scanWorktrees()["clean"]), remover = s.remover()
        let removed = try await remover.moveToTrash(item)
        #expect(try s.git.run(["worktree", "list"], in: repo).contains("/clean"))
        remover.settle(removed)
        #expect(try !s.git.run(["worktree", "list"], in: repo).contains("/clean"))
        #expect(!s.exists(w) && s.exists(removed.trashed))
    }
}
