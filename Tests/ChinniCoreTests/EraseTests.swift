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

    /// The parts are erased side by side, so none may lie in another, and a link must never lead out of the Trash.
    @Test func sharedOutAmongThreads() throws {
        let s = try Sandbox(), fm = FileManager.default, root = s.root.appending(path: "daraxt"), outside = s.root.appending(path: "taşqarida")
        try fm.createDirectory(at: outside.appending(path: "içi"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: outside.appending(path: "içi/fayl"))
        for i in 0..<9 {
            for j in 0..<12 {
                let d = root.appending(path: "\(i)/\(j)/oxiri")
                try fm.createDirectory(at: d, withIntermediateDirectories: true)
                for f in 0..<5 { try Data("x".utf8).write(to: d.appending(path: "\(f)")) }
            }
            try Data("x".utf8).write(to: root.appending(path: "\(i)/yuqorida"))
            try fm.createSymbolicLink(at: root.appending(path: "\(i)/havola"), withDestinationURL: outside)
        }
        let parts = Eraser.parts(of: root)
        #expect(parts.count >= 64 && Set(parts).count == parts.count)
        #expect(parts.allSatisfy { p in p.hasPrefix(root.path + "/") && !p.contains("havola") && !parts.contains { p.hasPrefix($0 + "/") } })
        try Eraser.remove(root, nil)
        #expect(!s.exists(root) && s.exists(outside.appending(path: "içi/fayl")))
        // A link itself, and a single file.
        let link = s.root.appending(path: "havola")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)
        #expect(Eraser.parts(of: link).isEmpty)
        try Eraser.remove(link, nil)
        #expect(s.exists(outside.appending(path: "içi/fayl")))
        #expect(throws: POSIXError.self) { try Eraser.remove(root, nil) }
    }

    @Test func tellsHowFarItIs() async throws {
        let s = try Sandbox()
        var all = try await trashed(s, 3)
        for i in all.indices { all[i] = Removed(item: { var x = all[i].item; x.size = 400 * 4096; return x }(), trashed: all[i].trashed) }
        let meter = EraseMeter(all, at: 0)
        #expect(meter.progress.done == 0 && meter.progress.count == 3)
        meter.begin(all[0].item); try s.remover().erase(all[0], meter)
        // The files themselves were counted, before the item is declared done.
        #expect(meter.progress.bytes == 400 * 4096 && meter.progress.finished == 0)
        meter.end()
        #expect(meter.progress.finished == 1 && abs(meter.progress.done - 1 / 3) < 0.001)
        // More than was measured never spills over into the next.
        meter.begin(all[1].item); meter.add(1 << 40)
        #expect(meter.progress.bytes == 800 * 4096)
        meter.end(); meter.begin(all[2].item); meter.end()
        #expect(meter.progress.done == 1)
        #expect(!s.exists(all[0].trashed) && s.exists(all[1].trashed))
    }

    @Test func timeLeftOnlyWhenItIsKnown() {
        var steady = EraseGuess(at: 0), restless = EraseGuess(at: 0), said: [Int?] = [], jumpy: [Int?] = []
        for i in 1...100 {
            let t = Double(i) * 0.2
            said.append(steady.secondsLeft(done: t / 40, at: t))
            // Leaps ahead, then stands still.
            jumpy.append(restless.secondsLeft(done: (t / 4).rounded(.down) * 0.18 + 0.01, at: t))
        }
        #expect(said.prefix(18).allSatisfy { $0 == nil })
        #expect(said.last == 20)
        #expect(jumpy.count { $0 == nil } > 60)
    }
}
