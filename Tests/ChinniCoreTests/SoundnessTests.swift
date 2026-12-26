import Foundation
import Testing
@testable import ChinniCore

/// What the figures promise and what really goes, where two lists meet or some days have passed since the list was read.
@Suite struct SoundnessTests {
    private func item(_ path: String, _ kind: CleanItem.Kind, size: Int64 = 10) -> CleanItem {
        CleanItem(url: URL(filePath: path), kind: kind, name: "", group: "", size: size, verdict: .review)
    }

    @Test func aThingInTwoListsIsCountedOnce() {
        let cache = item("/h/Library/Caches/com.foo", .junk), left = item("/h/Library/Caches/com.foo", .leftover(bundleID: "com.foo"))
        let app = item("/h/Applications/Foo.app", .application(bundleID: "com.foo")), big = item("/h/Applications/Foo.app", .largeFile)
        #expect(CleanItem.once([cache, big, app, left]) == [cache, big])
        // The film goes with the worktree it lies in, whichever was named first. A name that only begins alike is another folder.
        let tree = item("/h/code/shop-wt", .worktree(repository: URL(filePath: "/h/code/shop"))), film = item("/h/code/shop-wt/a/film.mov", .largeFile), other = item("/h/code/shop-wt2/film.mov", .largeFile)
        #expect(CleanItem.once([film, other, tree]) == [other, tree])
        #expect(film.lies(in: ["/h/code/shop-wt"]) && !other.lies(in: ["/h/code/shop-wt"]) && !tree.lies(in: ["/h/code/shop-wt"]) && !film.lies(in: []))
        // What only Docker can delete has no place on the disk.
        let tools = [item("/tool/a", .tool(.dockerBuildCache)), item("/tool/a/b", .tool(.dockerBuildCache))]
        #expect(CleanItem.once(tools + tools) == tools)
    }

    @Test func anAppOpenedAfterTheLookKeepsItsCache() async throws {
        let s = try Sandbox()
        try s.file("Library/Caches/com.foo/d", bytes: 1_500_000)
        let cache = try #require(try await JunkScanner(s.workspace, runningApps: []).scan { _ in }.first)
        #expect(cache.preselected)
        await #expect(throws: SafetyError.appIsRunning) { try await s.remover(running: ["com.foo"]).moveToTrash(cache) }
        #expect(s.exists(cache.url))
        #expect(s.exists(try await s.remover(running: ["com.foobar"]).moveToTrash(cache).trashed))
    }

    /// A log moved while a service writes into it goes on growing in the Trash, and emptying the Trash frees nothing.
    @Test func aLogStillBeingWrittenStays() async throws {
        let s = try Sandbox()
        try s.file("Library/Logs/quiet/a.log", bytes: 1_500_000)
        let log = try s.file("Library/Logs/service/web.log", bytes: 1_500_000), service = try FileHandle(forUpdating: log)
        let items = try await JunkScanner(s.workspace, runningApps: []).scan { _ in }
        let quiet = try #require(items.first { $0.url.lastPathComponent == "quiet" }), busy = try #require(items.first { $0.url.lastPathComponent == "service" })
        #expect(quiet.preselected && !busy.preselected && busy.verdict == .review)
        await #expect(throws: SafetyError.inUse) { try await s.remover().moveToTrash(busy) }
        #expect(s.exists(log))
        #expect(s.exists(try await s.remover().moveToTrash(quiet).trashed))
        try service.close()
    }

    @Test func itsOwnFilesAreNotOffered() async throws {
        let s = try Sandbox()
        for n in ["uz.sinov.app", "uz.sinov.app.menu", "uz.sinov.apple"] { try s.file("Library/Caches/\(n)/d", bytes: 1_500_000) }
        let items = try await JunkScanner(s.workspace, runningApps: ["uz.sinov.app"], ownBundleID: "uz.sinov.app").scan { _ in }
        #expect(items.map(\.url.lastPathComponent) == ["uz.sinov.apple"])
    }

    /// Editors of JetBrains keep every change of the person's code in the folder for caches.
    @Test func theHistoryOfCodeIsNoJunk() async throws {
        let s = try Sandbox()
        for p in ["JetBrains/PhpStorm2026.2/LocalHistory", "Google/AndroidStudio2026.1/LocalHistory", "Google/Chrome/Default", "WebStorm2019.3/LocalHistory", "pypoetry/virtualenvs"] {
            try s.file("Library/Caches/\(p)/d", bytes: 1_500_000)
        }
        let junk = try await JunkScanner(s.workspace, runningApps: []).scan { _ in }, code = try await DeveloperScanner(s.workspace, runningApps: []).scan { _ in }
        #expect(junk.map(\.url.lastPathComponent) == ["Chrome"])
        #expect(Set(code.map(\.url.lastPathComponent)) == ["PhpStorm2026.2", "AndroidStudio2026.1", "pypoetry"])
        #expect(code.allSatisfy { $0.verdict == .review && !$0.preselected })
        for i in junk + code { #expect(throws: Never.self) { try SafetyGuard(s.workspace).check(i) } }
        let chrome = CleanItem(url: junk[0].url, kind: .developer, name: "", group: "", size: 1, verdict: .safe)
        #expect(throws: SafetyError.outsideAllowedArea) { try SafetyGuard(s.workspace).check(chrome) }
        // Without the developer's tool the whole folder is one row, as ever.
        try s.fm.removeItem(at: s.workspace.library.appending(path: "Caches/Google/AndroidStudio2026.1"))
        #expect(try await JunkScanner(s.workspace, runningApps: []).scan { _ in }.map(\.url.lastPathComponent) == ["Google"])
    }

    @Test func aFileStillBeingWrittenStays() async throws {
        let s = try Sandbox(), film = try s.file("Downloads/film.mov.part")
        let item = item(film.path, .largeFile), download = try FileHandle(forUpdating: film)
        #expect(OpenFiles.now().workOn(film) && OpenFiles.now().touch(film))
        await #expect(throws: SafetyError.inUse) { try await s.remover().moveToTrash(item) }
        #expect(s.exists(film))
        try download.close()
        // Whoever only watches it goes on watching.
        let player = try FileHandle(forReadingFrom: film)
        #expect(!OpenFiles.now().workOn(film) && OpenFiles.now().touch(film))
        try player.close()
    }

    /// The other name keeps every byte of it.
    @Test func aSecondNameIsNoRoom() async throws {
        let s = try Sandbox(), film = try s.file("Movies/film.mov", bytes: Int(LargeFileScanner.minimum) + 1)
        #expect(try await LargeFileScanner(s.workspace).scan { _ in }.count == 1)
        try s.fm.linkItem(at: film, to: s.workspace.home.appending(path: "Movies/yana.mov"))
        #expect(try await LargeFileScanner(s.workspace).scan { _ in }.isEmpty)
    }
}
