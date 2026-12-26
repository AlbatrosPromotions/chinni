import AppKit

public struct Removed: Sendable, Equatable {
    /// One file or folder: where it was and where it is in the Trash.
    public struct Move: Sendable, Equatable {
        public let from: URL, to: URL
        /// Which file that is. nil when macOS does not let the app look into the Trash.
        let mark: FileMark?
        init(from: URL, to: URL, mark: FileMark?) { self.from = from; self.to = to; self.mark = mark }
        init(from: URL, to: URL) { self.init(from: from, to: to, mark: FileMark(to)) }
        /// By path: the same folder may be written with a slash at the end or without.
        public static func == (a: Self, b: Self) -> Bool { a.from.path == b.from.path && a.to.path == b.to.path && a.mark == b.mark }

        /// Not there any more, or something else stands there under its name.
        var isGone: Bool { Remover.isGone(to) || isAnother }
        var isAnother: Bool { if let mark, let now = FileMark(to) { mark != now } else { false } }
        /// Surely there, and the same.
        var isThere: Bool { mark != nil && FileMark(to) == mark }
    }
    public let item: CleanItem
    /// Empty when the item's own program deleted it at once. More than one for an item made of many files.
    public let moves: [Move]

    init(item: CleanItem, moves: [Move]) { self.item = item; self.moves = moves }
    init(item: CleanItem, trashed: URL?) { self.init(item: item, moves: trashed.map { [Move(from: item.url, to: $0)] } ?? []) }

    /// nil when the item's own program deleted it at once.
    public var trashed: URL? { moves.first?.to }
    /// Something of it is kept only for the way back.
    public var needsSettling: Bool { if case .worktree = item.kind { item.verdict == .safe && !moves.isEmpty } else { false } }
    /// Nothing of it is in the Trash any more. Only macOS's plain "no such file" counts: without the access to the disk everything there looks missing.
    public var isGone: Bool {
        // Another folder in the place of a frozen project is worth a word, so that one is left to the freezer's own check.
        if case .project = item.kind { return !moves.isEmpty && moves.allSatisfy { Remover.isGone($0.to) } }
        return !moves.isEmpty && moves.allSatisfy(\.isGone)
    }
    /// Seen in the Trash with its own eyes, so there is really something to erase.
    public var isThere: Bool { moves.contains(where: \.isThere) }
}

public struct RemovalFailure: Sendable, Equatable {
    public let item: CleanItem
    public let reason: String
    /// Trying once more can help: an app gets closed, a permission given. What has changed needs another look first.
    public let canRetry: Bool
    public init(item: CleanItem, reason: String, canRetry: Bool = false) { self.item = item; self.reason = reason; self.canRetry = canRetry }
    public init(item: CleanItem, _ error: any Error) {
        let canRetry = switch error as? SafetyError {
        case .changedSinceScan, .protectedPlace, .outsideAllowedArea, .notAWorktree, .missing, .placeTaken: false
        case .appIsRunning, .noPermission, .toolFailed, .inUse, nil: true
        }
        // macOS words its own errors in its own language and speaks of file names; what it comes to is that it did not let the app.
        let isForeign = [NSCocoaErrorDomain, NSPOSIXErrorDomain, NSOSStatusErrorDomain].contains((error as NSError).domain)
        self.init(item: item, reason: (isForeign ? SafetyError.noPermission : error).localizedDescription, canRetry: canRetry)
    }
}

/// Moves items to the Trash, and can then put back or erase exactly those items and nothing else in it.
public struct Remover: Sendable {
    let workspace: Workspace
    let git: Git?
    let runningApps: @Sendable () -> Set<String>

    public init(_ workspace: Workspace, git: Git?, runningApps: @escaping @Sendable () -> Set<String>) {
        self.workspace = workspace
        self.git = git
        self.runningApps = runningApps
    }

