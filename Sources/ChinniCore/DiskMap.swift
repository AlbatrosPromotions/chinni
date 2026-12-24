import Darwin
import Foundation
import Synchronization

/// One place on the disk map. Never changes after the scan, so views and the renderer share it freely.
public final class DiskNode: Identifiable, Sendable {
    public enum Kind: Sendable, Equatable {
        case disk, home, folder
        /// A file, or a bundle that Finder shows as one file.
        case file
        /// Things too small to draw on their own, folded together.
        case small
        /// Blocks that several copies of a file share (APFS clones). They belong to no single folder.
        case shared
        /// What the disk uses beyond the places we could read: macOS, swap, snapshots, closed folders.
        case system
        case free
    }
    /// Unique within one scan.
    public let id: Int
    public let kind: Kind
    public let name: String
    /// Empty when there is no single place to show in Finder.
    public let path: String
    public let size: Int64
    /// Files inside, or how many things `.small` folds together.
    public let count: Int
    /// Biggest first, except on the disk itself, where the system and the free space close the circle.
    public let children: [DiskNode]

    public var url: URL? { path.isEmpty ? nil : URL(filePath: path) }
    public var canOpen: Bool { !children.isEmpty }

    public init(id: Int, kind: Kind, name: String = "", path: String = "", size: Int64, count: Int = 0, children: [DiskNode] = []) {
        self.id = id
        self.kind = kind
        self.name = name
        self.path = path
        self.size = size
        self.count = count
        self.children = children
    }
}

public struct DiskMap: Sendable {
    public let root: DiskNode
    /// Folders macOS did not let us open. Their space is part of `.system`.
    public let closed: Int
    public init(root: DiskNode, closed: Int) { self.root = root; self.closed = closed }
}

/// Reads the size of every folder once and keeps those big enough to see.
/// Sizes follow the same rule as the other sections (`BulkMeasure`), so one folder never shows two numbers.
public struct DiskMapScanner: Sendable {
    let workspace: Workspace
    /// Without Full Disk Access some folders only open after a question from macOS, so they are left alone.
    let fullAccess: Bool
    /// Most entries one folder shows; the rest is folded into `.small`.
    static let most = 48

    public init(_ workspace: Workspace, fullAccess: Bool) {
        self.workspace = workspace
        self.fullAccess = fullAccess
    }

    var places: [URL] {
        let shared = workspace.trashOverride == nil ? ["/Library", "/opt", "/usr/local", "/Users/Shared"].map { URL(filePath: $0) } : []
        let all = [workspace.home] + workspace.applicationFolders + shared
        // "~/Applications" is already part of the home folder.
        return all.filter { url in !all.contains { $0 != url && SafetyGuard.isInside(url, $0) } }
    }

    /// Other apps' data. Opening these without Full Disk Access makes macOS ask the person each time.
    private var guarded: Set<String> {
        fullAccess ? [] : Set(["Library/Containers", "Library/Group Containers", "Library/Daemon Containers"].map { workspace.home.appending(path: $0).path })
    }

    public func scan(disk: DiskSpace?, progress: @escaping ProgressHandler) async throws -> DiskMap {
        let census = Census(skipping: guarded, meter: ProgressMeter(progress))
        for place in places { census.add(place) }
        try census.run()
        return census.map(home: workspace.home, disk: disk)
    }
}

/// Walks the places with several threads and remembers every folder in flat arrays: a home folder can hold a million of them.
private final class Census: Sendable {
    struct Folder {
        var name: String
        var parent: Int32
        var first: Int32 = 0
        var folders: Int32 = 0
        var files: Int32 = 0
        var size: Int64 = 0
    }
    struct Big { var folder: Int32; var name: String; var size: Int64 }
    struct Job { var index: Int32; var path: String; var device: dev_t }
    struct State {
        var folders: [Folder] = []
        var big: [Big] = []
        var pending: [Job] = []
        var links = Set<UInt64>()
        var clones = Set<UInt64>()
        var shared: Int64 = 0
        var active = 0, closed = 0
        var cancelled = false
    }
    private let state = Mutex(State())
    private let skipping: Set<String>
    private let meter: ProgressMeter
    /// Smaller files are counted but not remembered one by one.
    private static let bigFile: Int64 = 256_000

    init(skipping: Set<String>, meter: ProgressMeter) {
        self.skipping = skipping
        self.meter = meter
    }

    func add(_ url: URL) {
        var st = stat()
        guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { return }
        state.withLock { s in
            s.pending.append(Job(index: Int32(s.folders.count), path: url.path, device: st.st_dev))
            s.folders.append(Folder(name: url.path, parent: -1))
        }
    }

    /// Plain threads, for the reason given in `BulkMeasure`.
    func run() throws {
        let helpers = DispatchGroup()
        for _ in 0..<max(3, min(7, ProcessInfo.processInfo.activeProcessorCount - 3)) {
            helpers.enter()
            let thread = Thread { self.work(ownsTask: false); helpers.leave() }
            thread.qualityOfService = .userInitiated
            thread.start()
        }
        work(ownsTask: true)
        helpers.wait()
        try Task.checkCancellation()
    }

