import AppleArchive
import CryptoKit
import Darwin
import Foundation
import System

/// One project as a single Apple Archive. macOS opens such a file by itself, so a frozen project does not depend on Cubeam.
/// The archive library is trusted with nothing: after packing and after unpacking everything is compared again by `compare`.
enum IceBlock {
    /// Contents and links, rights, owner, flags, both times, extended attributes, access lists, and which files are one file under two names.
    /// SH2 is the checksum of the contents: with it the archive can prove itself even when nothing else is left.
    private static let fields = "TYP,PAT,LNK,DEV,UID,GID,MOD,FLG,MTM,CTM,XAT,ACL,DAT,SH2,HLC"
    private static let block = 4 << 20

    /// `tick` gets the bytes just read, before they are pressed. `limit` stops the work once the result is too big to be worth it.
    static func pack(_ folder: URL, to file: URL, limit: Int64, room: @escaping @Sendable () -> Int64, halt: Halt, tick: @escaping @Sendable (Int) -> Void) throws {
        let fd = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw errno == ENOSPC ? FreezeError.noRoom : SafetyError.noPermission }
        defer { close(fd) }
        // Past the cache, so that what is read back for checking comes from the disk itself.
        _ = fcntl(fd, F_NOCACHE, 1)
        let sink = Sink(fd: fd, limit: limit, room: room, halt: halt)
        try guarded(halt) {
            try ArchiveByteStream.withStream(wrapping: sink) { bottom in
                try ArchiveByteStream.withCompressionStream(using: .lzfse, writingTo: bottom, blockSize: block) { press in
                    try ArchiveByteStream.withStream(wrapping: Counter(press, halt: halt, tick: tick)) { counted in
                        try ArchiveStream.withEncodeStream(writingTo: counted) { out in
                            try out.writeDirectoryContents(archiveFrom: FilePath(folder.path), keySet: ArchiveHeader.FieldKeySet(fields)!, selectUsing: { message, path, _ in
                                if halt.error != nil { return .cancel }
                                return message == .searchExclude && isMoot(path.string) ? .skip : .ok
                            })
                        }
                    }
                }
            }
        }
        // Not only handed over to the drive, but written.
        guard fcntl(fd, F_FULLFSYNC) == 0 || fsync(fd) == 0 else { throw FreezeError.noRoom }
    }

    /// Lays the archive out in `folder`, which has to be new and empty.
    static func unpack(_ file: URL, to folder: URL, halt: Halt, tick: @escaping @Sendable (Int) -> Void) throws {
        try reading(file, halt: halt, tick: tick) { source in
            // A group that this person may not give is lost only where it gave nothing: `TreeFacts` refuses the others.
            try ArchiveStream.withExtractStream(extractingTo: FilePath(folder.path), flags: .ignoreOperationNotPermitted) { out in
                _ = try ArchiveStream.process(readingFrom: source, writingTo: out)
            }
        }
    }

    private static func reading(_ file: URL, halt: Halt, tick: @escaping @Sendable (Int) -> Void, _ body: (ArchiveStream) throws -> Void) throws {
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw SafetyError.missing }
        defer { close(fd) }
        _ = fcntl(fd, F_NOCACHE, 1)
        try guarded(halt) {
            try ArchiveByteStream.withFileStream(fd: FileDescriptor(rawValue: fd), automaticClose: false) { bottom in
                try ArchiveByteStream.withDecompressionStream(readingFrom: bottom) { loose in
                    try ArchiveByteStream.withStream(wrapping: Counter(loose, halt: halt, tick: tick)) { counted in
                        try ArchiveStream.withDecodeStream(readingFrom: counted) { try body($0) }
                    }
                }
            }
        }
    }

    /// The library reports every trouble as the same error; the real one was noted on the way.
    private static func guarded(_ halt: Halt, _ body: () throws -> Void) throws {
        do { try body() } catch let e as FreezeError { throw e } catch { throw halt.error ?? FreezeError.damaged }
        try halt.check()
    }

    static func digest(_ file: URL, halt: Halt? = nil) throws -> String {
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw SafetyError.missing }
        defer { close(fd) }
        _ = fcntl(fd, F_NOCACHE, 1)
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: block, alignment: 16384)
        defer { buffer.deallocate() }
        var hash = SHA256()
        while true {
            try halt?.check()
            let n = read(fd, buffer.baseAddress, block)
            guard n >= 0 else { throw FreezeError.damaged }
            if n == 0 { break }
            hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: buffer[..<n]))
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// A socket of git's own watcher. It holds nothing and git makes it anew.
    static func isMoot(_ relative: String) -> Bool { relative == ".git/fsmonitor--daemon.ipc" || relative.hasSuffix("/.git/fsmonitor--daemon.ipc") }

    /// Kept by macOS itself; no program can write them, and they say nothing about the project.
    private static let ofTheSystem: Set<String> = ["com.apple.provenance", "com.apple.macl"]

    // MARK: Comparing

    /// Reads the whole archive back and holds every entry against the folder: contents byte by byte, and everything that is known about a file.
    /// Then looks whether the folder has anything that the archive lacks. Any difference is an error with the name of the file.
    static func compare(_ file: URL, _ folder: URL, halt: Halt, tick: @escaping @Sendable (Int) -> Void) throws {
        var seen = Set<String>(), groups: [UInt64: UInt64] = [:], numbers: [UInt64: UInt64] = [:], loose = Set<UInt64>()
        let theirs = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 20, alignment: 16384), ours = UnsafeMutableRawBufferPointer.allocate(byteCount: 1 << 20, alignment: 16384)
        defer { theirs.deallocate(); ours.deallocate() }
        let myGroups = TreeFacts.myGroups()

        try reading(file, halt: halt, tick: { _ in }) { archive in
            while let header = try archive.readHeader() {
                try halt.check()
                guard let type = header.entryType, let path = header.entryPath?.string, seen.insert(path).inserted else { throw FreezeError.damaged }
                let name = path.isEmpty ? folder.lastPathComponent : path, url = path.isEmpty ? folder.path : folder.path + "/" + path
                func differs() -> FreezeError { .incomplete(name) }
                var st = stat()
                guard lstat(url, &st) == 0 else { throw differs() }
                func number(_ key: String) -> UInt64? { if case .uint(_, let v)? = header.field(forKey: .init(key)) { v } else { nil } }
                func time(_ key: String) -> timespec? { if case .timespec(_, let v)? = header.field(forKey: .init(key)) { v } else { nil } }

                let kind: mode_t = switch type { case .regularFile: S_IFREG; case .directory: S_IFDIR; case .link: S_IFLNK; default: 0 }
                guard kind != 0, st.st_mode & S_IFMT == kind, number("MOD") == UInt64(st.st_mode & 0o7777), let flags = number("FLG"),
                      UInt32(truncatingIfNeeded: flags) & TreeFacts.ownFlags == st.st_flags & TreeFacts.ownFlags, st.st_uid == getuid(),
                      let group = number("GID"), group == UInt64(st.st_gid) || !myGroups.contains(gid_t(truncatingIfNeeded: group)),
                      let modified = time("MTM"), modified.tv_sec == st.st_mtimespec.tv_sec, modified.tv_nsec == st.st_mtimespec.tv_nsec,
                      let born = time("CTM"), born.tv_sec == st.st_birthtimespec.tv_sec, born.tv_nsec == st.st_birthtimespec.tv_nsec
                else { throw differs() }

                if type == .link {
                    guard case .string(_, let target)? = header.field(forKey: .init("LNK")), target == TreeFacts.link(at: url) else { throw differs() }
                }
                // Two names of one file stay two names of one file, and two files stay two.
                if let cluster = number("HLC") {
                    guard groups[cluster].map({ $0 == st.st_ino }) ?? true, numbers[st.st_ino].map({ $0 == cluster }) ?? true else { throw differs() }
                    groups[cluster] = st.st_ino
                    numbers[st.st_ino] = cluster
                } else if type == .regularFile, st.st_nlink > 1, !loose.insert(st.st_ino).inserted { throw differs() }

                var attributes: [String: Data] = [:], access: Data?, hasData = false
                for field in header {
                    guard case .blob(let key, let size, _) = field else { continue }
                    if key == .init("DAT") {
                        hasData = true
                        guard case .hash(_, let sum, let expected)? = header.field(forKey: .init("SH2")), sum == .sha256 else { throw FreezeError.damaged }
                        guard type == .regularFile, Int64(size) == st.st_size, let hash = try same(archive, size, url, theirs, ours, tick) else { throw differs() }
                        guard expected.elementsEqual(hash) else { throw FreezeError.damaged }
                    } else {
                        var blob = Data(count: Int(size))
                        try blob.withUnsafeMutableBytes { try archive.readBlob(key: key, into: $0) }
                        if key == .init("XAT") { attributes = try self.attributes(in: blob) } else if key == .init("ACL") { access = blob }
                    }
                }
                guard type != .regularFile || hasData, attributes.filter({ !ofTheSystem.contains($0.key) }) == (try self.attributes(of: url)),
                      (access ?? Data()) == accessList(folder.path, path) else { throw differs() }
                if access != nil, bars(url) { throw FreezeError.barred(name) }
            }
        }

        var extra: String?
        try TreeWalker.walk(folder) { e in
            let relative = String(e.path.dropFirst(folder.path.count).drop { $0 == "/" })
            if seen.remove(relative) == nil, !isMoot(relative) { extra = relative; return .stop }
            return .go
        }
        if let left = extra ?? seen.first { throw FreezeError.incomplete(left) }
    }

    /// The checksum of what both hold, or nil when they are not the same.
    private static func same(_ archive: ArchiveStream, _ size: UInt64, _ path: String, _ a: UnsafeMutableRawBufferPointer, _ b: UnsafeMutableRawBufferPointer,
                             _ tick: (Int) -> Void) throws -> SHA256.Digest? {
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var left = Int(size), hash = SHA256()
        while left > 0 {
            let n = min(left, a.count)
            try archive.readBlob(key: .init("DAT"), into: UnsafeMutableRawBufferPointer(rebasing: a[..<n]))
            var got = 0
            while got < n {
                let r = read(fd, b.baseAddress! + got, n - got)
                guard r > 0 else { return nil }
                got += r
            }
            guard memcmp(a.baseAddress!, b.baseAddress!, n) == 0 else { return nil }
            hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: a[..<n]))
            left -= n
            tick(n)
        }
        // Nothing follows what the archive holds.
        return read(fd, b.baseAddress, 1) == 0 ? hash.finalize() : nil
    }

    private static func attributes(in blob: Data) throws -> [String: Data] {
        guard !blob.isEmpty else { return [:] }
        guard let list = blob.withUnsafeBytes({ __AAEntryXATBlobCreateWithEncodedData($0.bindMemory(to: UInt8.self).baseAddress!, blob.count) }) else { throw FreezeError.damaged }
        defer { __AAEntryXATBlobDestroy(list) }
        var out: [String: Data] = [:]
        for i in 0..<__AAEntryXATBlobGetEntryCount(list) {
            var nameLength = 0, length = 0
            guard __AAEntryXATBlobGetEntry(list, i, 0, nil, &nameLength, 0, nil, &length) >= 0 else { throw FreezeError.damaged }
            var name = [CChar](repeating: 0, count: nameLength + 1), value = Data(count: max(1, length))
            let ok = value.withUnsafeMutableBytes { __AAEntryXATBlobGetEntry(list, i, name.count, &name, &nameLength, length, $0.bindMemory(to: UInt8.self).baseAddress, &length) }
            guard ok >= 0 else { throw FreezeError.damaged }
            out[name.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }] = value.prefix(length)
        }
        return out
    }

    private static func attributes(of path: String) throws -> [String: Data] {
        let size = listxattr(path, nil, 0, XATTR_NOFOLLOW)
        guard size > 0 else { return [:] }
        var names = [CChar](repeating: 0, count: size)
        let got = listxattr(path, &names, size, XATTR_NOFOLLOW)
        guard got >= 0 else { throw FreezeError.unreadable((path as NSString).lastPathComponent) }
        var out: [String: Data] = [:]
        for raw in names.prefix(got).split(separator: 0) {
            let name = String(decoding: raw.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if ofTheSystem.contains(name) { continue }
            let length = getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)
            guard length >= 0 else { throw FreezeError.unreadable((path as NSString).lastPathComponent) }
            var value = Data(count: max(1, length))
            let n = value.withUnsafeMutableBytes { getxattr(path, name, $0.baseAddress, length, 0, XATTR_NOFOLLOW) }
            guard n == length else { throw FreezeError.unreadable((path as NSString).lastPathComponent) }
            out[name] = value.prefix(length)
        }
        return out
    }

    /// An access list that forbids writing would also forbid giving the file its times and attributes back. Forbidding only to delete is macOS' own habit and does no harm.
    private static func bars(_ path: String) -> Bool {
        guard let list = acl_get_link_np(path, ACL_TYPE_EXTENDED) else { return false }
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        var entry: acl_entry_t?, next = ACL_FIRST_ENTRY.rawValue
        while acl_get_entry(list, next, &entry) == 0, let e = entry {
            next = ACL_NEXT_ENTRY.rawValue
            var tag = ACL_UNDEFINED_TAG, mask: acl_permset_mask_t = 0
            guard acl_get_tag_type(e, &tag) == 0, acl_get_permset_mask_np(e, &mask) == 0 else { return true }
            if tag == ACL_EXTENDED_DENY, mask & ~UInt64(ACL_DELETE.rawValue | ACL_DELETE_CHILD.rawValue) != 0 { return true }
        }
        return false
    }

    private static func accessList(_ folder: String, _ path: String) -> Data {
        guard let list = __AAEntryACLBlobCreateWithPath(folder, path, 0) else { return Data() }
        defer { __AAEntryACLBlobDestroy(list) }
        guard __AAEntryACLBlobGetEntryCount(list) > 0, let bytes = __AAEntryACLBlobGetEncodedData(list) else { return Data() }
        return Data(bytes: bytes, count: __AAEntryACLBlobGetEncodedSize(list))
    }
}

