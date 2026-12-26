import CryptoKit
import Darwin
import Foundation
import Synchronization
import Testing
@testable import ChinniCore

/// Everything about a tree, read by means of its own: the freezer's own readings are what is being tested.
private func snapshot(_ root: URL) throws -> [String: String] {
    var out: [String: String] = [:], names: [UInt64: String] = [:]
    var paths = [""]
    let walker = FileManager.default.enumerator(atPath: root.path)!
    while let p = walker.nextObject() as? String { paths.append(p) }
    for p in paths.sorted() {
        let full = p.isEmpty ? root.path : root.path + "/" + p
        var st = stat()
        try #require(lstat(full, &st) == 0)
        var line = String(format: "%o fl%x u%d g%d m%ld.%ld b%ld.%ld", st.st_mode, st.st_flags, st.st_uid, st.st_gid,
                          st.st_mtimespec.tv_sec, st.st_mtimespec.tv_nsec, st.st_birthtimespec.tv_sec, st.st_birthtimespec.tv_nsec)
        if st.st_mode & S_IFMT == S_IFREG {
            line += " s\(st.st_size) " + SHA256.hash(data: try Data(contentsOf: URL(filePath: full))).description
            // Files that share one body are named after the first of them.
            if st.st_nlink > 1 { line += " =" + (names[st.st_ino] ?? p); names[st.st_ino] = names[st.st_ino] ?? p }
        }
        if st.st_mode & S_IFMT == S_IFLNK { line += " -> " + (try FileManager.default.destinationOfSymbolicLink(atPath: full)) }
        var list = [CChar](repeating: 0, count: 4096)
        let n = listxattr(full, &list, list.count, XATTR_NOFOLLOW)
        for name in list.prefix(max(0, n)).split(separator: 0).map({ String(decoding: $0.map { UInt8(bitPattern: $0) }, as: UTF8.self) }).sorted() where name != "com.apple.provenance" {
            var value = [UInt8](repeating: 0, count: 65_536)
            let size = getxattr(full, name, &value, value.count, 0, XATTR_NOFOLLOW)
            line += " [\(name)=\(value.prefix(max(0, size)).map { String($0, radix: 16) }.joined())]"
        }
        if let acl = acl_get_link_np(full, ACL_TYPE_EXTENDED) {
            if let text = acl_to_text(acl, nil) { line += " " + String(cString: text); acl_free(text) }
            acl_free(UnsafeMutableRawPointer(acl))
        }
        out[p] = line
    }
    return out
}

private func expectSame(_ a: [String: String], _ b: [String: String], _ at: SourceLocation = #_sourceLocation) {
    for k in Set(a.keys).union(b.keys).sorted() where a[k] != b[k] {
        Issue.record("\(k.isEmpty ? "(papka)" : k): \(a[k] ?? "yoʻq") ≠ \(b[k] ?? "yoʻq")", sourceLocation: at)
    }
}

extension Sandbox: @unchecked Sendable {
    func freezer() -> Freezer { var f = Freezer(workspace); f.room = { 1 << 50 }; return f }

    func project(_ url: URL) -> OldProject {
        OldProject(url: url, name: url.lastPathComponent, place: "~", kind: "Swift", size: 1, frozenSize: 1, lastUsed: Date(timeIntervalSince1970: 1_700_000_000), blocked: nil)
    }
    var inTrash: [String] { ((try? fm.contentsOfDirectory(atPath: workspace.trashOverride!.path)) ?? []) }
    var inFreezer: [String] { ((try? fm.contentsOfDirectory(atPath: workspace.freezer.path)) ?? []).filter { $0 != "README.txt" && $0 != ".qulf" } }

    /// Locks that would keep the sandbox itself from being removed.
    func unlock() {
        for args in [["/usr/bin/chflags", "-R", "nouchg,noschg", root.path], ["/bin/chmod", "-R", "-N", root.path], ["/bin/chmod", "-R", "u+rwX", root.path]] {
            _ = try? Command.run(URL(filePath: args[0]), Array(args.dropFirst()), timeout: 60)
        }
    }

