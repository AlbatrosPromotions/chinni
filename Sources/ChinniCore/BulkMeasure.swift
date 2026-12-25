import Darwin
import Foundation
import Synchronization

/// Adds up a folder with several threads sharing one list of pending subfolders.
/// `getattrlistbulk` returns many entries per system call, which is what makes millions of files bearable.
final class BulkMeasure: Sendable {
    private struct Shared {
        var pending: [String]
        var active = 0
        var cancelled = false
        var total = TreeWalker.Measure()
        var links = Set<UInt64>()
    }
    private let shared: Mutex<Shared>
    private let root: String
    private let device: dev_t

    init(root: String, device: dev_t) {
        self.root = root
        self.device = device
        shared = Mutex(Shared(pending: [root]))
    }

    func run() throws -> TreeWalker.Measure {
        Readers.sit()
        let helpers = DispatchGroup()
        work(helpers)
        Readers.leave()
        helpers.wait()
        try Task.checkCancellation()
        return shared.withLock { $0.total }
    }

    /// With a group this is the thread that began. It alone knows of the task being cancelled, calls for help and waits to the end.
    /// Helpers go home as soon as nothing is left to pick up, so that their seat is free for another folder.
    private func work(_ helpers: DispatchGroup?) {
        let capacity = 128 * 1024
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: 16)
        defer { buffer.deallocate() }
        enum Next { case folder(String, waiting: Int), wait, stop }
        var done = 0
        while true {
            if helpers != nil, Task.isCancelled { shared.withLock { $0.cancelled = true } }
            let next: Next = shared.withLock { s in
                if s.cancelled { return .stop }
                if let f = s.pending.popLast() { s.active += 1; return .folder(f, waiting: s.pending.count) }
                return s.active == 0 || helpers == nil ? .stop : .wait
            }
            switch next {
            case .stop: return
            case .wait: usleep(300)
            case .folder(let path, let waiting):
                // Most folders are small and finish right here. Only big trees are worth helpers.
                if let helpers, done >= 200, done % 32 == 0, waiting > 8 { _ = Readers.help(.utility, helpers) { self.work(nil) } }
                read(path, buffer, capacity)
                done += 1
            }
        }
    }

    private func read(_ path: String, _ buffer: UnsafeMutableRawPointer, _ capacity: Int) {
        var folders: [String] = [], nested: [String] = [], linked: [(UInt64, Int64)] = []
        var size: Int64 = 0, newest = 0
        defer {
            shared.withLock { s in
                s.pending += folders
                s.active -= 1
                s.total.size += size
                s.total.nestedRepositories += nested
                s.total.newest = max(s.total.newest, Date(timeIntervalSince1970: Double(newest)))
                for (inode, bytes) in linked where s.links.insert(inode).inserted { s.total.size += bytes }
            }
        }
        _ = Self.list(path, device, buffer, capacity) { e in
            if e.name == ".git", path != root { nested.append(path) }
            if e.type == VDIR.rawValue { return folders.append(path + "/" + e.name) }
            if e.type == VREG.rawValue { newest = max(newest, e.modified) }
            if e.links > 1 { linked.append((e.inode, e.bytes)) } else { size += e.bytes }
        }
    }

    struct Entry {
        var name = "", type: fsobj_type_t = 0, modified = 0, inode: UInt64 = 0
        /// When it appeared in this folder. Unlike the other dates, copying and unpacking cannot set it back. Read only when asked for.
        var arrived = 0
        var links: UInt32 = 1, bytes: Int64 = 0
        /// Blocks this file shares with its clones, and the number all of them carry.
        var shared: Int64 = 0, clone: UInt64 = 0
    }

    /// Everything directly inside one folder, except what belongs to another volume. False when the folder cannot be opened.
    static func list(_ path: String, _ device: dev_t, _ buffer: UnsafeMutableRawPointer, _ capacity: Int, arrivals: Bool = false, each: (Entry) -> Void) -> Bool {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var list = attrlist()
        list.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        list.commonattr = attrgroup_t(truncatingIfNeeded: ATTR_CMN_RETURNED_ATTRS) | attrgroup_t(ATTR_CMN_NAME) | attrgroup_t(ATTR_CMN_DEVID)
            | attrgroup_t(ATTR_CMN_OBJTYPE) | attrgroup_t(ATTR_CMN_MODTIME) | attrgroup_t(ATTR_CMN_FILEID) | (arrivals ? attrgroup_t(ATTR_CMN_ADDEDTIME) : 0)
        list.fileattr = attrgroup_t(ATTR_FILE_LINKCOUNT) | attrgroup_t(ATTR_FILE_ALLOCSIZE)
        // The private size is two thirds of the whole work when asked of every file, so only possible clones are asked.
        list.forkattr = attrgroup_t(ATTR_CMNEXT_EXT_FLAGS)

        while true {
            let count = getattrlistbulk(fd, &list, buffer, capacity, UInt64(FSOPT_ATTR_CMN_EXTENDED))
            guard count > 0 else { return true }
            var entry = UnsafeRawPointer(buffer)
            for _ in 0..<count {
                let length = Int(entry.loadUnaligned(as: UInt32.self))
                defer { entry += length }
                // Attributes follow in the fixed order of their bits; absent ones take no space.
                let returned = entry.loadUnaligned(fromByteOffset: 4, as: attribute_set_t.self)
                var cursor = entry + 4 + MemoryLayout<attribute_set_t>.size
                func take<T>(_ type: T.Type) -> T {
                    defer { cursor += MemoryLayout<T>.size }
                    return cursor.loadUnaligned(as: type)
                }
                func has(_ bit: some BinaryInteger) -> Bool { returned.commonattr & attrgroup_t(truncatingIfNeeded: bit) != 0 }
                var e = Entry(), dev = device
                if has(ATTR_CMN_NAME) {
                    let at = cursor, ref = take(attrreference_t.self)
                    e.name = String(cString: (at + Int(ref.attr_dataoffset)).assumingMemoryBound(to: CChar.self))
                }
                if has(ATTR_CMN_DEVID) { dev = take(dev_t.self) }
                if has(ATTR_CMN_OBJTYPE) { e.type = take(fsobj_type_t.self) }
                if has(ATTR_CMN_MODTIME) { e.modified = take(timespec.self).tv_sec }
                if has(ATTR_CMN_FILEID) { e.inode = take(UInt64.self) }
                if has(ATTR_CMN_ADDEDTIME) { e.arrived = take(timespec.self).tv_sec }
                guard !e.name.isEmpty, dev == device else { continue }
                if returned.fileattr & attrgroup_t(ATTR_FILE_LINKCOUNT) != 0 { e.links = take(UInt32.self) }
                if returned.fileattr & attrgroup_t(ATTR_FILE_ALLOCSIZE) != 0 { e.bytes = take(Int64.self) }
                // Blocks shared with a clone stay on disk, so only private ones count as reclaimable.
                if e.bytes > 0, returned.forkattr & attrgroup_t(ATTR_CMNEXT_EXT_FLAGS) != 0, take(UInt64.self) & UInt64(EF_MAY_SHARE_BLOCKS) != 0,
                   let own = Clones.look(e.name, in: fd) {
                    let all = e.bytes
                    e.bytes = min(all, own.bytes)
                    e.shared = all - e.bytes
                    e.clone = own.clone
                }
                each(e)
            }
        }
    }
}

/// What only a file that may be a clone has to be asked. For files macOS has compressed the private size is always 0,
/// although deleting them frees their space, so it must not be believed without `EF_MAY_SHARE_BLOCKS`.
enum Clones {
    /// The name is looked up in the open folder, or is a whole path when there is none.
    static func look(_ name: String, in folder: Int32 = AT_FDCWD) -> (bytes: Int64, clone: UInt64, mayShare: Bool)? {
        var list = attrlist()
        list.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        list.forkattr = attrgroup_t(ATTR_CMNEXT_PRIVATESIZE) | attrgroup_t(ATTR_CMNEXT_CLONEID) | attrgroup_t(ATTR_CMNEXT_EXT_FLAGS)
        return withUnsafeTemporaryAllocation(byteCount: 32, alignment: 8) { b in
            guard getattrlistat(folder, name, &list, b.baseAddress!, 32, UInt(FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW)) == 0 else { return nil }
            func at<T>(_ i: Int, _ type: T.Type) -> T { b.baseAddress!.loadUnaligned(fromByteOffset: i, as: type) }
            return (at(4, Int64.self), at(12, UInt64.self), at(20, UInt64.self) & UInt64(EF_MAY_SHARE_BLOCKS) != 0)
        }
    }
}
