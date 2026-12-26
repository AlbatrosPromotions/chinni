import Foundation

public enum ModuleKind: String, CaseIterable, Sendable, Identifiable {
    case worktrees, junk, large, apps
    public var id: String { rawValue }
}

/// How sure we are that removing an item loses nothing.
public enum Verdict: Int, Sendable, Comparable, Codable {
    /// Can be rebuilt or already lives elsewhere. May be preselected.
    case safe
    /// The person has to look first. Never preselected.
    case review
    /// Cannot be selected at all.
    case blocked
    public static func < (a: Verdict, b: Verdict) -> Bool { a.rawValue < b.rawValue }
}

public struct CleanItem: Identifiable, Sendable, Equatable, Codable {
    public enum Kind: Sendable, Equatable, Codable {
        case junk
        case largeFile
        case application(bundleID: String)
        case leftover(bundleID: String)
        case worktree(repository: URL)
        /// A rebuildable folder inside a worktree that itself has to stay.
        case buildCache(worktree: URL)
        /// A cache or build product of a developer tool, from the fixed list in `DeveloperScanner`.
        case developer
        case simulator(id: String)
        /// One folder an AI agent left, from the fixed list in `AgentScanner`.
        case agent
        /// Many files of one sort, such as the old chats of one project. Each is checked on its own.
        case pieces(Pieces)
        /// Saved more than once. Goes only while the same contents still lie somewhere else.
        case copy(Twin)
        /// Has no file to move: its own program deletes it at once, past the Trash.
        case tool(ToolJob)
        /// The original of a project whose frozen copy has just been proven.
        case project(Frozen)
        /// A frozen copy whose project is back in its place.
        case thawed(Freezer.Proof)
    }

    public var id: String { if case .pieces(let p) = kind { p.id } else { url.path } }
    public let url: URL
    public let kind: Kind
    public var name: String
    /// Section the item is listed under.
    public var group: Phrase
    /// Short plain-language explanation of the verdict.
    public var note: Phrase
    public var size: Int64
    public var lastUsed: Date?
    public var verdict: Verdict
    public var preselected: Bool

    /// The worktree a build cache sits in, so its space is not counted twice.
    public var parentID: String? { if case .buildCache(let w) = kind { w.path } else { nil } }

    /// Gone the moment it is cleaned, with nothing left in the Trash to take back.
    public var skipsTrash: Bool { if case .tool = kind { true } else { false } }

    public init(url: URL, kind: Kind, name: String, group: Phrase, note: Phrase = "",
                size: Int64, lastUsed: Date? = nil, verdict: Verdict, preselected: Bool = false) {
        self.url = url
        self.kind = kind
        self.name = name
        self.group = group
        self.note = note
        self.size = size
        self.lastUsed = lastUsed
        self.verdict = verdict
        self.preselected = preselected && verdict == .safe
    }
}

extension CleanItem {
    /// Where its files lie. What only its own program can delete lies nowhere.
    var places: [String] { switch kind { case .pieces(let p): p.parts.map(\.path); case .tool: []; default: [url.path] } }

    /// All of it is inside one of these folders, so it goes and comes back with them.
    public func lies(in folders: Set<String>) -> Bool {
        let places = places
        return !places.isEmpty && !folders.isEmpty && places.allSatisfy { path in
            var up = path[...]
            while let cut = up.lastIndex(of: "/"), cut > up.startIndex {
                up = up[..<cut]
                if folders.contains(String(up)) { return true }
            }
            return false
        }
    }

    /// Each thing once, where it was named first. One folder can stand in two lists, as a cache and as what an app left,
    /// and a large file can lie in a worktree that goes whole.
    public static func once(_ items: [CleanItem]) -> [CleanItem] {
        let folders = Set(items.lazy.flatMap(\.places))
        var named: Set<String> = []
        return items.filter { i in
            let places = i.places.isEmpty ? [i.id] : i.places
            defer { named.formUnion(places) }
            return !named.isSuperset(of: places) && !i.lies(in: folders)
        }
    }
}

public struct ScanProgress: Sendable, Equatable {
    public var path: String
    public var bytesFound: Int64
    public var itemsFound: Int
    public init(path: String = "", bytesFound: Int64 = 0, itemsFound: Int = 0) {
        self.path = path
        self.bytesFound = bytesFound
        self.itemsFound = itemsFound
    }
}

public typealias ProgressHandler = @Sendable (ScanProgress) -> Void

/// Everything that points at the Mac being cleaned. Tests swap it for a scratch folder.
public struct Workspace: Sendable {
    public var home: URL
    public var applicationFolders: [URL]
    /// nil means the system Trash.
    public var trashOverride: URL?
    /// Where programs put temporary files. Only the real Mac and the sandbox name one.
    public var temporary: URL
    public var tools = DeveloperTools()

    public init(home: URL, applicationFolders: [URL], trashOverride: URL? = nil, tools: DeveloperTools = DeveloperTools()) {
        self.tools = tools
        self.home = Self.real(home)
        temporary = self.home.appending(path: "tmp")
        self.applicationFolders = applicationFolders.map(Self.real)
        self.trashOverride = trashOverride.map(Self.real)
    }

    /// `resolvingSymlinksInPath` hides `/private`, which breaks path comparisons with realpath results.
    static func real(_ url: URL) -> URL {
        guard let p = realpath(url.path, nil) else { return url }
        defer { free(p) }
        return URL(filePath: String(cString: p))
    }

    public static var live: Workspace {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var w = Workspace(home: home, applicationFolders: [
            URL(filePath: "/Applications"), home.appending(path: "Applications"),
        ], tools: .locate(home: home))
        w.temporary = URL(filePath: "/private/tmp")
        return w
    }

    /// A pretend Mac rooted at `root`, used by tests and by `CHINNI_SANDBOX`.
    public static func sandbox(_ root: URL) -> Workspace {
        var w = Workspace(home: root.appending(path: "home"),
                          applicationFolders: [root.appending(path: "Applications")],
                          trashOverride: root.appending(path: "Trash"), tools: .pretend(in: root))
        w.temporary = real(root).appending(path: "tmp")
        return w
    }

    public var library: URL { home.appending(path: "Library") }
}

public struct DiskSpace: Sendable, Equatable {
    public var total: Int64
    public var free: Int64
    public var used: Int64 { max(0, total - free) }
    public init(total: Int64, free: Int64) { self.total = total; self.free = free }

    public static func current(at url: URL) -> DiskSpace? {
        guard let a = try? FileManager.default.attributesOfFileSystem(forPath: url.path),
              let total = a[.systemSize] as? Int64, let free = a[.systemFreeSize] as? Int64 else { return nil }
        return DiskSpace(total: total, free: free)
    }
}
