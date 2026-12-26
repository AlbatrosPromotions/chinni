import CryptoKit
import Darwin
import Foundation
import UniformTypeIdentifiers

/// One of several files with exactly the same contents.
public struct Twin: Sendable, Equatable, Codable {
    /// The same for all files of one set.
    public let set: String
    /// Where the rest of the set was found. One of them has to be there when this file goes.
    public let others: [URL]
    let size: Int64
    let modified: Int64
    /// False when the blocks also belong to another file (an APFS clone or a hard link): removing it would free nothing.
    public let freesSpace: Bool
}

/// Files saved more than once, found by what is in them and never by their name.
/// Only the person's own folders are read: not Library, not hidden places, not the inside of apps, photo libraries or projects.
public struct CopyScanner: Sendable {
    /// Below these, a copy is not worth the person's look.
    static let minimum: Int64 = 1_000_000, minimumPicture: Int64 = 100_000

    let workspace: Workspace
    public init(_ workspace: Workspace) { self.workspace = workspace }

    struct Found: Sendable {
        var path: String, inode: UInt64, size: Int64, modified: Int64, created: Double
        /// What comes back when only this file goes.
        var bytes: Int64, freesSpace: Bool
    }

    /// The first item of each set is the one that is best kept.
    public func scan(progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress)
        var st = stat()
        guard lstat(workspace.home.path, &st) == 0 else { return [] }
        let device = st.st_dev
        let top = (try? FileManager.default.contentsOfDirectory(at: workspace.home, includingPropertiesForKeys: nil)) ?? []
        let all = try await concurrentMap(top) { try gather($0, device, meter) }.flatMap { $0 }
        // Two names of one file on the disk are one file.
        var known = Set<UInt64>()
        let bySize = Dictionary(grouping: all.filter { known.insert($0.inode).inserted }, by: \.size)
        // Most files of equal size already differ in a few places, so few are read whole.
        let sampled = try await regroup(bySize.map { Pack(key: "\($0)", files: $1) }) { Self.sample($0) }
        let same = try await regroup(sampled) { f in meter.note(path: f.path); return try Self.digest(f) }
        var sets: [(freed: Int64, items: [CleanItem])] = []
        for pack in same {
            let items = self.items(pack), freed = items.dropFirst().reduce(0) { $0 + $1.size }
            meter.note(path: items[0].url.path, bytes: freed, items: items.count - 1)
            sets.append((freed, items))
        }
        return sets.sorted { ($0.freed, $0.items[0].id) > ($1.freed, $1.items[0].id) }.flatMap(\.items)
    }

    private struct Pack: Sendable {
        var key: String, files: [Found]
        /// Of files that share blocks one always stays, so there has to be another that would free something.
        var isWorthIt: Bool { files.count > 1 && files.contains(where: \.freesSpace) }
    }

    private func regroup(_ packs: [Pack], by key: @escaping @Sendable (Found) throws -> String?) async throws -> [Pack] {
        let files = packs.filter(\.isWorthIt).flatMap { p in p.files.map { (p.key, $0) } }
        let keys: [[String]] = try await concurrentMap(files) { f in try key(f.1).map { [$0] } ?? [] }
        var sets: [String: Pack] = [:]
        for (f, key) in zip(files, keys) where !key.isEmpty {
            let id = f.0 + "-" + key[0]
            sets[id, default: Pack(key: id, files: [])].files.append(f.1)
        }
        return sets.values.filter(\.isWorthIt)
    }

    private func items(_ pack: Pack) -> [CleanItem] {
        let files = Self.bestFirst(pack.files, home: workspace.home), urls = files.map { URL(filePath: $0.path) }, group = Self.group(of: urls[0])
        return zip(files, urls).map { f, url in
            let date = Date(timeIntervalSince1970: Double(f.modified) / 1e9)
            let twin = Twin(set: pack.key, others: urls.filter { $0 != url }, size: f.size, modified: f.modified, freesSpace: f.freesSpace)
            let folder = url.deletingLastPathComponent().path.replacingOccurrences(of: workspace.home.path, with: "~")
            return CleanItem(url: url, kind: .copy(twin), name: url.lastPathComponent, group: group, note: .plain(folder), size: f.bytes,
                             lastUsed: LastUse.date(f.path, modified: date, accessed: date), verdict: .review)
        }
    }

    // MARK: Finding

    /// A folder holding one of these is somebody's project: equal files in it belong there.
    private static let projects: Set<String> = [
        ".git", ".hg", ".svn", "package.json", "Package.swift", "composer.json", "pubspec.yaml", "Cargo.toml", "go.mod", "pyproject.toml", "requirements.txt",
        "Gemfile", "pom.xml", "build.gradle", "build.gradle.kts", "settings.gradle", "CMakeLists.txt", "Makefile", "ProjectSettings", "node_modules", "Podfile", "project.godot",
    ]

    /// The Mac's own folders. A stray package.json in Downloads does not make all of Downloads a project.
    private static let ordinary: Set<String> = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public"]

    /// Folders where a program keeps its own library, though they look like any other.
    private static let managed: Set<String> = [
        "Music/Music", "Music/iTunes", "Music/Audio Music Apps", "Music/GarageBand", "Movies/TV", "Movies/CapCut", "Movies/JianyingPro", "Movies/Motion Templates.localized",
        "Movies/Motion Templates", "Pictures/Photo Booth Library",
    ]

    private func gather(_ start: URL, _ device: dev_t, _ meter: ProgressMeter) throws -> [Found] {
        let name = start.lastPathComponent
        var st = stat()
        guard !name.hasPrefix("."), name != "Library", !Workspace.freezerNames.contains(name), lstat(start.path, &st) == 0, st.st_dev == device else { return [] }
        if st.st_mode & S_IFMT == S_IFREG { return Self.look(at: start.path).map { [$0] } ?? [] }
        guard st.st_mode & S_IFMT == S_IFDIR, !Self.isClosed(name) else { return [] }
        let capacity = 128 * 1024, buffer = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: 16)
        defer { buffer.deallocate() }
        var out: [Found] = [], pending = [start.path]
        while let folder = pending.popLast() {
            try Task.checkCancellation()
            meter.note(path: folder)
            var folders: [String] = [], files: [String] = [], isProject = false
            let isOrdinary = folder == start.path && Self.ordinary.contains(name)
            if Self.managed.contains(String(folder.dropFirst(workspace.home.path.count + 1))) { continue }
            _ = BulkMeasure.list(folder, device, buffer, capacity) { e in
                if e.name == ".git" || (!isOrdinary && (Self.projects.contains(e.name) || e.name.hasSuffix(".xcodeproj"))) { isProject = true }
                guard !e.name.hasPrefix(".") else { return }
                if e.type == VDIR.rawValue {
                    if !Self.isClosed(e.name), e.name != "node_modules" { folders.append(folder + "/" + e.name) }
                } else if e.type == VREG.rawValue, e.bytes + e.shared >= Self.minimumPicture {
                    files.append(folder + "/" + e.name)
                }
            }
            if isProject { continue }
            pending += folders
            out += files.compactMap(Self.look)
        }
        return out
    }

    /// Apps, libraries and documents that are folders inside: only their own program may touch what they hold.
    private static func isClosed(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return !ext.isEmpty && (EverydayFiles.closed.contains(ext) || UTType(filenameExtension: ext, conformingTo: .package) != nil)
    }

    private static func isPicture(_ path: String) -> Bool {
        let type = UTType(filenameExtension: (path as NSString).pathExtension)
        return type.map { $0.conforms(to: .image) || $0.conforms(to: .audiovisualContent) } ?? false
    }
    /// A kind nobody on this Mac knows is more likely a program's own data than something a person saved twice.
    private static func isKnown(_ path: String) -> Bool {
        let ext = (path as NSString).pathExtension.lowercased()
        return archives.contains(ext) || UTType(filenameExtension: ext).map { !$0.isDynamic } ?? false
    }
    private static let archives: Set<String> = ["pkg", "xip", "rar", "7z", "apk", "ipa", "iso"]

    private static func look(at path: String) -> Found? {
        var st = stat()
        // What lives only in iCloud takes no space here, and reading it would download it.
        guard lstat(path, &st) == 0, st.st_mode & S_IFMT == S_IFREG, st.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        let size = Int64(st.st_size), allocated = Int64(st.st_blocks) * 512
        guard size >= minimumPicture, size >= minimum || isPicture(path), isKnown(path) else { return nil }
        let own = st.st_nlink > 1 ? 0 : TreeWalker.reclaimable(path, allocated: allocated)
        return Found(path: path, inode: st.st_ino, size: size, modified: stamp(st), created: Double(st.st_birthtimespec.tv_sec),
                     bytes: own, freesSpace: own > 0 && own >= allocated / 10 * 9)
    }
    private static func stamp(_ st: stat) -> Int64 { Int64(st.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(st.st_mtimespec.tv_nsec) }

    // MARK: Comparing

    /// Reads past the system's cache, so that a long scan does not push out what other programs use.
    private static func read<T>(_ path: String, _ body: (Int32, stat) throws -> T?) rethrows -> T? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, st.st_mode & S_IFMT == S_IFREG, st.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        _ = fcntl(fd, F_NOCACHE, 1)
        return try body(fd, st)
    }
    private static let chunk = 1 << 20
    /// Fills the buffer unless the file ends; nil when it cannot be read.
    private static func fill(_ fd: Int32, _ b: UnsafeMutableRawBufferPointer, at offset: Int64) -> Int? {
        var done = 0
        while done < b.count {
            let n = pread(fd, b.baseAddress! + done, b.count - done, offset + Int64(done))
            if n < 0 { if errno == EINTR { continue }; return nil }
            if n == 0 { break }
            done += n
        }
        return done
    }
    private static func buffer() -> UnsafeMutableRawBufferPointer { .allocate(byteCount: chunk, alignment: 16_384) }

    private static func sample(_ f: Found) -> String? {
        read(f.path) { fd, st in
            guard st.st_size == f.size else { return nil }
            let b = UnsafeMutableRawBufferPointer.allocate(byteCount: 16_384, alignment: 16_384)
            defer { b.deallocate() }
            var hash = SHA256()
            for at in [0, f.size / 3, f.size / 3 * 2, max(0, f.size - 16_384)] {
                guard let n = fill(fd, b, at: at) else { return nil }
                hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: b[..<n]))
            }
            return text(hash.finalize())
        }
    }

    private static func digest(_ f: Found) throws -> String? {
        try read(f.path) { fd, st in
            guard st.st_size == f.size, stamp(st) == f.modified else { return nil }
            let b = buffer()
            defer { b.deallocate() }
            var hash = SHA256(), at: Int64 = 0
            while at < f.size {
                try Task.checkCancellation()
                guard let n = fill(fd, b, at: at), n > 0 else { return nil }
                hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: b[..<n]))
                at += Int64(n)
            }
            return text(hash.finalize())
        }
    }
    private static func text(_ d: SHA256.Digest) -> String { d.map { String(format: "%02x", $0) }.joined() }

    /// Byte by byte, and never a file with itself.
    static func areSame(_ a: URL, _ b: URL) -> Bool {
        read(a.path) { fa, sa in
            read(b.path) { fb, sb in
                guard sa.st_size == sb.st_size, sa.st_ino != sb.st_ino || sa.st_dev != sb.st_dev else { return false }
                let x = buffer(), y = buffer()
                defer { x.deallocate(); y.deallocate() }
                var at: Int64 = 0
                while at < sa.st_size {
                    guard let n = fill(fa, x, at: at), n > 0, fill(fb, y, at: at) == n, memcmp(x.baseAddress!, y.baseAddress!, n) == 0 else { return false }
                    at += Int64(n)
                }
                return true
            }
        } ?? nil ?? false
    }

    /// Asked right before the file goes: it is what the person saw, and the same thing still lies somewhere else.
    static func confirm(_ url: URL, _ twin: Twin) throws {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { throw SafetyError.missing }
        guard st.st_size == twin.size, stamp(st) == twin.modified else { throw SafetyError.changedSinceScan("fayl özgargan") }
        if OpenFiles.recent().touch(url) { throw SafetyError.inUse }
        guard twin.others.contains(where: { $0.path != url.path && areSame(url, $0) }) else { throw SafetyError.changedSinceScan("boşqa nusxasi qolmagan") }
    }

    // MARK: Order

    /// The copy in its proper folder, with its own name, that has been there the longest.
    static func bestFirst(_ files: [Found], home: URL) -> [Found] {
        func rank(_ f: Found) -> (Int, Int, Int, Double, Int, String) {
            let inside = f.path.dropFirst(home.path.count + 1), first = inside.split(separator: "/").first.map(String.init) ?? ""
            let place = first == "Downloads" ? 2 : first == "Desktop" || !inside.contains("/") ? 1 : 0
            return (f.freesSpace ? 1 : 0, place, looksCopied(f.path) ? 1 : 0, f.created, f.path.count, f.path)
        }
        return files.map { (rank($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// "IMG_1 (2).heic", "hisobot copy.pdf", "расм — копия 3.jpg"
    static func looksCopied(_ path: String) -> Bool {
        let name = ((path as NSString).lastPathComponent as NSString).deletingPathExtension.lowercased()
        return name.range(of: #"(\(\d+\)|[ _-](copy|nusxa|nusxasi|копия)( \d+)?)$|^(copy of|копия) "#, options: .regularExpression) != nil
    }

    // MARK: Groups

    public static let pictures: Phrase = "Rasmlar", videos: Phrase = "Videolar"
    /// Pictures and videos come first: that is what people keep twice.
    public static let order: [Phrase] = [pictures, videos, "Ovoz va musiqa", "Hujjatlar", "Arxiv va örnatuvçilar", "Boşqa fayllar"]

    static func group(of url: URL) -> Phrase {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return order[5] }
        func isOne(of types: UTType...) -> Bool { types.contains { type.conforms(to: $0) } }
        if isOne(of: .image) { return pictures }
        if isOne(of: .movie, .video) { return videos }
        if isOne(of: .audio) { return order[2] }
        if isOne(of: .archive, .diskImage) || archives.contains(url.pathExtension.lowercased()) { return order[4] }
        if isOne(of: .pdf, .text, .presentation, .spreadsheet, .epub) || ["doc", "docx"].contains(url.pathExtension.lowercased()) { return order[3] }
        return order[5]
    }
}
