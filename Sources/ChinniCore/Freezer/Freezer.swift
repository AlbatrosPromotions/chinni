import Darwin
import Foundation

/// What is written down beside a frozen project. The archive alone is enough to get everything back; this says where to and proves that nothing changed.
public struct FrozenRecord: Codable, Sendable, Equatable {
    var version = 1
    public var name: String
    /// Where it was, from the home folder on, so it also fits a new Mac.
    public var place: String
    public var frozenAt: Date
    public var lastUsed: Date?
    /// Swift, Unity and the like, only to be shown.
    public var kind: String?
    public var files: Int
    /// Room it took on the disk.
    public var took: Int64
    /// The most it can need when it comes back.
    var room: Int64
    var bytes: Int64
    public var archiveSize: Int64
    /// SHA-256 of the archive file.
    var digest: String
    /// `TreeFacts.print` of the original at the moment it was compared with the archive.
    var tree: String
}

public struct Frozen: Identifiable, Sendable, Equatable, Codable {
    /// Holds the archive and the record.
    public let folder: URL
    public let archive: URL
    /// nil when somebody removed it. The project can still be brought back.
    public let record: FrozenRecord?
    public let archiveSize: Int64
    /// Where it was.
    public let original: URL
    /// A folder stands in the old place again. Perhaps the project itself, put back from the Trash; perhaps something else of the same name.
    public let isTaken: Bool

    public var id: String { folder.path }
    public var name: String { record?.name ?? folder.lastPathComponent }
    public var saved: Int64 { max(0, (record?.took ?? archiveSize) - archiveSize) }
}

public struct Thawed: Sendable, Equatable {
    public let url: URL
    /// Something else had taken its old place, or that place is gone.
    public let isElsewhere: Bool
    /// The archive, now in the Trash. nil when it could not be moved; it then stays in the freezer as a spare.
    public let trashed: Removed?
}

public struct FreezeProgress: Sendable, Equatable {
    public enum Step: Sendable, Equatable { case looking, pressing, checking, laying, done }
    public var step = Step.looking
    /// 0...1 over all steps.
    public var share = 0.0
    public init() {}
}

/// Turns a folder into one compressed file and back.
///
/// Freezing: read everything about the folder → write the archive beside other frozen ones, under a hidden name → read it back and compare it with the folder
/// byte by byte → read everything about the folder again → give the archive its name → move the folder to the Trash. Until the last step nothing outside
/// the freezer is touched, and the last step is one rename. Thawing goes the same way round: unpack under a hidden name, compare, rename into place, and only
/// then does the archive go to the Trash. Whatever stops the work in between, at least one whole copy is always there under its own name.
public struct Freezer: Sendable {
    /// Room that always stays free while something is written.
    public static let reserve: Int64 = 1_500_000_000
    /// Not worth it when less than a sixth is saved.
    static let worth = 0.85
    static let unfinished = [".muzlayapti-", ".eriyapti-"]

    let workspace: Workspace
    /// Free bytes on the disk. Tests put a full disk here.
    var room: @Sendable () -> Int64
    /// Tests break the work off at a chosen moment.
    var at: @Sendable (Moment) throws -> Void = { _ in }
    enum Moment { case packed, compared, named, trashed, unpacked, placed }

    public init(_ workspace: Workspace) {
        self.workspace = workspace
        let home = workspace.home
        room = { DiskSpace.current(at: home)?.free ?? 0 }
    }

    // MARK: What is inside

    public func list() -> [Frozen] {
        workspace.freezers.flatMap { freezer in
            ((try? FileManager.default.contentsOfDirectory(atPath: freezer.path)) ?? []).filter { !$0.hasPrefix(".") }.compactMap { look(at: freezer.appending(path: $0)) }
        }
        .sorted { ($0.record?.frozenAt ?? .distantPast, $1.name) > ($1.record?.frozenAt ?? .distantPast, $0.name) }
    }