/// Writes the archive and watches over the room on the disk: the Mac must not be filled to the last byte.
private final class Sink: ArchiveByteStreamProtocol {
    /// A Mac with less than this free becomes unwell.
    private let fd: Int32, limit: Int64, room: () -> Int64, halt: Halt
    private var written: Int64 = 0, asked: Int64 = -1 << 40

    init(fd: Int32, limit: Int64, room: @escaping () -> Int64, halt: Halt) { self.fd = fd; self.limit = limit; self.room = room; self.halt = halt }

    private func put(_ buffer: UnsafeRawBufferPointer, _ write: (UnsafeRawPointer, Int, Int) -> Int) throws -> Int {
        try halt.check()
        if written - asked > 16 << 20 {
            asked = written
            if room() < Freezer.reserve { halt.set(.noRoom); throw FreezeError.noRoom }
        }
        var done = 0
        while done < buffer.count {
            let n = write(buffer.baseAddress! + done, buffer.count - done, done)
            if n < 0, errno == EINTR { continue }
            guard n > 0 else {
                let e: FreezeError = .noRoom
                halt.set(e)
                throw e
            }
            done += n
        }
        written += Int64(done)
        if written > limit { halt.set(.noGain); throw FreezeError.noGain }
        return done
    }
    func write(from buffer: UnsafeRawBufferPointer) throws -> Int { try put(buffer) { p, n, _ in Darwin.write(fd, p, n) } }
    func write(from buffer: UnsafeRawBufferPointer, atOffset offset: Int64) throws -> Int { try put(buffer) { p, n, done in pwrite(fd, p, n, off_t(offset) + off_t(done)) } }
    func read(into buffer: UnsafeMutableRawBufferPointer) throws -> Int { throw ArchiveError.ioError }
    func read(into buffer: UnsafeMutableRawBufferPointer, atOffset offset: Int64) throws -> Int { throw ArchiveError.ioError }
    func seek(toOffset offset: Int64, relativeTo origin: FileDescriptor.SeekOrigin) throws -> Int64 {
        let at = lseek(fd, off_t(offset), origin.rawValue)
        guard at >= 0 else { throw ArchiveError.ioError }
        return at
    }
    func cancel() {}
    func close() throws {}
}