    /// A repository in the middle of work, with everything in it that a careless copy loses.
    func nasty() throws -> URL {
        let repo = try repository()
        try commit(in: repo)
        try file("staged.txt", bytes: 500, in: repo); try git.run(["add", "staged.txt"], in: repo)
        try "changed".write(to: repo.appending(path: "a.txt"), atomically: false, encoding: .utf8)
        try git.run(["stash", "push", "-q", "-m", "eski iş", "a.txt"], in: repo)
        try "changed again".write(to: repo.appending(path: "a.txt"), atomically: false, encoding: .utf8)
        try git.run(["branch", "hech-qayerda-yoq"], in: repo)
        _ = try worktree("ichki", in: repo)
        try file("untracked/ğ ş ç ö.txt", bytes: 300_000, in: repo)
        try file("node_modules/x/index.js", bytes: 200_000, in: repo)
        try file(".env", in: repo)
        try file("empty.txt", bytes: 0, in: repo)
        try file("new\nline \"quote\".txt", in: repo)
        try file("sm\u{0438}\u{0306}le \u{0439} 🧊.txt", in: repo)
        try fm.createDirectory(at: repo.appending(path: "empty/deep/er"), withIntermediateDirectories: true)

        let run = try file("run.sh", in: repo); chmod(run.path, 0o755)
        let secret = try file("secret.key", in: repo); chmod(secret.path, 0o600)
        let odd = try file("odd", in: repo); chmod(odd.path, 0o4711)
        link(run.path, repo.appending(path: "run-too.sh").path)
        try fm.createSymbolicLink(atPath: repo.appending(path: "to-run").path, withDestinationPath: "run.sh")
        try fm.createSymbolicLink(atPath: repo.appending(path: "broken").path, withDestinationPath: "../nowhere/at all")
        try fm.createSymbolicLink(atPath: repo.appending(path: "outside").path, withDestinationPath: "/usr/bin")

        let tagged = try file("tagged.txt", in: repo)
        setxattr(tagged.path, "com.apple.metadata:_kMDItemUserTags", "qizil", 5, 0, 0)
        setxattr(tagged.path, "uz.sinov.katta", Array(repeating: UInt8(9), count: 9000), 9000, 0, 0)
        setxattr(repo.appending(path: "to-run").path, "uz.sinov", "x", 1, 0, XATTR_NOFOLLOW)
        setxattr(repo.path, "uz.sinov.ildiz", "y", 1, 0, 0)
        _ = try Command.run(URL(filePath: "/bin/chmod"), ["+a", "everyone deny delete", tagged.path], timeout: 10)
        let hidden = try file("hidden.txt", in: repo); chflags(hidden.path, UInt32(UF_HIDDEN))

        // Holes, and a file bigger than one block of the archive.
        let sparse = repo.appending(path: "sparse.bin")
        let fd = open(sparse.path, O_CREAT | O_RDWR, 0o644); pwrite(fd, "end", 3, 9_000_000); close(fd)
        var noise = [UInt8](repeating: 0, count: 700_000); arc4random_buf(&noise, noise.count)
        try Data(noise).write(to: repo.appending(path: "noise.bin"))

        let old = try file("old.txt", in: repo)
        try fm.setAttributes([.creationDate: Date(timeIntervalSince1970: 1_000_000_000), .modificationDate: Date(timeIntervalSince1970: 1_100_000_000.25)], ofItemAtPath: old.path)
        let closed = repo.appending(path: "closed"); try file("closed/in.txt", in: repo); chmod(closed.path, 0o555)
        let locked = try file("locked.txt", in: repo); chflags(locked.path, UInt32(UF_IMMUTABLE))
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_200_000_000)], ofItemAtPath: repo.appending(path: "empty/deep").path)
        return repo
    }
}