    public func moveToTrash(_ item: CleanItem) async throws -> Removed {
        try SafetyGuard(workspace).check(item)
        switch item.kind {
        case .worktree(let repository):
            guard let git else { throw SafetyError.notAWorktree }
            let now = try WorktreeScanner(workspace, git: git).inspectAgain(item.url, repository: repository)
            // Anything new since the person looked at the list stops the removal.
            guard now.verdict <= item.verdict, now.verdict == .safe || now.note == item.note
            else { throw SafetyError.changedSinceScan(now.note) }
        case .buildCache(let worktree):
            guard let git else { throw SafetyError.notAWorktree }
            try WorktreeScanner(workspace, git: git).confirmCache(item.url, in: worktree)
        case .application(let id), .leftover(let id):
            if runningApps().contains(id) { throw SafetyError.appIsRunning }
        case .developer:
            let owners = DeveloperScanner.place(of: item.url, in: workspace)?.owners ?? []
            if !runningApps().isDisjoint(with: owners) { throw SafetyError.appIsRunning }
            if OpenFiles.now().touch(item.url) { throw SafetyError.inUse }
        case .simulator(let id):
            guard let now = workspace.tools.simulators()?.first(where: { $0.id == id }) else { throw SafetyError.toolFailed }
            if now.isBooted { throw SafetyError.appIsRunning }
        case .agent: try AgentScanner(workspace, runningApps: runningApps()).confirm(item.url)
        case .pieces(let pieces): return try await trash(item, try await AgentScanner(workspace, runningApps: runningApps()).confirm(pieces))
        case .copy(let twin): try CopyScanner.confirm(item.url, twin)
        case .tool(let job):
            try workspace.tools.run(job)
            return Removed(item: item, trashed: nil)
        case .project(let frozen):
            let freezer = Freezer(workspace)
            try freezer.confirm(frozen, standsFor: item.url)
            // Pressing takes minutes, and somebody may have opened the project meanwhile.
            try freezer.waitUntilFree(item.url)
            guard try TreeFacts.read(item.url).print == frozen.record?.tree else { throw FreezeError.changed }
            let trashed = try await trash(item.url)
            // Opened or written to while it moved: a program would go on working in the Trash, so the folder goes back.
            do { try freezer.confirm(original: trashed, of: frozen) } catch {
                do { try FileManager.default.moveItem(at: trashed, to: item.url) } catch { throw FreezeError.leftInTrash }
                throw error
            }
            return Removed(item: item, trashed: trashed)
        case .thawed(let proof): try Freezer(workspace).confirm(proof, of: item.url)
        // The list may be some days old, and the app open by now.
        case .junk:
            if JunkScanner.isOpen(item.url, runningApps()) { throw SafetyError.appIsRunning }
            if OpenFiles.recent().workOn(item.url) { throw SafetyError.inUse }
        case .largeFile: if OpenFiles.recent().workOn(item.url) { throw SafetyError.inUse }
        }

        return Removed(item: item, trashed: try await trash(item.url, isApplication: { if case .application = item.kind { true } else { false } }()))
    }

