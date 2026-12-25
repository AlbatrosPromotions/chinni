import Foundation
import Testing
@testable import ChinniCore

/// Only made-up files in a temporary folder are read or moved here.
@Suite struct CopyTests {
    private func write(_ path: String, seed: UInt8, size: Int = 200_000, changing at: Int? = nil, in s: Sandbox) throws -> URL {
        var data = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 / 251) &+ seed })
        if let at { data[at] &+= 1 }
        let url = s.workspace.home.appending(path: path)
        try s.fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        let h = try FileHandle(forUpdating: url)
        // Blocks are counted only once they are on the disk.
        fsync(h.fileDescriptor)
        try h.close()
        return url
    }
    private func scan(_ s: Sandbox) async throws -> [CleanItem] { try await CopyScanner(s.workspace).scan { _ in } }
    private func sets(_ items: [CleanItem]) -> [[String]] {
        var out: [[String]] = [], last = ""
        for i in items {
            guard case .copy(let t) = i.kind else { continue }
            if t.set == last { out[out.count - 1].append(i.name) } else { out.append([i.name]); last = t.set }
        }
        return out
    }

    @Test func findsTheSameContentsUnderAnyName() async throws {
        let s = try Sandbox()
        _ = try write("Pictures/toy.jpg", seed: 1, in: s)
        _ = try write("Downloads/IMG_1.jpg", seed: 1, in: s)
        _ = try write("Pictures/toy (1).jpg", seed: 1, in: s)
        // Alike, but not the same: one byte differs where no quick look would see it.
        _ = try write("Pictures/boshqa.jpg", seed: 1, changing: 40_000, in: s)
        _ = try write("Pictures/yakka.jpg", seed: 9, in: s)
        // Too small to be worth a look.
        _ = try write("Pictures/a.jpg", seed: 2, size: 20_000, in: s); _ = try write("Pictures/b.jpg", seed: 2, size: 20_000, in: s)
        _ = try write("Documents/a.bin", seed: 3, in: s); _ = try write("Documents/b.bin", seed: 3, in: s)
        let items = try await scan(s)
        // First the one to keep: in its own folder, with its own name.
        #expect(sets(items) == [["toy.jpg", "toy (1).jpg", "IMG_1.jpg"]])
        #expect(items.allSatisfy { $0.verdict == .review && !$0.preselected && $0.size >= 200_000 && $0.group == CopyScanner.pictures })
    }

    @Test func leavesLibrariesProjectsAndHiddenPlacesAlone() async throws {
        let s = try Sandbox()
        for (i, place) in ["Library/Application Support/x", ".yashirin", "Pictures/Rasmlar.photoslibrary/originals", "Movies/Film.fcpbundle/x", "Ilova.app/Contents", "Projects/sayt/public", "Projects/git/x", "Documents/node_modules/x", "Movies/CapCut/User Data", "Mening oʻyinim/Assets"].enumerated() {
            _ = try write(place + "/a.jpg", seed: UInt8(i), in: s); _ = try write(place + "/b.jpg", seed: UInt8(i), in: s)
        }
        try s.file("Projects/sayt/package.json"); try s.file("Projects/git/.git/HEAD"); try s.file("Mening oʻyinim/ProjectSettings/x")
        // Nobody can say what this is, so it is not offered.
        _ = try write("Documents/a.zzqx", seed: 90, size: 1_200_000, in: s); _ = try write("Documents/b.zzqx", seed: 90, size: 1_200_000, in: s)
        #expect(try await scan(s).isEmpty)
        // One stray file does not turn Downloads into a project.
        try s.file("Downloads/package.json")
        _ = try write("Downloads/a.jpg", seed: 50, in: s); _ = try write("Downloads/b.jpg", seed: 50, in: s)
        #expect(try await scan(s).count == 2)
    }

    @Test func countsOnlySpaceThatComesBack() async throws {
        let s = try Sandbox()
        let a = try write("Pictures/a.jpg", seed: 1, in: s)
        // A clone and a second name take no space of their own.
        #expect(clonefile(a.path, s.workspace.home.appending(path: "Pictures/klon.jpg").path, 0) == 0)
        let b = try write("Pictures/b.jpg", seed: 2, in: s)
        try s.fm.linkItem(at: b, to: s.workspace.home.appending(path: "Pictures/havola.jpg"))
        #expect(try await scan(s).isEmpty)
        // With a real copy beside them, only that copy frees anything.
        _ = try write("Downloads/a2.jpg", seed: 1, in: s)
        let items = try await scan(s)
        #expect(items.count == 3 && items[0].size == 0 && items[1].size == 0)
        #expect(items[2].name == "a2.jpg" && items[2].size >= 200_000)
    }

    @Test func theLastCopyAlwaysStays() async throws {
        let s = try Sandbox(), remover = s.remover()
        for n in ["Pictures/a.jpg", "Pictures/b.jpg", "Downloads/c.jpg"] { _ = try write(n, seed: 1, in: s) }
        let items = try await scan(s)
        #expect(items.count == 3)
        // Even when everything is asked for.
        for i in items.dropLast() { #expect(s.exists(try await remover.moveToTrash(i).trashed)) }
        await #expect(throws: SafetyError.changedSinceScan("boşqa nusxasi qolmagan")) { try await remover.moveToTrash(items[2]) }
        #expect(s.exists(items[2].url))
    }

    @Test func looksAgainBeforeMoving() async throws {
        let s = try Sandbox(), remover = s.remover()
        for n in ["Pictures/a.jpg", "Pictures/b.jpg"] { _ = try write(n, seed: 1, in: s) }
        var items = try await scan(s)
        // The one that was to stay has been edited since: same size, other contents.
        _ = try write("Pictures/\(items[0].name)", seed: 1, changing: 90_000, in: s)
        await #expect(throws: SafetyError.changedSinceScan("boşqa nusxasi qolmagan")) { try await remover.moveToTrash(items[1]) }
        // The one to go has been edited since.
        await #expect(throws: SafetyError.changedSinceScan("fayl özgargan")) { try await remover.moveToTrash(items[0]) }
        _ = try write("Pictures/\(items[0].name)", seed: 1, in: s)
        items = try await scan(s)
        // In use by a program right now.
        let open = try FileHandle(forReadingFrom: items[1].url)
        #expect(OpenFiles.now().touch(items[1].url))
        try open.close()
        // A set from elsewhere, or a folder, never passes.
        guard case .copy(let twin) = items[1].kind else { return }
        let outside = CleanItem(url: try s.file("Library/x.jpg"), kind: .copy(twin), name: "", group: "", size: 1, verdict: .review)
        #expect(throws: SafetyError.outsideAllowedArea) { try SafetyGuard(s.workspace).check(outside) }
        let folder = CleanItem(url: s.workspace.home.appending(path: "Pictures"), kind: .copy(twin), name: "", group: "", size: 1, verdict: .review)
        #expect(throws: SafetyError.protectedPlace) { try SafetyGuard(s.workspace).check(folder) }
    }

    @Test func knowsACopyByItsName() {
        for n in ["IMG_1 (2).heic", "hisobot copy.pdf", "hisobot copy 3.pdf", "расм копия.jpg", "Copy of toy.jpg", "toy nusxasi.jpg"] { #expect(CopyScanner.looksCopied("/x/" + n), "\(n)") }
        for n in ["IMG_1.heic", "nusxa.pdf", "photocopy.jpg", "2024 (yoz).jpg", "IMG 2.jpg"] { #expect(!CopyScanner.looksCopied("/x/" + n), "\(n)") }
    }
}