/// Passes everything on, counts it and lets the person stop.
private final class Counter: ArchiveByteStreamProtocol {
    private let next: ArchiveByteStream, halt: Halt, tick: (Int) -> Void
    init(_ next: ArchiveByteStream, halt: Halt, tick: @escaping (Int) -> Void) { self.next = next; self.halt = halt; self.tick = tick }
    private func counted(_ n: Int) throws -> Int { tick(n); try halt.check(); return n }
    func write(from buffer: UnsafeRawBufferPointer) throws -> Int { try counted(try next.write(from: buffer)) }
    func write(from buffer: UnsafeRawBufferPointer, atOffset offset: Int64) throws -> Int { try counted(try next.write(from: buffer, atOffset: offset)) }
    func read(into buffer: UnsafeMutableRawBufferPointer) throws -> Int { try counted(try next.read(into: buffer)) }
    func read(into buffer: UnsafeMutableRawBufferPointer, atOffset offset: Int64) throws -> Int { try counted(try next.read(into: buffer, atOffset: offset)) }
    func seek(toOffset offset: Int64, relativeTo origin: FileDescriptor.SeekOrigin) throws -> Int64 { try next.seek(toOffset: offset, relativeTo: origin) }
    func cancel() { next.cancel() }
    func close() throws {}
}
