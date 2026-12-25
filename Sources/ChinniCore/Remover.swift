import AppKit

public struct Removed: Sendable, Equatable {
    public let item: CleanItem
    /// nil when the item's own program deleted it at once.
    public let trashed: URL?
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
        case .copy(let twin): try CopyScanner.confirm(item.url, twin)
        case .tool(let job):
            try workspace.tools.run(job)
            return Removed(item: item, trashed: nil)
        case .junk, .largeFile: break
        }

        let trashed = try await trash(item)
        // Drop git's record only when nothing was at stake, so a restored worktree with edits still works.
        if case .worktree(let repository) = item.kind, item.verdict == .safe {
            _ = try? git?.run(["worktree", "remove", item.url.path], in: repository)
        }
        return Removed(item: item, trashed: trashed)
    }

    private func trash(_ item: CleanItem) async throws -> URL {
        let fm = FileManager.default
        if let folder = workspace.trashOverride {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appending(path: "\(UUID().uuidString)-\(item.url.lastPathComponent)")
            try fm.moveItem(at: item.url, to: target)
            return target
        }
        do {
            var result: NSURL?
            try fm.trashItem(at: item.url, resultingItemURL: &result)
            guard let url = result as URL? else { throw SafetyError.noPermission }
            return url
        } catch {
            // App Store apps belong to the system; Finder can ask for the password.
            if case .application = item.kind, let moved = try? await NSWorkspace.shared.recycle([item.url]), let url = moved[item.url] {
                return url
            }
            throw SafetyError.noPermission
        }
    }

    /// Permanently erases things this app itself moved to the Trash.
    public func erase(_ removed: Removed) throws {
        guard let trashed = removed.trashed else { return }
        let url = SafetyGuard.canonical(trashed)
        let inTrash = if let folder = workspace.trashOverride {
            SafetyGuard.isInside(url, folder)
        } else {
            url.deletingLastPathComponent().lastPathComponent == ".Trash" || url.path.contains("/.Trashes/")
        }
        guard inTrash else { throw SafetyError.outsideAllowedArea }
        try FileManager.default.removeItem(at: url)
        // Until now the simulator could be put back, so Xcode kept its record.
        if case .simulator(let id) = removed.item.kind { workspace.tools.forget(simulator: id) }
    }
}
