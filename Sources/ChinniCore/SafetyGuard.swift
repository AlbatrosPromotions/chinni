import Foundation

public enum SafetyError: Error, Equatable, LocalizedError {
    case outsideAllowedArea, protectedPlace, missing, notAWorktree, changedSinceScan(Phrase), appIsRunning, noPermission, toolFailed, inUse, placeTaken

    public var errorDescription: String? {
        switch self {
        case .outsideAllowedArea: tr("Ruxsat etilgan joydan taşqarida")
        case .protectedPlace: tr("Himoyalangan joy")
        case .missing: tr("Topilmadi, allaqaçon öçirilgan")
        case .notAWorktree: tr("Bu loyiha nusxasi emas")
        case .changedSinceScan(let why): tr("Tekşiruvdan keyin özgargan: \(why)")
        case .appIsRunning: tr("Ilova oçiq. Avval uni yoping")
        case .noPermission: tr("macOS ruxsat bermadi")
        case .inUse: tr("Hozir işlatilmoqda, işi tugagaç urinib köring")
        case .placeTaken: tr("Örnida yangisi paydo bölgan")
        case .toolFailed: tr("Uning öz dasturi öçira olmadi")
        }
    }
}

/// The single gate every removal passes, checked again at the moment of removal.
public struct SafetyGuard: Sendable {
    let workspace: Workspace
    public init(_ workspace: Workspace) { self.workspace = workspace }

    /// Real location of the item itself: links in parent folders are resolved, the last component is not.
    static func canonical(_ url: URL) -> URL {
        Workspace.real(url.deletingLastPathComponent()).appending(path: url.lastPathComponent)
    }

    static func isInside(_ url: URL, _ folder: URL) -> Bool {
        let base = Workspace.real(folder).path
        return url.path.hasPrefix(base.hasSuffix("/") ? base : base + "/")
    }

