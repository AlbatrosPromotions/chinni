import AppKit

public struct Removed: Sendable, Equatable {
    public let item: CleanItem
    /// nil when the item's own program deleted it at once.
    public let trashed: URL?
    /// The other files of an item made of many.
    var others: [URL] = []

    /// Nothing of it is in the Trash any more. Only macOS's plain "no such file" counts: without the access to the disk everything there looks missing.
    public var isGone: Bool { trashed != nil && ([trashed].compactMap { $0 } + others).allSatisfy(Remover.isGone) }
}

public struct RemovalFailure: Sendable, Equatable {
    public let item: CleanItem
    public let reason: String
    public init(item: CleanItem, reason: String) { self.item = item; self.reason = reason }
}

/// Moves items to the Trash, and can then erase exactly those items and nothing else in it.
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
        case .junk, .largeFile: break
        }

        let trashed = try await trash(item.url, isApplication: { if case .application = item.kind { true } else { false } }())
        // Drop git's record only when nothing was at stake, so a restored worktree with edits still works.
        if case .worktree(let repository) = item.kind, item.verdict == .safe {
            _ = try? git?.run(["worktree", "remove", item.url.path], in: repository)
        }
        return Removed(item: item, trashed: trashed)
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
        return Removed(item: item, trashed: moved.first?.to, others: moved.dropFirst().map(\.to))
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
            return
        }
        // From here on the frozen copy is the only one: the folder in the Trash must still be the one that was frozen, and the copy is read through once more.
        if case .project(let frozen) = removed.item.kind {
            guard let trashed = removed.trashed else { throw SafetyError.missing }
            try Freezer(workspace).confirm(frozen, standsFor: removed.item.url)
            try Freezer(workspace).confirm(original: trashed, of: frozen)
        }
        for url in [removed.trashed].compactMap({ $0 }) + removed.others { try erase(url, meter) }
        // Until now the simulator could be put back, so Xcode kept its record.
        if case .simulator(let id) = removed.item.kind { workspace.tools.forget(simulator: id) }
    }

    private static let erasing = NSLock()

    private func erase(_ trashed: URL, _ meter: EraseMeter?) throws {
        let url = SafetyGuard.canonical(trashed)
        let inTrash = if let folder = workspace.trashOverride {
            SafetyGuard.isInside(url, folder)
        } else {
            url.deletingLastPathComponent().lastPathComponent == ".Trash" || url.path.contains("/.Trashes/")
        }
        guard inTrash else { throw SafetyError.outsideAllowedArea }
        do { try Eraser.remove(url, meter) } catch {
            if Self.isGone(url) { return }
            // Folders closed to writing and locked files, as caches and projects have them.
            Freezer.unlock(url)
            do { try Eraser.remove(url, meter) } catch { if !Self.isGone(url) { throw error } }
        }
    }
}
