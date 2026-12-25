import CryptoKit
import Darwin
import Foundation

public enum FreezeError: Error, Equatable, LocalizedError {
    case unreadable(String), notOurs(String), special(String), otherDisk(String), onlyInCloud(String), needsRoot(String)
    case blocked(Phrase), noRoom, noGain, changed, damaged, incomplete(String), busy, stopped, tooDeep(String), barred(String), leftInTrash

    public var errorDescription: String? {
        switch self {
        case .unreadable(let f): tr("Öqib bölmaydigan fayl bor: \(f)")
        case .notOurs(let f): tr("Boşqa foydalanuvçining fayli bor: \(f)")
        case .special(let f): tr("Siqib bölmaydigan narsa bor: \(f)")
        case .otherDisk(let f): tr("Bir qismi boşqa diskda: \(f)")
        case .onlyInCloud(let f): tr("Bir qismi faqat iCloudʼda: \(f)")
        case .needsRoot(let f): tr("Tizim qulflagan fayl bor: \(f)")
        case .blocked(let why): why.text
        case .noRoom: tr("Diskda joy yetmadi")
        case .noGain: tr("Siqişdan foyda yöq, içi allaqaçon siqilgan")
        case .changed: tr("Şu orada özgargan, şuning uçun tegilmadi")
        case .tooDeep(let f): tr("Fayl yöli juda uzun: \(f)")
        case .barred(let f): tr("Faylning ruxsatlari uni qayta yaratişga yöl qöymaydi: \(f)")
        case .leftInTrash: tr("Asl papka Savatda qoldi, uni Finderʼda joyiga qaytaring")
        case .damaged: tr("Muzdagi nusxa şikastlangan, unga tegilmadi")
        case .incomplete(let f): tr("Nusxa aslidan farq qildi: \(f)")
        case .busy: tr("Muzlatgiç hozir band, birozdan keyin urinib köring")
        case .stopped: tr("Töxtatildi")
        }
    }
}

/// Everything inside a folder, boiled down to a few numbers. Two equal readings mean that nothing in between was written,
/// added, renamed or removed: the time of the last change of a file cannot be set by hand.
struct TreeFacts: Equatable, Sendable {
    var files = 0, folders = 0, links = 0
    /// What the files hold, whatever they take on the disk.
    var bytes: Int64 = 0
    /// The most the same tree can take when it is written anew.
    var room: Int64 = 0
    /// The longest path inside.
    var longest = ""
    private var sums: (UInt64, UInt64, UInt64, UInt64) = (0, 0, 0, 0)

    var entries: Int { files + folders + links }
    var print: String { [sums.0, sums.1, sums.2, sums.3].map { String($0, radix: 16) }.joined(separator: "-") + "-\(entries)" }
    static func == (a: TreeFacts, b: TreeFacts) -> Bool { a.print == b.print && a.bytes == b.bytes }

    /// Attributes the owner of a file can set. The others belong to macOS and cannot be brought back.
    static let ownFlags = UInt32(UF_NODUMP | UF_IMMUTABLE | UF_APPEND | UF_OPAQUE | UF_HIDDEN)