    public func check(_ item: CleanItem) throws {
        if case .tool(let job) = item.kind {
            guard item.verdict != .blocked, job.isValid else { throw SafetyError.protectedPlace }
            return
        }
        if case .pieces(let pieces) = item.kind {
            guard item.verdict != .blocked, !pieces.parts.isEmpty else { throw SafetyError.protectedPlace }
            for p in pieces.parts {
                let url = URL(filePath: p.path)
                guard !p.path.contains("/../"), AgentScanner.allows(url, pieces.sort, in: workspace) else { throw SafetyError.outsideAllowedArea }
                var st = stat()
                // One that is gone already is left out later. A link never goes.
                if lstat(p.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFLNK { throw SafetyError.protectedPlace }
            }
            return
        }
        let name = item.url.lastPathComponent
        guard !name.isEmpty, name != ".", name != "..", name != "/" else { throw SafetyError.protectedPlace }
        let url = Self.canonical(item.url)
        var st = stat()
        guard lstat(url.path, &st) == 0 else { throw SafetyError.missing }
        guard item.verdict != .blocked else { throw SafetyError.protectedPlace }

        let home = workspace.home, freezers = Workspace.freezerNames.map { Workspace.real(home.appending(path: $0)) }
        // What lies in the freezer is the only copy of somebody's work. One kind may go: a copy whose project is back.
        if case .thawed = item.kind {
            guard freezers.contains(where: { url.deletingLastPathComponent().path == $0.path }), !name.hasPrefix(".") else { throw SafetyError.outsideAllowedArea }
            guard (st.st_mode & S_IFMT) == S_IFDIR else { throw SafetyError.protectedPlace }
            return
        }
        guard freezers.allSatisfy({ url.path != $0.path && !Self.isInside(url, $0) && !Self.isInside($0, url) }) else { throw SafetyError.protectedPlace }
        switch item.kind {
        case .junk:
            guard JunkScanner.roots(in: workspace).contains(where: { Self.isInside(url, $0.url) })
            else { throw SafetyError.outsideAllowedArea }
        case .largeFile:
            guard Self.isInside(url, home) else { throw SafetyError.outsideAllowedArea }
            let relative = url.path.dropFirst(home.path.count + 1).split(separator: "/")
            guard relative.first != "Library", !relative.contains(where: { $0.hasPrefix(".") })
            else { throw SafetyError.protectedPlace }
            // A single file, or a bundle that Finder shows as one file. Never a plain folder.
            if (st.st_mode & S_IFMT) == S_IFDIR, !LargeFileScanner.isBundle(url) { throw SafetyError.protectedPlace }
        case .copy(let twin):
            guard EverydayFiles.isOrdinary(url.path, home: home) else { throw SafetyError.outsideAllowedArea }
            // A second name of one file is not a second copy.
            guard (st.st_mode & S_IFMT) == S_IFREG, st.st_nlink == 1, !twin.others.isEmpty else { throw SafetyError.protectedPlace }
        case .application(let id):
            guard workspace.applicationFolders.contains(where: { Self.isInside(url, $0) }), url.pathExtension == "app"
            else { throw SafetyError.outsideAllowedArea }
            guard !id.hasPrefix("com.apple.") else { throw SafetyError.protectedPlace }
        case .leftover(let id):
            guard !id.hasPrefix("com.apple."),
                  AppScanner.leftoverFolders(in: workspace).contains(where: {
                      Self.canonical(url.deletingLastPathComponent()).path == Self.canonical($0).path
                  })
            else { throw SafetyError.outsideAllowedArea }
        case .worktree:
            guard Self.isInside(url, home) else { throw SafetyError.outsideAllowedArea }
            guard Self.isLinkedWorktree(url) else { throw SafetyError.notAWorktree }
        case .buildCache(let worktree):
            guard Self.isInside(url, home), Self.isInside(url, worktree) else { throw SafetyError.outsideAllowedArea }
            guard Self.isLinkedWorktree(worktree) else { throw SafetyError.notAWorktree }
            guard (st.st_mode & S_IFMT) == S_IFDIR, WorktreeScanner.isCacheFolder(url, listed: true) else { throw SafetyError.protectedPlace }
        case .developer:
            guard Self.isInside(url, home), DeveloperScanner.place(of: url, in: workspace) != nil else { throw SafetyError.outsideAllowedArea }
            guard (st.st_mode & S_IFMT) != S_IFLNK else { throw SafetyError.protectedPlace }
        case .simulator(let id):
            guard UUID(uuidString: id) != nil, name == id,
                  url.deletingLastPathComponent().path == Workspace.real(DeveloperScanner.simulatorFolder(in: workspace)).path
            else { throw SafetyError.outsideAllowedArea }
            guard (st.st_mode & S_IFMT) == S_IFDIR else { throw SafetyError.protectedPlace }
        case .agent:
            guard AgentScanner.spot(of: url, in: workspace) != nil else { throw SafetyError.outsideAllowedArea }
            guard (st.st_mode & S_IFMT) != S_IFLNK else { throw SafetyError.protectedPlace }
        case .project:
            guard Self.isInside(url, home) else { throw SafetyError.outsideAllowedArea }
            let relative = url.path.dropFirst(home.path.count + 1).split(separator: "/").map(String.init)
            guard relative.first != "Library", !relative.contains(where: { $0.hasPrefix(".") }), relative.count > 1 || !ProjectScanner.ordinary.contains(relative[0]),
                  (st.st_mode & S_IFMT) == S_IFDIR, url.path == item.url.path else { throw SafetyError.protectedPlace }
        case .tool, .pieces, .thawed: break
        }
    }

    /// A linked worktree has a `.git` *file*. A main repository has a folder and is never touched.
    private static func isLinkedWorktree(_ url: URL) -> Bool {
        var g = stat()
        return lstat(url.appending(path: ".git").path, &g) == 0 && (g.st_mode & S_IFMT) == S_IFREG
    }
}