    /// Back to where it was, all of it or nothing. What stands there now is never replaced.
    public func putBack(_ removed: Removed) throws {
        // The frozen copy stands for a project; the freezer has its own way back.
        if case .project = removed.item.kind { throw SafetyError.protectedPlace }
        guard !removed.moves.isEmpty else { throw SafetyError.missing }
        Self.erasing.lock()
        defer { Self.erasing.unlock() }
        let fm = FileManager.default
        for m in removed.moves {
            guard isInTrash(SafetyGuard.canonical(m.to)) else { throw SafetyError.outsideAllowedArea }
            guard !m.isGone else { throw SafetyError.missing }
            guard Self.isGone(m.from) else { throw SafetyError.placeTaken }
        }
        var done: [Removed.Move] = []
        do {
            for m in removed.moves {
                try fm.createDirectory(at: m.from.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.moveItem(at: m.to, to: m.from)
                done.append(m)
            }
        } catch {
            for m in done.reversed() { try? fm.moveItem(at: m.from, to: m.to) }
            throw SafetyError.noPermission
        }
    }

    /// Once nobody can take it back here any more. Git keeps its record of a worktree until then, so that one put back works as before,
    /// and for good when something in it was at stake.
    public func settle(_ removed: Removed) {
        // `git worktree remove` deletes what stands at that place, so there must be nothing.
        guard removed.needsSettling, case .worktree(let repository) = removed.item.kind, Self.isGone(removed.item.url) else { return }
        _ = try? git?.run(["worktree", "remove", removed.item.url.path], in: repository)
    }

    /// All of the pieces, or none: when one cannot be moved, those already in the Trash are put back.
    private func trash(_ item: CleanItem, _ pieces: [Pieces.Piece]) async throws -> Removed {
        var moved: [(from: URL, to: URL)] = []
        do {
            for piece in pieces {
                let url = URL(filePath: piece.path)
                moved.append((url, try await trash(url)))
            }
        } catch {
            for m in moved.reversed() { try? FileManager.default.moveItem(at: m.to, to: m.from) }
            throw error
        }
        var item = item
        item.size = pieces.reduce(0) { $0 + $1.size }
        return Removed(item: item, moves: moved.map { .init(from: $0.from, to: $0.to) })
    }

    private func trash(_ item: URL, isApplication: Bool = false) async throws -> URL {
        let fm = FileManager.default
        if let folder = workspace.trashOverride {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appending(path: "\(UUID().uuidString)-\(item.lastPathComponent)")
            try fm.moveItem(at: item, to: target)
            return target
        }
        do {
            var result: NSURL?
            try fm.trashItem(at: item, resultingItemURL: &result)
            guard let url = result as URL? else { throw SafetyError.noPermission }
            return url
        } catch {
            // App Store apps belong to the system; Finder can ask for the password.
            if isApplication, let moved = try? await NSWorkspace.shared.recycle([item]), let url = moved[item] {
                return url
            }
            throw SafetyError.noPermission
        }
    }

    static func isGone(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) != 0 && errno == ENOENT
    }

    /// Permanently erases things this app itself moved to the Trash. What is gone already, emptied in Finder say, is no failure.
    public func erase(_ removed: Removed, _ meter: EraseMeter? = nil) throws {
        // One at a time: a second run would trip over what the first is just taking away.
        Self.erasing.lock()
        defer { Self.erasing.unlock() }
        if removed.isGone {
            if case .simulator(let id) = removed.item.kind { workspace.tools.forget(simulator: id) }
            settle(removed)
            return
        }
        // From here on the frozen copy is the only one: the folder in the Trash must still be the one that was frozen, and the copy is read through once more.
        if case .project(let frozen) = removed.item.kind {
            guard let trashed = removed.trashed else { throw SafetyError.missing }
            try Freezer(workspace).confirm(frozen, standsFor: removed.item.url)
            try Freezer(workspace).confirm(original: trashed, of: frozen)
        }
        for m in removed.moves where !m.isAnother { try erase(m.to, meter) }
        // Until now the simulator could be put back, so Xcode kept its record.
        if case .simulator(let id) = removed.item.kind { workspace.tools.forget(simulator: id) }
        settle(removed)
    }

    private static let erasing = NSLock()

    private func isInTrash(_ url: URL) -> Bool {
        if let folder = workspace.trashOverride { return SafetyGuard.isInside(url, folder) }
        return url.deletingLastPathComponent().lastPathComponent == ".Trash" || url.path.contains("/.Trashes/")
    }

    private func erase(_ trashed: URL, _ meter: EraseMeter?) throws {
        let url = SafetyGuard.canonical(trashed)
        guard isInTrash(url) else { throw SafetyError.outsideAllowedArea }
        do { try Eraser.remove(url, meter) } catch {
            if Self.isGone(url) { return }
            // Folders closed to writing and locked files, as caches and projects have them.
            Freezer.unlock(url)
            do { try Eraser.remove(url, meter) } catch { if !Self.isGone(url) { throw error } }
        }
    }
}
