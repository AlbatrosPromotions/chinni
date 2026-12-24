import Darwin
import Foundation

public enum TreeWalker {
    public struct Entry {
        public let path: String
        public let name: String
        public let level: Int
        public let isDirectory: Bool
        public let isRegularFile: Bool
        public let allocated: Int64
        public let modified: Date
        public let accessed: Date
        let inode: UInt64
        let links: UInt16
    }
    public enum Step { case go, skipChildren, stop }

    /// Stops cloud-only files from being downloaded just because we looked at them.
    public static func forbidCloudDownloads() {
        _ = setiopolicy_np(IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES, IOPOL_SCOPE_PROCESS,
                           IOPOL_MATERIALIZE_DATALESS_FILES_OFF)
    }

    /// Walks without following links or leaving the volume. Unreadable folders are skipped.
    public static func walk(_ root: URL, visit: (Entry) -> Step) throws {
        guard let cPath = strdup(root.path) else { return }
        defer { free(cPath) }
        var argv: [UnsafeMutablePointer<CChar>?] = [cPath, nil]
        guard let stream = fts_open(&argv, FTS_PHYSICAL | FTS_NOCHDIR | FTS_XDEV, nil) else { return }
        defer { fts_close(stream) }
        var count = 0
        while let node = fts_read(stream) {
            count += 1
            if count & 0xFF == 0 { try Task.checkCancellation() }
            let info = Int32(node.pointee.fts_info)
            switch info {
            case FTS_DP, FTS_DNR, FTS_ERR, FTS_NS, FTS_DC: continue
            default: break
            }
            guard let st = node.pointee.fts_statp?.pointee else { continue }
            let path = String(cString: node.pointee.fts_path)
            let entry = Entry(
                path: path, name: (path as NSString).lastPathComponent,
                level: Int(node.pointee.fts_level),
                isDirectory: info == FTS_D, isRegularFile: info == FTS_F,
                allocated: Int64(st.st_blocks) * 512,
                modified: Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec)),
                accessed: Date(timeIntervalSince1970: Double(st.st_atimespec.tv_sec)),
                inode: st.st_ino, links: st.st_nlink)
            switch visit(entry) {
            case .go: break
            case .skipChildren: if info == FTS_D { fts_set(stream, node, FTS_SKIP) }
            case .stop: return
            }
        }
    }

    public struct Measure: Sendable {
        public var size: Int64 = 0
        public var newest: Date = .distantPast
        /// Folders below the root that hold their own `.git`.
        public var nestedRepositories: [String] = []
    }

    /// Bytes that come back when this one file goes. Clones made by APFS share the rest.
    static func reclaimable(_ path: String, allocated: Int64) -> Int64 {
        var list = attrlist()
        list.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        list.forkattr = attrgroup_t(ATTR_CMNEXT_PRIVATESIZE)
        return withUnsafeTemporaryAllocation(byteCount: 16, alignment: 8) { b in
            guard getattrlist(path, &list, b.baseAddress!, 16, UInt32(FSOPT_ATTR_CMN_EXTENDED | FSOPT_NOFOLLOW)) == 0 else { return allocated }
            return min(allocated, b.baseAddress!.loadUnaligned(fromByteOffset: 4, as: Int64.self))
        }
    }

    /// Reclaimable space on disk: hard links count once, blocks shared with clones do not count.
    /// Deleting every clone together frees more than this, never less.
    public static func measure(_ root: URL) throws -> Measure {
        var st = stat()
        guard lstat(root.path, &st) == 0 else { return Measure() }
        guard (st.st_mode & S_IFMT) == S_IFDIR else {
            return Measure(size: reclaimable(root.path, allocated: Int64(st.st_blocks) * 512), newest: Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec)))
        }
        return try BulkMeasure(root: root.path, device: st.st_dev).run()
    }
}

/// Runs blocking work over `items` a few at a time, keeping input order.
func concurrentMap<T: Sendable, R: Sendable>(_ items: [T], limit: Int = 4,
                                            _ work: @escaping @Sendable (T) throws -> R) async throws -> [R] {
    try await withThrowingTaskGroup(of: (Int, R).self) { group in
        var out = [R?](repeating: nil, count: items.count)
        var next = 0
        func add() {
            guard next < items.count else { return }
            let i = next, item = items[i]
            next += 1
            group.addTask(priority: .utility) { try Task.checkCancellation(); return (i, try work(item)) }
        }
        for _ in 0..<limit { add() }
        while let (i, r) = try await group.next() { out[i] = r; add() }
        return out.compactMap { $0 }
    }
}

/// Thread-safe running total that reports at most ~20 times a second.
final class ProgressMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var state = ScanProgress(path: "", bytesFound: 0, itemsFound: 0)
    private var last = Date.distantPast
    private let handler: ProgressHandler
    init(_ handler: @escaping ProgressHandler) { self.handler = handler }

    func note(path: String, bytes: Int64 = 0, items: Int = 0) {
        lock.lock()
        state.path = path
        state.bytesFound += bytes
        state.itemsFound += items
        let now = Date(), due = now.timeIntervalSince(last) > 0.05 || items > 0
        if due { last = now }
        let snapshot = state
        lock.unlock()
        if due { handler(snapshot) }
    }
}