    private func work(ownsTask: Bool) {
        let capacity = 128 * 1024
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: 16)
        defer { buffer.deallocate() }
        enum Next { case job(Job), wait, stop }
        while true {
            if ownsTask, Task.isCancelled { state.withLock { $0.cancelled = true } }
            let next: Next = state.withLock { s in
                if s.cancelled { return .stop }
                if let job = s.pending.popLast() { s.active += 1; return .job(job) }
                return s.active == 0 ? .stop : .wait
            }
            switch next {
            case .stop: return
            case .wait: usleep(300)
            case .job(let job): read(job, buffer, capacity)
            }
        }
    }

    private func read(_ job: Job, _ buffer: UnsafeMutableRawPointer, _ capacity: Int) {
        var names: [String] = [], big: [Big] = [], linked: [(UInt64, Int64)] = [], cloned: [(UInt64, Int64)] = []
        var files: Int32 = 0, size: Int64 = 0
        let opened = !skipping.contains(job.path) && BulkMeasure.list(job.path, job.device, buffer, capacity) { e in
            if e.type == VDIR.rawValue { return names.append(e.name) }
            files += 1
            if e.shared > 0 { cloned.append((e.clone, e.shared)) }
            if e.links > 1 { linked.append((e.inode, e.bytes)) } else { size += e.bytes }
            if e.bytes >= Self.bigFile, e.links == 1 { big.append(Big(folder: job.index, name: e.name, size: e.bytes)) }
        }
        state.withLock { s in
            s.active -= 1
            if !opened { s.closed += 1 }
            for (inode, bytes) in linked where s.links.insert(inode).inserted { size += bytes }
            for (clone, bytes) in cloned where s.clones.insert(clone).inserted { s.shared += bytes }
            let first = Int32(s.folders.count), me = Int(job.index)
            s.folders[me].first = first
            s.folders[me].folders = Int32(names.count)
            s.folders[me].files = files
            s.folders[me].size = size
            s.big += big
            let base = job.path == "/" ? "" : job.path
            for (i, name) in names.enumerated() {
                s.folders.append(Folder(name: name, parent: job.index))
                s.pending.append(Job(index: first + Int32(i), path: base + "/" + name, device: job.device))
            }
        }
        meter.note(path: job.path, bytes: size)
    }

    // MARK: From flat lists to a tree

    func map(home: URL, disk: DiskSpace?) -> DiskMap {
        state.withLock { s in Self.tree(&s, home: home.path, disk: disk) }
    }

    private static func tree(_ s: inout State, home: String, disk: DiskSpace?) -> DiskMap {
        // A folder always comes after its parent, so one pass backwards adds everything up.
        var total = s.folders.map(\.size), files = s.folders.map { Int($0.files) }
        for i in s.folders.indices.reversed() where s.folders[i].parent >= 0 {
            total[Int(s.folders[i].parent)] += total[i]
            files[Int(s.folders[i].parent)] += files[i]
        }
        let places = s.folders.indices.prefix { s.folders[$0].parent < 0 }
        let read = places.reduce(0) { $0 + total[$1] }
        // Nothing smaller than this could be seen or would be worth opening.
        let least = min(1_000_000, max(1, read / 5_000))

        var bigOnes: [Int32: [Big]] = [:]
        for b in s.big where b.size >= least { bigOnes[b.folder, default: []].append(b) }

        var next = 1
        func make(_ kind: DiskNode.Kind, _ name: String = "", _ path: String = "", _ size: Int64, _ count: Int = 0, _ children: [DiskNode] = []) -> DiskNode {
            defer { next += 1 }
            return DiskNode(id: next, kind: kind, name: name, path: path, size: size, count: count, children: children)
        }
        func path(_ i: Int) -> String {
            var names: [String] = [], at = i
            while true {
                names.append(s.folders[at].name)
                if s.folders[at].parent < 0 { break }
                at = Int(s.folders[at].parent)
            }
            return names.reversed().joined(separator: "/")
        }

        var built = [DiskNode?](repeating: nil, count: s.folders.count)
        for i in s.folders.indices.reversed() where total[i] >= least {
            let f = s.folders[i], here = path(i), name = (f.name as NSString).lastPathComponent
            if f.parent >= 0, LargeFileScanner.isOneFile(URL(filePath: here)) {
                built[i] = make(.file, name, here, total[i], files[i])
                continue
            }
            let inside = Int(f.first)..<Int(f.first + f.folders)
            var children = inside.compactMap { built[$0] }
            for j in inside { built[j] = nil }
            children += (bigOnes[Int32(i)] ?? []).map { make(.file, $0.name, here + "/" + $0.name, $0.size, 1) }
            children.sort { $0.size > $1.size }
            children = Array(children.prefix(DiskMapScanner.most))
            let left = total[i] - children.reduce(0) { $0 + $1.size }
            if !children.isEmpty, left >= least {
                children.append(make(.small, "", "", left, Int(f.folders + f.files) - children.count))
            }
            built[i] = make(here == home ? .home : .folder, name, here, total[i], files[i], children)
        }

        var top = places.compactMap { built[$0] }.sorted { $0.size > $1.size }
        var whole = read
        if let disk {
            // Purgeable space and APFS clones can make the sum differ either way; never draw a negative slice.
            let rest = max(0, disk.used - read)
            whole = read + rest + disk.free
            let shared = min(rest, s.shared)
            if shared >= least { top.append(make(.shared, "", "", shared, s.clones.count)) }
            let system = shared >= least ? rest - shared : rest
            if system > 0 { top.append(make(.system, "", "", system)) }
            if disk.free > 0 { top.append(make(.free, "", "", disk.free)) }
        }
        let root = DiskNode(id: 0, kind: .disk, size: whole, count: places.reduce(0) { $0 + files[$1] }, children: top)
        return DiskMap(root: root, closed: s.closed)
    }
}