@Suite(.serialized) struct FreezerTests {
    @Test func bringsBackExactlyWhatWasThere() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo), status = try s.git.run(["status", "--porcelain=v2"], in: repo), log = try s.git.run(["log", "--all", "--oneline"], in: repo)
        let steps = Mutex<[FreezeProgress]>([])
        let (frozen, removed) = try await s.freezer().freeze(s.project(repo), remover: s.remover()) { p in steps.withLock { $0.append(p) } }

        #expect(!s.exists(repo) && s.inTrash.count == 1 && s.inFreezer == ["repo"])
        expectSame(before, try snapshot(removed.trashed!))
        #expect(s.freezer().list() == [frozen] && !frozen.isTaken && frozen.original == repo && frozen.saved > 0)
        let shares = steps.withLock { $0.map(\.share) }
        #expect(shares == shares.sorted() && shares.last == 1 && shares.count > 4)

        // Only now is the original erased for good; from here on the archive is all there is.
        try s.remover().erase(removed)
        #expect(s.inTrash.isEmpty)
        let thawed = try await s.freezer().thaw(frozen, remover: s.remover())
        #expect(thawed.url == repo && !thawed.isElsewhere && thawed.trashed != nil && s.inFreezer.isEmpty)
        expectSame(before, try snapshot(repo))
        #expect(try s.git.run(["fsck", "--full", "--strict"], in: repo).contains("error") == false)
        #expect(try s.git.run(["status", "--porcelain=v2"], in: repo) == status && s.git.run(["log", "--all", "--oneline"], in: repo) == log)
        #expect(try s.git.run(["stash", "list"], in: repo).contains("eski iş"))
        #expect(try s.git.run(["status", "--porcelain"], in: repo.appending(path: ".claude/worktrees/ichki")).isEmpty)
    }

    /// A person without Cubeam double-clicks the file. The command below is the same library that Finder uses.
    @Test func opensWithoutTheApp() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        let (frozen, _) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        let out = s.root.appending(path: "out")
        try s.fm.createDirectory(at: out, withIntermediateDirectories: true)
        _ = try Command.run(URL(filePath: "/usr/bin/aa"), ["extract", "-i", frozen.archive.path, "-d", out.path], timeout: 60)
        expectSame(before, try snapshot(out))
    }

    // MARK: Interruptions

    private struct Cut: Error {}

    @Test(arguments: [Freezer.Moment.packed, .compared, .named])
    func brokenOffBeforeTheMoveLeavesTheOriginal(_ moment: Freezer.Moment) async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        var f = s.freezer()
        f.at = { if $0 == moment { throw Cut() } }
        await #expect(throws: Cut.self) { try await f.freeze(s.project(repo), remover: s.remover()) }
        expectSame(before, try snapshot(repo))
        #expect(s.inTrash.isEmpty && s.inFreezer.isEmpty)
    }

    @Test func brokenOffAfterTheMoveKeepsTheArchive() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        var f = s.freezer()
        f.at = { if $0 == .trashed { throw Cut() } }
        await #expect(throws: Cut.self) { try await f.freeze(s.project(repo), remover: s.remover()) }
        #expect(!s.exists(repo) && s.inTrash.count == 1)
        _ = try await s.freezer().thaw(try #require(s.freezer().list().first), remover: s.remover())
        expectSame(before, try snapshot(repo))
    }

    @Test func brokenOffThawKeepsTheArchive() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        let (frozen, _) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        var f = s.freezer()
        f.at = { if $0 == .unpacked { throw Cut() } }
        await #expect(throws: Cut.self) { try await f.thaw(frozen, remover: s.remover()) }
        #expect(!s.exists(repo) && s.inFreezer == ["repo"])

        // Broken off when the project already stands in its place: both are whole, and the person may let the copy go.
        f.at = { if $0 == .placed { throw Cut() } }
        await #expect(throws: Cut.self) { try await f.thaw(frozen, remover: s.remover()) }
        expectSame(before, try snapshot(repo))
        let left = try #require(s.freezer().list().first)
        #expect(left.isTaken)
        _ = try await s.remover().moveToTrash(try #require(Freezer.spare(left)))
        #expect(s.inFreezer.isEmpty && s.exists(repo))
    }

    /// What a power cut leaves: hidden, half-made folders, some of them locked.
    @Test func tidiesOnlyItsOwnHalfMadeFolders() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let (frozen, _) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        for name in [".muzlayapti-1", ".eriyapti-2/x/closed"] { try s.file("\(name)/a", in: s.workspace.freezer) }
        chflags(s.workspace.freezer.appending(path: ".muzlayapti-1/a").path, UInt32(UF_IMMUTABLE))
        chmod(s.workspace.freezer.appending(path: ".eriyapti-2/x/closed").path, 0o555)
        try s.file("odamniki/a", in: s.workspace.freezer)
        s.freezer().tidy()
        #expect(Set(s.inFreezer) == ["repo", "odamniki"] && s.freezer().list() == [frozen])
    }

    @Test func stopsWhenAsked() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        for step in [FreezeProgress.Step.pressing, .checking] {
            let halt = Halt()
            await #expect(throws: FreezeError.stopped) { try await s.freezer().freeze(s.project(repo), remover: s.remover(), halt: halt) { if $0.step == step { halt.stop() } } }
            #expect(s.inFreezer.isEmpty && s.inTrash.isEmpty)
        }
        expectSame(before, try snapshot(repo))
        let (frozen, _) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        for step in [FreezeProgress.Step.laying, .checking] {
            let halt = Halt()
            await #expect(throws: FreezeError.stopped) { try await s.freezer().thaw(frozen, remover: s.remover(), halt: halt) { if $0.step == step { halt.stop() } } }
            #expect(s.inFreezer == ["repo"] && !s.exists(repo))
        }
    }

    // MARK: Changes and damage

    @Test(arguments: [Freezer.Moment.packed, .compared])
    func noticesWorkDoneMeanwhile(_ moment: Freezer.Moment) async throws {
        for change in 0..<4 {
            let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
            var f = s.freezer()
            f.at = {
                guard $0 == moment else { return }
                switch change {
                case 0: try s.file("new-one.txt", in: repo)
                case 1: try s.fm.removeItem(at: repo.appending(path: "empty/deep/er"))
                case 2: chmod(repo.appending(path: "run.sh").path, 0o700)
                // Same length, and the old time put back: only the disk itself knows.
                default:
                    let u = repo.appending(path: "old.txt"), date = try s.fm.attributesOfItem(atPath: u.path)[.modificationDate]!
                    let h = try FileHandle(forWritingTo: u); try h.write(contentsOf: Data([1])); try h.close()
                    try s.fm.setAttributes([.modificationDate: date], ofItemAtPath: u.path)
                }
            }
            await #expect(throws: FreezeError.self) { try await f.freeze(s.project(repo), remover: s.remover()) }
            #expect(s.exists(repo) && s.inFreezer.isEmpty && s.inTrash.isEmpty, "\(change)")
        }
    }

    @Test func aDamagedArchiveIsNeverTrusted() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let (frozen, removed) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        let whole = try Data(contentsOf: frozen.archive)
        for spoil in [{ (d: Data) in var d = d; d[d.count / 2] ^= 1; return d }, { $0.dropLast(100) }, { $0 + Data([0]) }] {
            try spoil(whole).write(to: frozen.archive)
            // The original in the Trash is now the good copy, and must not be erased.
            #expect(throws: FreezeError.damaged) { try s.remover().erase(removed) }
            #expect(s.exists(removed.trashed))
            await #expect(throws: FreezeError.damaged) { try await s.freezer().thaw(frozen, remover: s.remover()) }
            #expect(!s.exists(repo) && s.inFreezer == ["repo"] && s.exists(frozen.archive))
        }
        // The same without the record: the archive has to speak for itself.
        try s.fm.removeItem(at: frozen.folder.appending(path: "muz.json"))
        var d = whole; d[d.count / 2] ^= 1
        try d.write(to: frozen.archive)
        await #expect(throws: FreezeError.damaged) { try await s.freezer().thaw(frozen, remover: s.remover()) }
        #expect(throws: FreezeError.damaged) { try s.remover().erase(removed) }
        #expect(s.exists(removed.trashed) && s.inFreezer == ["repo"])
    }

    // MARK: Room

    @Test func aFullDiskLosesNothing() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        var f = s.freezer()
        f.room = { 1000 }
        await #expect(throws: FreezeError.noRoom) { try await f.freeze(s.project(repo), remover: s.remover()) }
        // It fills up in the middle.
        let asked = Mutex(0)
        f.room = { asked.withLock { $0 += 1; return $0 > 1 ? 1000 : 1 << 50 } }
        await #expect(throws: FreezeError.noRoom) { try await f.freeze(s.project(repo), remover: s.remover()) }
        expectSame(before, try snapshot(repo))
        #expect(s.inFreezer.isEmpty && s.inTrash.isEmpty)

        let (frozen, _) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        f.room = { Freezer.reserve + 1_000_000 }
        await #expect(throws: FreezeError.noRoom) { try await f.thaw(frozen, remover: s.remover()) }
        #expect(!s.exists(repo) && s.inFreezer == ["repo"])
    }

    /// A small disk of its own, really filled to the last block.
    @Test func aDiskThatIsReallyFullLosesNothing() async throws {
        let s = try Sandbox(), disk = try SmallDisk(in: s.root, megabytes: 60); defer { disk.eject() }
        let tiny = Workspace.sandbox(disk.url), repo = tiny.home.appending(path: "loyiha"), remover = Remover(tiny, git: nil, runningApps: { [] })
        try s.fm.createDirectory(at: repo, withIntermediateDirectories: true)
        // Presses to about two thirds: more than is left on the disk.
        var half = [UInt8](repeating: 0, count: 24_000_000); arc4random_buf(&half, half.count)
        for i in stride(from: 0, to: half.count, by: 3) { half[i] = 0 }
        try Data(half).write(to: repo.appending(path: "a.bin"))
        try disk.fill(leaving: 6_000_000)
        let before = try snapshot(repo)
        var f = Freezer(tiny)
        f.room = { 1 << 50 }
        await #expect(throws: FreezeError.noRoom) { try await f.freeze(s.project(repo), remover: remover) }
        expectSame(before, try snapshot(repo))
        #expect(f.list().isEmpty)

        // Room enough to freeze, but not to come back.
        try s.fm.removeItem(at: tiny.home.appending(path: "fill"))
        let (frozen, removed) = try await f.freeze(s.project(repo), remover: remover)
        try remover.erase(removed)
        try disk.fill(leaving: 6_000_000)
        await #expect(throws: (any Error).self) { try await f.thaw(frozen, remover: remover) }
        #expect(!s.exists(repo) && f.list() == [frozen])
        try s.fm.removeItem(at: tiny.home.appending(path: "fill"))
        _ = try await f.thaw(frozen, remover: remover)
        expectSame(before, try snapshot(repo))
    }

    // MARK: Places

    @Test func neverWritesOverWhatTookTheOldPlace() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        let (_, _) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        try s.file("boshqa.txt", in: repo)
        let frozen = try #require(s.freezer().list().first)
        #expect(frozen.isTaken)
        // Something else of the same name proves nothing: the only copy stays.
        await #expect(throws: FreezeError.self) { try await s.remover().moveToTrash(try #require(Freezer.spare(frozen))) }
        #expect(s.inFreezer == ["repo"])
        let thawed = try await s.freezer().thaw(frozen, remover: s.remover())
        #expect(thawed.isElsewhere && thawed.url.lastPathComponent == "repo 2")
        #expect(try s.fm.contentsOfDirectory(atPath: repo.path) == ["boshqa.txt"])
        expectSame(before, try snapshot(thawed.url))
    }

    @Test func worksWithoutTheRecordAndIgnoresABadOne() async throws {
        let s = try Sandbox(), repo = try s.nasty(); defer { s.unlock() }
        let before = try snapshot(repo)
        let (frozen, _) = try await s.freezer().freeze(s.project(repo), remover: s.remover())
        let note = frozen.folder.appending(path: "muz.json")
        let text = try String(contentsOf: note, encoding: .utf8)
        #expect(text.contains("Projects/repo"))
        try text.replacingOccurrences(of: "Projects/repo", with: "../../etc/x").write(to: note, atomically: true, encoding: .utf8)
        #expect(try #require(s.freezer().list().first).original == s.workspace.home.appending(path: "repo"))
        try s.fm.removeItem(at: note)
        let bare = try #require(s.freezer().list().first)
        #expect(bare.record == nil && bare.name == "repo")
        let thawed = try await s.freezer().thaw(bare, remover: s.remover())
        #expect(thawed.url == s.workspace.home.appending(path: "repo"))
        expectSame(before, try snapshot(thawed.url))
    }

    @Test func twoOfOneNameLieSideBySide() async throws {
        let s = try Sandbox()
        for place in ["a/dokon", "b/dokon"] { try s.file("\(place)/x.txt", bytes: 100_000) }
        for place in ["a/dokon", "b/dokon"] { _ = try await s.freezer().freeze(s.project(s.workspace.home.appending(path: place)), remover: s.remover()) }
        #expect(Set(s.inFreezer) == ["dokon", "dokon 2"])
        for f in s.freezer().list() { _ = try await s.freezer().thaw(f, remover: s.remover()) }
        #expect(s.exists(s.workspace.home.appending(path: "a/dokon/x.txt")) && s.exists(s.workspace.home.appending(path: "b/dokon/x.txt")))
    }

    // MARK: What it refuses

    @Test func refusesWhatItCouldNotBringBack() async throws {
        let s = try Sandbox(); defer { s.unlock() }
        func refused(_ path: String, _ expected: FreezeError, _ make: (URL) throws -> Void) async throws {
            let url = s.workspace.home.appending(path: path)
            try s.file("x.txt", bytes: 100_000, in: url)
            try make(url)
            await #expect(throws: expected) { try await s.freezer().freeze(s.project(url), remover: s.remover()) }
            #expect(s.exists(url) && s.inFreezer.isEmpty && s.inTrash.isEmpty)
        }
        try await refused("a", .unreadable("no.txt")) { let f = try s.file("no.txt", in: $0); chmod(f.path, 0) }
        try await refused("b", .unreadable("no")) { let d = $0.appending(path: "no"); try s.fm.createDirectory(at: d, withIntermediateDirectories: true); chmod(d.path, 0) }
        try await refused("c", .special("pipe")) { mkfifo($0.appending(path: "pipe").path, 0o600) }
        try s.fm.removeItem(at: s.workspace.home.appending(path: "c"))
        try await refused("d", .noGain) {
            var noise = [UInt8](repeating: 0, count: 3_000_000); arc4random_buf(&noise, noise.count)
            try Data(noise).write(to: $0.appending(path: "noise"))
        }
    }

    @Test func leavesAloneWhatIsStillNeeded() async throws {
        let s = try Sandbox(), repo = try s.repository(), scanner = ProjectScanner(s.workspace)
        // Git and Spotlight may still be looking at something made a moment ago.
        try s.freezer().waitUntilFree(repo)

        let sleeper = Process()
        sleeper.executableURL = URL(filePath: "/bin/sleep"); sleeper.arguments = ["30"]; sleeper.currentDirectoryURL = repo
        try sleeper.run()
        #expect(scanner.obstacle(to: repo) == "Hozir işlatilmoqda")
        sleeper.terminate(); sleeper.waitUntilExit()

        let outside = s.workspace.home.appending(path: "Projects/repo-fix")
        try s.git.run(["worktree", "add", "-q", "-b", "fix", outside.path], in: repo)
        #expect(scanner.obstacle(to: repo) == "Taşqarida uning nusxasi bor: \("repo-fix")")
        await #expect(throws: FreezeError.self) { try await s.freezer().freeze(s.project(repo), remover: s.remover()) }
        try s.git.run(["worktree", "remove", outside.path], in: repo)

        try s.git.run(["clone", "-q", "--shared", repo.path, s.workspace.home.appending(path: "Projects/shared").path], in: s.root)
        #expect(scanner.obstacle(to: repo) == "Boşqa loyiha uning git tarixiga tayanadi: \("shared")")
        #expect(scanner.obstacle(to: s.workspace.home.appending(path: "Projects/shared")) == nil)
        try s.fm.removeItem(at: s.workspace.home.appending(path: "Projects/shared"))

        let agent = s.workspace.library.appending(path: "LaunchAgents/uz.sinov.plist")
        try s.fm.createDirectory(at: agent.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["ProgramArguments": ["\(repo.path)/run.sh"]], format: .binary, options: 0).write(to: agent)
        #expect(scanner.obstacle(to: repo) == "macOS undan özi foydalanadi: \("uz.sinov")")
    }

    // MARK: What the review found

    /// Somebody opens the project while it is being pressed and only reads for now. The folder must not leave from under them.
    @Test func doesNotTakeAFolderSomebodyStandsIn() async throws {
        let s = try Sandbox(), url = s.workspace.home.appending(path: "dokon")
        try s.file("dokon/x.txt", bytes: 300_000)
        let sitter = Process()
        sitter.executableURL = URL(filePath: "/bin/sleep"); sitter.arguments = ["60"]; sitter.currentDirectoryURL = url
        defer { if sitter.isRunning { sitter.terminate() } }
        var f = s.freezer()
        f.at = { if $0 == .named { try sitter.run() } }
        await #expect(throws: FreezeError.blocked("Hozir işlatilmoqda")) { try await f.freeze(s.project(url), remover: s.remover()) }
        #expect(s.exists(url.appending(path: "x.txt")) && s.inTrash.isEmpty && s.inFreezer.isEmpty)
    }

    /// Whatever is done to the folder in the Trash, or put in its place there, is never erased with it.
    @Test func erasesOnlyWhatWasFrozen() async throws {
        let s = try Sandbox(), home = s.workspace.home
        for name in ["bir", "ikki", "uch", "tort"] { try s.file("\(name)/x.txt", bytes: 300_000) }
        func freeze(_ name: String) async throws -> (Removed, URL) {
            let (_, r) = try await s.freezer().freeze(s.project(home.appending(path: name)), remover: s.remover())
            return (r, try #require(r.trashed))
        }
        // Worked on in the Trash.
        let (one, a) = try await freeze("bir")
        try s.file("yangi.txt", in: a)
        #expect(throws: FreezeError.changed) { try s.remover().erase(one) }
        #expect(s.exists(a.appending(path: "yangi.txt")) && s.exists(a.appending(path: "x.txt")))
        // Taken out, and another folder thrown away under the same name.
        let (two, b) = try await freeze("ikki")
        try s.fm.moveItem(at: b, to: home.appending(path: "ikki"))
        try s.file("boshqa.txt", in: b)
        #expect(throws: FreezeError.changed) { try s.remover().erase(two) }
        #expect(s.exists(b.appending(path: "boshqa.txt")) && s.exists(home.appending(path: "ikki/x.txt")))
        // Somebody stands in it.
        let (three, c) = try await freeze("uch"), sitter = Process()
        sitter.executableURL = URL(filePath: "/bin/sleep"); sitter.arguments = ["60"]; sitter.currentDirectoryURL = c
        try sitter.run()
        #expect(throws: FreezeError.blocked("Hozir işlatilmoqda")) { try s.remover().erase(three) }
        #expect(s.exists(c.appending(path: "x.txt")))
        sitter.terminate(); sitter.waitUntilExit()
        try s.remover().erase(three)
        #expect(!s.exists(c))
        // Untouched: goes as before.
        let (four, d) = try await freeze("tort")
        try s.remover().erase(four)
        #expect(!s.exists(d) && s.freezer().list().count == 4)
    }

    /// Holes take no room, so a big empty disk image does not need its full size to come back.
    @Test func holesNeedNoRoom() async throws {
        let s = try Sandbox(), url = s.workspace.home.appending(path: "mashina")
        try s.file("mashina/x.txt", bytes: 300_000)
        let image = url.appending(path: "disk.img"), fd = open(image.path, O_CREAT | O_RDWR, 0o644)
        pwrite(fd, "end", 3, 400_000_000); close(fd)
        let before = try snapshot(url), facts = try TreeFacts.read(url)
        #expect(facts.bytes > 400_000_000 && facts.room < 2_000_000)
        let (frozen, _) = try await s.freezer().freeze(s.project(url), remover: s.remover())
        var tight = s.freezer()
        tight.room = { Freezer.reserve + 50_000_000 }
        _ = try await tight.thaw(frozen, remover: s.remover())
        expectSame(before, try snapshot(url))
        var st = stat()
        #expect(lstat(image.path, &st) == 0 && Int64(st.st_blocks) * 512 < 5_000_000)
    }

    /// What could not be laid out again is refused at once, not found out when the original is gone.
    @Test func refusesWhatCouldNotComeBack() async throws {
        let s = try Sandbox(), home = s.workspace.home
        defer { s.unlock() }
        // Fits where it is, but not in the deeper folder where it is laid out first.
        let deep = home.appending(path: "chuqur")
        try s.file("chuqur/x.txt", bytes: 300_000)
        var tail = "", left = Int(PATH_MAX) - 20 - deep.path.utf8.count
        while left > 0 { let n = min(left, 200); tail += "/" + String(repeating: "a", count: n - 1); left -= n }
        try s.fm.createDirectory(atPath: deep.path + tail, withIntermediateDirectories: true)
        let long = String(tail.dropFirst())
        await #expect(throws: FreezeError.tooDeep(long)) { try await s.freezer().freeze(s.project(deep), remover: s.remover()) }
        // An access list that forbids giving the file its times back.
        try s.file("qulf/x.txt", bytes: 300_000)
        _ = try Command.run(URL(filePath: "/bin/chmod"), ["+a", "everyone deny writeattr", home.appending(path: "qulf/x.txt").path], timeout: 10)
        await #expect(throws: FreezeError.barred("x.txt")) { try await s.freezer().freeze(s.project(home.appending(path: "qulf")), remover: s.remover()) }
        #expect(s.exists(home.appending(path: "chuqur/x.txt")) && s.exists(home.appending(path: "qulf/x.txt")) && s.inTrash.isEmpty && s.inFreezer.isEmpty)
    }

    // MARK: The gate

    @Test func theGateKeepsTheFreezerShut() async throws {
        let s = try Sandbox(), gate = SafetyGuard(s.workspace), home = s.workspace.home
        try s.file("dokon/x.txt", bytes: 100_000)
        let (frozen, _) = try await s.freezer().freeze(s.project(home.appending(path: "dokon")), remover: s.remover())
        func item(_ url: URL, _ kind: CleanItem.Kind) -> CleanItem { CleanItem(url: url, kind: kind, name: "x", group: "x", size: 1, verdict: .safe) }
        for url in [s.workspace.freezer, frozen.folder, frozen.archive] {
            #expect(throws: SafetyError.protectedPlace) { try gate.check(item(url, .largeFile)) }
            #expect(throws: SafetyError.protectedPlace) { try gate.check(item(url, .project(frozen))) }
        }
        let proof = Freezer.Proof(project: home, tree: nil)
        for url in [s.workspace.freezer, frozen.archive, home.appending(path: "Documents")] {
            try? s.fm.createDirectory(at: home.appending(path: "Documents"), withIntermediateDirectories: true)
            #expect(throws: SafetyError.outsideAllowedArea) { try gate.check(item(url, .thawed(proof))) }
        }

        for path in ["Documents", "Desktop", "Library/x", ".hidden/x"] { try s.file("\(path)/a.txt") }
        for path in ["Documents", "Desktop", "Library/x", ".hidden/x"] { #expect(throws: SafetyError.protectedPlace) { try gate.check(item(home.appending(path: path), .project(frozen))) } }
        #expect(throws: SafetyError.self) { try gate.check(item(home, .project(frozen))) }
        #expect(throws: SafetyError.outsideAllowedArea) { try gate.check(item(s.root.appending(path: "Applications"), .project(frozen))) }

        // Another folder than the one that was frozen, and one changed since.
        try s.file("boshqa/x.txt")
        await #expect(throws: FreezeError.damaged) { try await s.remover().moveToTrash(item(home.appending(path: "boshqa"), .project(frozen))) }
        try s.file("dokon/x.txt", bytes: 5)
        await #expect(throws: FreezeError.changed) { try await s.remover().moveToTrash(item(home.appending(path: "dokon"), .project(frozen))) }
        #expect(s.exists(home.appending(path: "dokon/x.txt")) && s.exists(home.appending(path: "boshqa/x.txt")))
    }

    /// Projects frozen while the app was called Chinni stay where they are and go on working; only a new person gets the new name.
    @Test func theFolderFromBeforeStaysInUse() async throws {
        let s = try Sandbox(), home = s.workspace.home, new = home.appending(path: "Cubeam Muzlatgich"), old = home.appending(path: "Chinni Muzlatgich")
        #expect(s.workspace.freezer == new && s.workspace.freezers.isEmpty)
        for name in ["yangi", "eski", "yana"] { try s.file("\(name)/x.txt", bytes: 100_000) }
        let (first, _) = try await s.freezer().freeze(s.project(home.appending(path: "yangi")), remover: s.remover())
        #expect(first.folder.path.hasPrefix(new.path + "/"))

        // As it looks on the Mac of somebody who froze projects before.
        try s.fm.moveItem(at: new, to: old)
        #expect(s.workspace.freezer == old && s.freezer().list().map(\.name) == ["yangi"])
        let (second, _) = try await s.freezer().freeze(s.project(home.appending(path: "eski")), remover: s.remover())
        #expect(second.folder.path.hasPrefix(old.path + "/") && !s.exists(new))

        // Both, after a backup was brought back: everything is seen, comes back, and is kept from all others.
        try s.fm.createDirectory(at: new, withIntermediateDirectories: true)
        try s.fm.moveItem(at: old.appending(path: "yangi"), to: new.appending(path: "yangi"))
        #expect(Set(s.freezer().list().map(\.name)) == ["yangi", "eski"])
        let gate = SafetyGuard(s.workspace)
        for url in [new, old, new.appending(path: "yangi"), old.appending(path: "eski")] {
            #expect(throws: SafetyError.protectedPlace) { try gate.check(CleanItem(url: url, kind: .largeFile, name: "x", group: "x", size: 1, verdict: .safe)) }
        }
        for f in s.freezer().list() { _ = try await s.freezer().thaw(f, remover: s.remover()) }
        #expect(s.freezer().list().isEmpty && s.exists(home.appending(path: "yangi/x.txt")) && s.exists(home.appending(path: "eski/x.txt")))
    }

    @Test(arguments: Workspace.freezerNames) func otherSectionsDoNotSeeTheFreezer(_ folder: String) async throws {
        let s = try Sandbox(), inside = s.workspace.home.appending(path: folder).appending(path: "dokon")
        for name in ["dokon.aar", "rasm.jpg"] {
            let u = try s.file(name, bytes: 300_000, in: inside)
            let h = try FileHandle(forWritingTo: u); try h.truncate(atOffset: 0)
            // Really takes its room, so the scanner of big files would see it.
            var want = fstore_t(fst_flags: UInt32(F_ALLOCATEALL), fst_posmode: F_PEOFPOSMODE, fst_offset: 0, fst_length: 120_000_000, fst_bytesalloc: 0)
            try #require(withUnsafeMutablePointer(to: &want) { fcntl(h.fileDescriptor, F_PREALLOCATE, $0) } != -1)
            try h.truncate(atOffset: 120_000_000); try h.close()
        }
        #expect(try await LargeFileScanner(s.workspace).scan { _ in }.isEmpty)
        #expect(!EverydayFiles.isOrdinary(inside.path + "/dokon.aar", home: s.workspace.home))
        #expect(try await ProjectScanner(s.workspace).scan { _ in }.isEmpty)
    }

    // MARK: Finding projects

    @Test func findsProjectsAndTheirAge() async throws {
        let s = try Sandbox(), home = s.workspace.home, old = Date(timeIntervalSinceNow: -400 * 86_400), months = Date(timeIntervalSinceNow: -90 * 86_400)
        func date(_ d: Date, _ path: String) throws { try s.fm.setAttributes([.modificationDate: d], ofItemAtPath: home.appending(path: path).path) }
        // A Unity game with a solution file beside it.
        try s.file("Games/uy/ProjectSettings/a.asset"); try s.file("Games/uy/uy.sln"); try s.file("Games/uy/Assets/b.bin", bytes: 6_000_000)
        try s.file("Games/uy/Library/new.bin")
        for f in ["ProjectSettings/a.asset", "uy.sln", "Assets/b.bin"] { try date(old, "Games/uy/\(f)") }
        // Several repositories under a folder that has a stray package.json of its own.
        try s.file("Work/package.json")
        for name in ["bir", "ikki"] {
            let u = home.appending(path: "Work/\(name)")
            try s.file("a.bin", bytes: 6_000_000, in: u)
            try s.git.run(["init", "-q"], in: u)
        }
        try date(months, "Work/ikki/a.bin")
        for f in ["HEAD"] { try date(months, "Work/ikki/.git/\(f)") }
        // Too small, a worktree, and things that are nobody's project.
        try s.file("Work/kichik/package.json")
        try s.file("Work/daraxt/.git"); try s.file("Work/daraxt/a.bin", bytes: 6_000_000)
        try s.file("Documents/package.json"); try s.file("Documents/a.bin", bytes: 6_000_000)
        try s.file("Library/x/package.json"); try s.file("Library/x/a.bin", bytes: 6_000_000)

        let found = try await ProjectScanner(s.workspace).scan { _ in }, byName = Dictionary(uniqueKeysWithValues: found.map { ($0.name, $0) })
        #expect(Set(byName.keys) == ["uy", "bir", "ikki"])
        #expect(byName["uy"]?.kind == "Unity" && byName["uy"]?.age == .halfYear && byName["uy"]?.place == "~/Games")
        #expect(byName["ikki"]?.age == .months && byName["bir"]?.age == .recent)
        #expect(found.allSatisfy { $0.blocked == nil && $0.size > 6_000_000 && $0.frozenSize < $0.size / 10 })
    }

    @Test func theGuessIsCloseToTheTruth() async throws {
        let s = try Sandbox(), url = s.workspace.home.appending(path: "loyiha")
        for i in 0..<60 {
            var bytes = [UInt8](repeating: 0, count: 200_000); arc4random_buf(&bytes, bytes.count)
            for j in bytes.indices where j % 4 != 0 || i % 3 == 0 { bytes[j] = UInt8(j % 50) }
            try s.file("package.json", in: url)
            try s.fm.createDirectory(at: url.appending(path: "src"), withIntermediateDirectories: true)
            try Data(bytes).write(to: url.appending(path: "src/\(i).bin"))
        }
        let guess = try #require(try await ProjectScanner(s.workspace).scan { _ in }.first)
        let (frozen, _) = try await s.freezer().freeze(guess, remover: s.remover())
        #expect(abs(Double(guess.frozenSize) / Double(frozen.archiveSize) - 1) < 0.25, "\(guess.frozenSize) ≠ \(frozen.archiveSize)")
    }
}

/// A disk of its own in one file, unseen by Finder.
private final class SmallDisk {
    let url: URL
    private var isOut = false
    init(in folder: URL, megabytes: Int) throws {
        let image = folder.appending(path: "disk.dmg")
        url = folder.appending(path: "disk")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let tool = URL(filePath: "/usr/bin/hdiutil")
        _ = try Command.run(tool, ["create", "-quiet", "-size", "\(megabytes)m", "-fs", "APFS", "-volname", "chinni-sinov", image.path], timeout: 60)
        _ = try Command.run(tool, ["attach", "-quiet", "-nobrowse", "-owners", "on", "-mountpoint", url.path, image.path], timeout: 60)
        for f in ["home", "Applications"] { try FileManager.default.createDirectory(at: url.appending(path: f), withIntermediateDirectories: true) }
    }
    func fill(leaving: Int64) throws {
        let file = url.appending(path: "home/fill")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        let h = try FileHandle(forWritingTo: file)
        defer { try? h.close() }
        var room = statfs()
        while statfs(url.path, &room) == 0, Int64(room.f_bavail) * Int64(room.f_bsize) > leaving { try h.write(contentsOf: Data(repeating: 1, count: 1_000_000)); try h.synchronize() }
    }
    func eject() { if !isOut { isOut = true; _ = try? Command.run(URL(filePath: "/usr/bin/hdiutil"), ["detach", "-quiet", "-force", url.path], timeout: 60) } }
    deinit { eject() }
}
