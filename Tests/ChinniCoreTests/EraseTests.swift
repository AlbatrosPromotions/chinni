import Foundation
import Testing
@testable import ChinniCore

@Suite struct EraseTests {
    /// Several thousand files each, so that two runs surely meet.
    private func trashed(_ s: Sandbox, _ count: Int, files: Int = 400) async throws -> [Removed] {
        var all: [Removed] = []
        for i in 0..<count {
            let folder = s.workspace.home.appending(path: "Library/Caches/dastur\(i)")
            for f in 0..<files {
                let d = folder.appending(path: "\(f % 20)")
                if f < 20 { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
                try Data("x".utf8).write(to: d.appending(path: "\(f)"))
            }
            all.append(try await s.remover().moveToTrash(CleanItem(url: folder, kind: .junk, name: "", group: "", size: 1, verdict: .safe)))
        }
        return all
    }

    @Test func pressedTwice() async throws {
        let s = try Sandbox(), all = try await trashed(s, 12), remover = s.remover()
        @Sendable func run() -> Int { all.count { (try? remover.erase($0)) == nil } }
        async let first = Task.detached { run() }.value
        async let second = Task.detached { try? await Task.sleep(for: .milliseconds(60)); return run() }.value
        let failed = await (first, second)
        #expect(all.allSatisfy { !s.exists($0.trashed) })
        #expect(failed == (0, 0))
    }

    /// Emptied in Finder meanwhile: what was asked for has happened.
    @Test func alreadyGone() async throws {
        let s = try Sandbox(), one = try #require(try await trashed(s, 1, files: 20).first)
        try FileManager.default.removeItem(at: try #require(one.trashed))
        try s.remover().erase(one)
    }

    /// Folders closed to writing, as Go's cache has them, and locked files. Neither has to do with the access to the disk.
    @Test func lockedInside() async throws {
        let s = try Sandbox(), one = try #require(try await trashed(s, 1, files: 20).first), folder = try #require(one.trashed)
        chflags(folder.appending(path: "3/3").path, UInt32(UF_IMMUTABLE))
        chmod(folder.appending(path: "5").path, 0o555)
        try s.remover().erase(one)
        #expect(!s.exists(folder))
    }
}