    /// Stops at the first thing that could not be brought back exactly as it was.
    static func read(_ root: URL, halt: Halt? = nil) throws -> TreeFacts {
        var top = stat()
        guard lstat(root.path, &top) == 0 else { throw SafetyError.missing }
        guard top.st_mode & S_IFMT == S_IFDIR else { throw FreezeError.special(root.lastPathComponent) }
        guard let cPath = strdup(root.path) else { throw FreezeError.unreadable(root.lastPathComponent) }
        defer { free(cPath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let stream = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { throw FreezeError.unreadable(root.lastPathComponent) }
        defer { fts_close(stream) }

        let me = getuid(), start = strlen(cPath), groups = myGroups()
        var longest = 0
        var facts = TreeFacts(), linked = Set<UInt64>(), count = 0
        while true {
            errno = 0
            guard let node = fts_read(stream) else {
                guard errno == 0 else { throw FreezeError.unreadable(root.lastPathComponent) }
                break
            }
            count += 1
            if count & 0xFF == 0 { try halt?.check() }
            let info = Int32(node.pointee.fts_info)
            if info == FTS_DP { continue }
            let path = node.pointee.fts_path!, relative = path + min(start, strlen(path))
            var name: String { String(cString: relative).split(separator: "/").joined(separator: "/") }
            guard ![FTS_DNR, FTS_ERR, FTS_NS, FTS_DC].contains(info), let st = node.pointee.fts_statp?.pointee else { throw FreezeError.unreadable(name) }
            guard st.st_dev == top.st_dev else { throw FreezeError.otherDisk(name) }
            guard st.st_uid == me else { throw FreezeError.notOurs(name) }
            // Only a member may give a file to its group. Where the group may do more than everyone else, losing it would change who gets in.
            if !groups.contains(st.st_gid), st.st_mode & S_ISGID != 0 || (st.st_mode >> 3 & 7) & ~(st.st_mode & 7) != 0 { throw FreezeError.notOurs(name) }
            if strlen(relative) > longest { longest = strlen(relative); facts.longest = name }
            if st.st_flags & UInt32(SF_DATALESS) != 0 { throw FreezeError.onlyInCloud(name) }
            if st.st_flags & 0xffff_0000 != 0 { throw FreezeError.needsRoot(name) }

            let isRoot = node.pointee.fts_level == 0
            switch st.st_mode & S_IFMT {
            case S_IFREG:
                guard access(path, R_OK) == 0 else { throw FreezeError.unreadable(name) }
                facts.files += 1
                facts.bytes += st.st_size
                if st.st_nlink == 1 || linked.insert(st.st_ino).inserted {
                    // Holes stay holes. A file pressed by macOS comes back in its full size.
                    let full = (st.st_size + 4095) / 4096 * 4096
                    facts.room += st.st_flags & UInt32(UF_COMPRESSED) != 0 ? full : min(full, Int64(st.st_blocks) * 512 + 4096)
                }
            case S_IFDIR:
                guard access(path, R_OK | X_OK) == 0 else { throw FreezeError.unreadable(name) }
                facts.folders += 1
            case S_IFLNK:
                guard link(at: path) != nil else { throw FreezeError.special(name) }
                facts.links += 1
            case S_IFSOCK where String(cString: relative).hasSuffix("/.git/fsmonitor--daemon.ipc"):
                continue // Git makes it anew when it needs it; it holds nothing.
            default: throw FreezeError.special(name)
            }

            var hash = SHA256()
            hash.update(bufferPointer: UnsafeRawBufferPointer(start: relative, count: strlen(relative) + 1))
            // Moving the folder itself touches it, so of the top only its number and its rights count.
            var numbers: [Int64] = [Int64(bitPattern: st.st_ino), Int64(st.st_mode), Int64(st.st_gid), Int64(st.st_flags)]
            if !isRoot { numbers += [st.st_size, Int64(st.st_mtimespec.tv_sec), Int64(st.st_mtimespec.tv_nsec), Int64(st.st_ctimespec.tv_sec), Int64(st.st_ctimespec.tv_nsec)] }
            numbers.withUnsafeBytes { hash.update(bufferPointer: $0) }
            hash.finalize().withUnsafeBytes { raw in
                let w = raw.bindMemory(to: UInt64.self)
                facts.sums.0 &+= w[0]; facts.sums.1 &+= w[1]; facts.sums.2 &+= w[2]; facts.sums.3 &+= w[3]
            }
        }
        return facts
    }

    static func myGroups() -> Set<gid_t> {
        var list = [gid_t](repeating: 0, count: Int(NGROUPS_MAX) + 1)
        let n = getgroups(Int32(list.count), &list)
        return Set(list.prefix(max(0, Int(n)))).union([getgid()])
    }

    /// Where a link leads, exactly as written. nil when it is not text.
    static func link(at path: UnsafePointer<CChar>) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) + 1)
        let n = readlink(path, &buffer, Int(MAXPATHLEN))
        guard n >= 0 else { return nil }
        return String(validating: buffer.prefix(n).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