    private func look(at folder: URL) -> Frozen? {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        guard let archive = files.first(where: { $0.pathExtension == "aar" }), let size = (try? archive.resourceValues(forKeys: [.fileSizeKey]))?.fileSize else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let record = (try? Data(contentsOf: folder.appending(path: Self.recordName))).flatMap { try? decoder.decode(FrozenRecord.self, from: $0) }
        // A record edited by hand must not lead out of the home folder.
        let place = record.map(\.place).flatMap { p in p.split(separator: "/").contains("..") || p.isEmpty ? nil : p } ?? folder.lastPathComponent
        let original = workspace.home.appending(path: place)
        var st = stat()
        return Frozen(folder: folder, archive: archive, record: record, archiveSize: Int64(size), original: original,
                      isTaken: lstat(original.path, &st) == 0 && st.st_mode & S_IFMT == S_IFDIR)
    }
    private static let recordName = "muz.json"

    /// Removes what an interrupted freezing or thawing left. These are never the only copy of anything.
    public func tidy() {
        guard FileManager.default.fileExists(atPath: workspace.freezer.path), let lock = try? Lock(workspace.freezer) else { return }
        defer { lock.release() }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: workspace.freezer.path)) ?? [] where Self.unfinished.contains(where: name.hasPrefix) {
            Self.scrap(workspace.freezer.appending(path: name))
        }
    }

    // MARK: Freezing

    /// Returns only when the archive is proven and the original is in the Trash. Any error means that the original is where it was, untouched; only `leftInTrash` says that it could not be put back.
    public func freeze(_ project: OldProject, remover: Remover, halt: Halt = Halt(), progress: @escaping @Sendable (FreezeProgress) -> Void = { _ in }) async throws -> (Frozen, Removed) {
        let lock = try prepare()
        defer { lock.release() }
        var before = stat()
        guard lstat(project.url.path, &before) == 0 else { throw SafetyError.missing }
        let frozen = try press(project, halt: halt, progress: progress)
        do {
            try at(.named)
            let item = CleanItem(url: project.url, kind: .project(frozen), name: project.name, group: "Loyihalar", note: .plain(project.place), size: project.size,
                                 lastUsed: project.lastUsed, verdict: .review)
            let removed = try await remover.moveToTrash(item)
            try at(.trashed)
            return (look(at: frozen.folder) ?? frozen, removed)
        } catch {
            // The original stays, so a second copy would only take room. Unless the very same folder is there, the archive is not touched.
            var now = stat()
            if lstat(project.url.path, &now) == 0, now.st_ino == before.st_ino, now.st_dev == before.st_dev { Self.scrap(frozen.folder, in: workspace) }
            throw error
        }
    }

    private func press(_ project: OldProject, halt: Halt, progress: @escaping @Sendable (FreezeProgress) -> Void) throws -> Frozen {
        let url = project.url
        try waitUntilFree(url, halt: halt)
        let meter = StepMeter(progress)
        let before = try TreeFacts.read(url, halt: halt)
        // It is laid out in a deeper folder first, and there every name must still fit into a path.
        if before.longest.utf8.count + workspace.freezer.path.utf8.count + Self.unfinished[1].utf8.count + 40 >= Int(PATH_MAX) { throw FreezeError.tooDeep(before.longest) }
        let took = try TreeWalker.measure(url).size, limit = Int64(Double(max(took, 1)) * Self.worth)
        guard room() > Self.reserve else { throw FreezeError.noRoom }

        let work = workspace.freezer.appending(path: Self.unfinished[0] + UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: false)
        do {
            let archive = work.appending(path: "\(project.name).aar")
            meter.begin(.pressing, from: 0.02, to: 0.52, total: before.bytes)
            try IceBlock.pack(url, to: archive, limit: limit, room: room, halt: halt, tick: { _ = meter.tick($0) })
            try at(.packed)
            meter.begin(.checking, from: 0.52, to: 0.98, total: before.bytes)
            try IceBlock.compare(archive, url, halt: halt, tick: { _ = meter.tick($0) })
            let digest = try IceBlock.digest(archive, halt: halt)
            try at(.compared)
            // What was compared is still what is there.
            guard try TreeFacts.read(url, halt: halt) == before else { throw FreezeError.changed }

            let size = (try? archive.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            let record = FrozenRecord(name: project.name, place: String(url.path.dropFirst(workspace.home.path.count + 1)), frozenAt: Date(), lastUsed: project.lastUsed,
                                      kind: project.kind, files: before.files, took: took, room: before.room + Int64(before.entries) * 4096, bytes: before.bytes,
                                      archiveSize: Int64(size), digest: digest, tree: before.print)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(record).write(to: work.appending(path: Self.recordName))
            Self.flush(work.appending(path: Self.recordName))
            Self.flush(work)
            let place = try Self.name(work, as: workspace.freezer.appending(path: project.name))
            Self.flush(workspace.freezer)
            meter.finish()
            guard let frozen = look(at: place) else { throw FreezeError.damaged }
            return frozen
        } catch {
            Self.scrap(work)
            throw (error as? CocoaError)?.code == .fileWriteOutOfSpace ? FreezeError.noRoom : error
        }
    }

    /// Spotlight and git's own housekeeping look into a folder for a moment and leave.
    private static func patiently(_ halt: Halt?, _ obstacle: () -> Phrase?) throws {
        for attempt in 1... {
            guard let why = obstacle() else { return }
            guard why == ProjectScanner.inUse, attempt < 4 else { throw FreezeError.blocked(why) }
            try halt?.check()
            Thread.sleep(forTimeInterval: 0.7)
        }
    }
    func waitUntilFree(_ url: URL, halt: Halt? = nil) throws { try Self.patiently(halt) { ProjectScanner(workspace).obstacle(to: url) } }

    /// What lies in the Trash is still the very folder that was frozen, and nobody works in it. Asked right after it moved, and again before it is erased.
    func confirm(original trashed: URL, of frozen: Frozen) throws {
        try Self.patiently(nil) { ProjectScanner.isInUse(trashed) ? ProjectScanner.inUse : nil }
        guard let tree = frozen.record?.tree, try TreeFacts.read(trashed).print == tree else { throw FreezeError.changed }
    }

    /// Asked by `Remover` before the original moves, and again before it is erased for good.
    func confirm(_ frozen: Frozen, standsFor url: URL) throws {
        guard let record = frozen.record, SafetyGuard.canonical(url).path == SafetyGuard.canonical(frozen.original).path,
              look(at: frozen.folder)?.record == record, try IceBlock.digest(frozen.archive) == record.digest
        else { throw FreezeError.damaged }
    }

    // MARK: Thawing

    /// Brings the project back and compares it with the archive before the archive goes to the Trash. Any error means that the archive is still in its place.
    public func thaw(_ frozen: Frozen, remover: Remover, halt: Halt = Halt(), progress: @escaping @Sendable (FreezeProgress) -> Void = { _ in }) async throws -> Thawed {
        let lock = try prepare()
        defer { lock.release() }
        let (url, print) = try lay(frozen, halt: halt, progress: progress)
        try at(.placed)
        let item = CleanItem(url: frozen.folder, kind: .thawed(Proof(project: url, tree: print)), name: frozen.name, group: "Loyihalar", size: frozen.archiveSize, verdict: .safe)
        return Thawed(url: url, isElsewhere: url.path != frozen.original.path, trashed: try? await remover.moveToTrash(item))
    }

    private func lay(_ frozen: Frozen, halt: Halt, progress: @escaping @Sendable (FreezeProgress) -> Void) throws -> (URL, String) {
        let fm = FileManager.default, meter = StepMeter(progress)
        guard let now = look(at: frozen.folder) else { throw SafetyError.missing }
        if let digest = now.record?.digest, try IceBlock.digest(now.archive, halt: halt) != digest { throw FreezeError.damaged }
        let need = now.record?.room ?? now.archiveSize * 5
        guard room() - need > Self.reserve else { throw FreezeError.noRoom }

        let work = workspace.freezer.appending(path: Self.unfinished[1] + UUID().uuidString), tree = work.appending(path: "x")
        try fm.createDirectory(at: tree, withIntermediateDirectories: true)
        do {
            let total = now.record?.bytes ?? now.archiveSize * 4, room = room
            meter.begin(.laying, from: 0.02, to: 0.55, total: total)
            try IceBlock.unpack(now.archive, to: tree, halt: halt) { n in
                if meter.tick(n), room() < Self.reserve / 3 { halt.set(.noRoom) }
            }
            try at(.unpacked)
            meter.begin(.checking, from: 0.55, to: 0.98, total: total)
            try IceBlock.compare(now.archive, tree, halt: halt) { _ = meter.tick($0) }
            sync()
            let print = try TreeFacts.read(tree, halt: halt).print

            // Its old place, if that is still there on the same disk and free. Never over something else.
            var goal = now.original
            let parent = goal.deletingLastPathComponent()
            try? fm.createDirectory(at: parent, withIntermediateDirectories: true)
            var here = stat(), there = stat()
            if stat(parent.path, &there) != 0 || stat(work.path, &here) != 0 || here.st_dev != there.st_dev || access(parent.path, W_OK) != 0 {
                goal = workspace.home.appending(path: goal.lastPathComponent)
            }
            let place = try Self.name(tree, as: goal)
            Self.flush(place.deletingLastPathComponent())
            Self.scrap(work)
            meter.finish()
            return (place, print)
        } catch {
            Self.scrap(work)
            throw error
        }
    }

    /// What `Remover` needs to know before an archive may go to the Trash.
    public struct Proof: Sendable, Equatable, Codable {
        public let project: URL
        /// nil when the project was not brought back by us just now: then the archive itself is held against it.
        let tree: String?
    }

    func confirm(_ proof: Proof, of folder: URL) throws {
        var st = stat()
        guard lstat(proof.project.path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR else { throw SafetyError.missing }
        guard let tree = proof.tree else {
            guard let frozen = look(at: folder) else { throw SafetyError.missing }
            return try IceBlock.compare(frozen.archive, proof.project, halt: Halt(), tick: { _ in })
        }
        guard try TreeFacts.read(proof.project).print == tree else { throw FreezeError.changed }
    }

    /// The frozen copy of a project that seems to be back in its place. It goes only if both turn out to be the same to the last byte.
    public static func spare(_ frozen: Frozen) -> CleanItem? {
        guard frozen.isTaken else { return nil }
        return CleanItem(url: frozen.folder, kind: .thawed(Proof(project: frozen.original, tree: nil)), name: frozen.name, group: "Loyihalar", size: frozen.archiveSize, verdict: .review)
    }

    // MARK: Files

    private func prepare() throws -> Lock {
        let folder = workspace.freezer, isNew = !FileManager.default.fileExists(atPath: folder.path)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var st = stat()
        guard lstat(folder.path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR else { throw SafetyError.protectedPlace }
        if isNew { try? Self.letter.write(to: folder.appending(path: "README.txt"), atomically: true, encoding: .utf8) }
        return try Lock(folder)
    }

    /// Only one freezing or thawing at a time, also when two copies of the app are open. The lock goes with the process that holds it.
    private final class Lock: @unchecked Sendable {
        private let fd: Int32
        init(_ folder: URL) throws {
            fd = open(folder.appending(path: ".qulf").path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw SafetyError.noPermission }
            guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); throw FreezeError.busy }
        }
        func release() { flock(fd, LOCK_UN); close(fd) }
    }

    /// Gives a finished folder its name in one step. When the name is taken, the next free one: "dokon 2".
    private static func name(_ folder: URL, as goal: URL) throws -> URL {
        for n in 1...999 {
            let place = n == 1 ? goal : goal.deletingLastPathComponent().appending(path: "\(goal.lastPathComponent) \(n)")
            if renamex_np(folder.path, place.path, UInt32(RENAME_EXCL)) == 0 { return place }
            guard errno == EEXIST || errno == ENOTEMPTY else { throw errno == ENOSPC ? FreezeError.noRoom : SafetyError.noPermission }
        }
        throw SafetyError.noPermission
    }

    private static func flush(_ url: URL) {
        let fd = open(url.path, O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { return }
        if fcntl(fd, F_FULLFSYNC) != 0 { fsync(fd) }
        close(fd)
    }

    /// Removes a half-made folder of our own, also when files in it are locked.
    private static func scrap(_ folder: URL) {
        guard unfinished.contains(where: folder.lastPathComponent.hasPrefix) else { return }
        if (try? FileManager.default.removeItem(at: folder)) == nil { try? wipe(folder) }
    }

    /// Projects may hold files and folders that are locked against deleting, as Go's own cache does.
    static func wipe(_ folder: URL) throws {
        unlock(folder)
        try FileManager.default.removeItem(at: folder)
    }

    static func unlock(_ folder: URL) {
        try? TreeWalker.walk(folder) { e in
            lchflags(e.path, 0)
            if e.isDirectory { chmod(e.path, 0o700) }
            return .go
        }
        // Access lists may forbid deleting too.
        _ = try? Command.run(URL(filePath: "/bin/chmod"), ["-R", "-N", folder.path], timeout: 600)
    }

    /// An archive whose original never left. It takes a hidden name first, so a break here leaves only something for `tidy`.
    private static func scrap(_ folder: URL, in workspace: Workspace) {
        guard folder.deletingLastPathComponent().path == workspace.freezer.path else { return }
        let hidden = workspace.freezer.appending(path: unfinished[0] + UUID().uuidString)
        if renamex_np(folder.path, hidden.path, UInt32(RENAME_EXCL)) == 0 { scrap(hidden) }
    }

    /// Lies in the folder for whoever finds it without the app, in all three languages.
    private static var letter: String {
        let what: Phrase = "Bu yerda Cubeam muzlatgan loyihalar turadi. Ularning asli diskda yöq, şuning uçun papkalarni öçirmang."
        let how: Phrase = "Qaytariş: Cubeam → Muzlatgiç → Qaytariş. Cubeam bölmasa, .aar faylni ikki marta bosing, macOS uni özi oçadi."
        return Language.allCases.map { what.text(in: $0) + "\n" + how.text(in: $0) + "\n" }.joined(separator: "\n")
    }
}

public extension Workspace {
    /// A visible folder of the person's own: it is backed up like any other and does not go when the app is removed.
    /// Whoever froze something while the app was called Chinni goes on using that folder. It holds real projects, so it is never moved.
    var freezer: URL { freezers.last ?? home.appending(path: Self.freezerNames[0]) }
    /// Those that are there. Both only when somebody brought an old one back from a backup.
    var freezers: [URL] { Self.freezerNames.map { home.appending(path: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) } }
    /// Today's name and the one from before. Nothing that looks for files goes into either.
    static let freezerNames = ["Cubeam Muzlatgich", "Chinni Muzlatgich"]
}

/// Bytes into a share of the whole, told at most twenty times a second.
private final class StepMeter: @unchecked Sendable {
    private let lock = NSLock(), tell: @Sendable (FreezeProgress) -> Void
    private var state = FreezeProgress(), from = 0.0, to = 0.0, total: Int64 = 1, done: Int64 = 0, last = Date.distantPast
    init(_ tell: @escaping @Sendable (FreezeProgress) -> Void) { self.tell = tell; tell(state) }

    func begin(_ step: FreezeProgress.Step, from: Double, to: Double, total: Int64) {
        lock.lock(); defer { lock.unlock() }
        (self.from, self.to, self.total, done) = (from, to, max(1, total), 0)
        state.step = step
        state.share = from
        tell(state)
    }
    /// True when it was told, which is a good moment for other things that need not happen for every byte.
    @discardableResult func tick(_ bytes: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        done += Int64(bytes)
        let now = Date()
        guard now.timeIntervalSince(last) > 0.05 else { return false }
        last = now
        state.share = from + (to - from) * min(1, Double(done) / Double(total))
        tell(state)
        return true
    }
    func finish() { lock.lock(); defer { lock.unlock() }; state.step = .done; state.share = 1; tell(state) }
}
