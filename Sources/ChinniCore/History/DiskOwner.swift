import Foundation

/// Whose doing it is that a part of the disk is taken: a program under the name people know it by, or a folder of the person's own.
public enum DiskOwner: Hashable, Sendable {
    case program(String)
    /// A path, with "~" for the home folder.
    case place(String)
    case worktrees, backups, photos, mail, messages, trash
    /// Memory that macOS moved to the disk.
    case swap
    /// Blocks several copies of a file share. They belong to nobody alone.
    case shared
    /// macOS, and whatever could not be read.
    case system
    /// Many small changes together.
    case small
}

/// Saved as one short word. Not `RawRepresentable`: that would make `==` compare the words.
extension DiskOwner: Codable {
    private static let plain: [DiskOwner] = [.worktrees, .backups, .photos, .mail, .messages, .trash, .swap, .shared, .system, .small]
    public init?(word: String) {
        if word.hasPrefix("program:") { self = .program(String(word.dropFirst(8))) }
        else if word.hasPrefix("place:") { self = .place(String(word.dropFirst(6))) }
        else if let one = Self.plain.first(where: { $0.word == word }) { self = one } else { return nil }
    }
    public var word: String {
        switch self {
        case .program(let name): "program:" + name
        case .place(let path): "place:" + path
        case .worktrees: "worktrees"
        case .backups: "backups"
        case .photos: "photos"
        case .mail: "mail"
        case .messages: "messages"
        case .trash: "trash"
        case .swap: "swap"
        case .shared: "shared"
        case .system: "system"
        case .small: "small"
        }
    }
    public init(from decoder: any Decoder) throws { self = DiskOwner(word: try decoder.singleValueContainer().decode(String.self)) ?? .small }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(word) }
}

/// Decides, from the top of the disk downwards, where one owner's part ends and another's begins.
struct DiskOwners: Sendable {
    /// What to look for among the things lying directly in a folder.
    enum Zone: Sendable {
        case home, library, apps, folder, project, agent, cloud, optional, assets, google, local
        /// Every folder here is named after the program it serves.
        case shelf
        /// One owner all the way down.
        case sealed
        var holdsParts: Bool { switch self { case .sealed, .folder: false; default: true } }
    }
    struct Part: Sendable { var owner: DiskOwner; var zone: Zone }

    let home: String
    /// Names of the installed apps by bundle identifier, both in small letters.
    let installed: [String: String]
    private let byName: [String: String]

    init(home: String, installed: [String: String]) {
        self.home = home
        self.installed = Dictionary(installed.map { ($0.lowercased(), $1) }, uniquingKeysWith: { $1 })
        byName = Dictionary(installed.values.map { ($0.lowercased(), $0) }, uniquingKeysWith: { $1 })
    }

    init(_ workspace: Workspace) {
        var found: [String: String] = [:]
        let fm = FileManager.default
        for folder in workspace.applicationFolders {
            for entry in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                let apps = entry.pathExtension == "app" ? [entry] : ((try? fm.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "app" }
                for app in apps { if let id = AppScanner.bundleID(app) { found[id] = Self.known(app.deletingPathExtension().lastPathComponent) } }
            }
        }
        self.init(home: workspace.home.path, installed: found)
    }

    func short(_ path: String) -> String { path == home ? "~" : path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path }

    /// Where reading begins.
    func top(_ path: String) -> Part {
        switch path {
        case home: Part(owner: .place("~"), zone: .home)
        case "/Library": Part(owner: .system, zone: .library)
        case "/opt", "/usr/local": Part(owner: .place(path), zone: .optional)
        case DiskMapScanner.assets: Part(owner: .system, zone: .assets)
        default: path.hasSuffix("/Applications") ? Part(owner: .place(short(path)), zone: .apps) : Part(owner: .place(short(path)), zone: .sealed)
        }
    }

    /// The part a folder begins, or nil when it simply belongs to the folder around it.
    func part(_ name: String, at path: @autoclosure () -> String, in around: Part, isRepository: Bool) -> Part? {
        func sealed(_ o: DiskOwner) -> Part { Part(owner: o, zone: .sealed) }
        switch around.zone {
        case .sealed: return nil
        case .home:
            switch name {
            case "Library": return Part(owner: .place("~/Library"), zone: .library)
            case ".Trash": return sealed(.trash)
            case "Applications": return Part(owner: .place("~/Applications"), zone: .apps)
            case ".cache", ".config": return Part(owner: .place("~/" + name), zone: .shelf)
            case ".local": return Part(owner: .place("~/.local"), zone: .local)
            default: break
            }
            if name.hasPrefix("."), let known = Self.hidden[name] { return sealed(.program(known)) }
            return isRepository ? Part(owner: .place(short(path())), zone: .project) : Part(owner: .place("~/" + name), zone: name.hasPrefix(".") ? .sealed : .folder)
        case .local: return name == "share" || name == "state" ? Part(owner: around.owner, zone: .shelf) : sealed(around.owner)
        case .folder:
            if name.hasSuffix(".photoslibrary") { return sealed(.photos) }
            if isRepository { return Part(owner: .place(short(path())), zone: .project) }
            if Self.agents.contains(name) { return Part(owner: around.owner, zone: .agent) }
            return Self.closed.contains(name) ? sealed(around.owner) : nil
        case .project: return Self.agents.contains(name) ? Part(owner: name == ".claude-worktrees" ? .worktrees : around.owner, zone: name == ".claude-worktrees" ? .sealed : .agent) : sealed(around.owner)
        case .agent: return sealed(name == "worktrees" ? .worktrees : around.owner)
        case .library:
            switch name {
            case "Developer": return sealed(.program("Xcode"))
            case "Mail": return sealed(.mail)
            case "Messages": return sealed(.messages)
            case "Mobile Documents": return sealed(.program("iCloud Drive"))
            case "CloudStorage": return Part(owner: around.owner, zone: .cloud)
            case "Android", "pnpm", "Safari": return sealed(.program(name))
            default: break
            }
            if Self.shelves.contains(name) { return Part(owner: around.owner, zone: .shelf) }
            // The rest of /Library is macOS's own; in the home folder a few folders are.
            return sealed(around.owner == .system || Self.systems.contains(name) ? .system : .place("~/Library/" + name))
        case .cloud: return sealed(.program(Self.clouds[String(name.prefix { $0 != "-" })] ?? String(name.prefix { $0 != "-" })))
        case .shelf:
            if name == "MobileSync" { return sealed(.backups) }
            if name == "Google" { return Part(owner: .program("Google"), zone: .google) }
            return sealed(owner(named: name))
        case .google: return name.hasPrefix("Chrome") ? sealed(.program("Google Chrome")) : sealed(around.owner)
        case .apps:
            if name.hasSuffix(".app") { return sealed(.program(Self.known(String(name.dropLast(4))))) }
            // One level of vendor folders.
            return around.owner.isPlace ? Part(owner: .program(Self.known(name)), zone: .apps) : sealed(around.owner)
        case .optional: return sealed(["homebrew", "Homebrew", "Cellar", "Caskroom"].contains(name) ? .program("Homebrew") : .place(short(path())))
        case .assets: return sealed(name.contains("Simulator") || name.contains("Metal") ? .program("Xcode") : .system)
        }
    }

    /// Folders in Library carry a bundle identifier or a plain name.
    func owner(named raw: String) -> DiskOwner {
        var name = raw
        for end in [".savedState", ".plist", ".binarycookies"] where name.hasSuffix(end) { name = String(name.dropLast(end.count)) }
        // "6N38VWS5BX.ru.keepcoder.Telegram"
        if let dot = name.firstIndex(of: "."), name.distance(from: name.startIndex, to: dot) == 10, name[..<dot].allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) }) { name = String(name[name.index(after: dot)...]) }
        if name.hasPrefix("group.") { name = String(name.dropFirst(6)) }
        let low = name.lowercased()
        if let same = byName[low] { return .program(same) }
        // The longest identifier wins: com.foo.app.helper may be installed next to com.foo.app.
        var end = low[...]
        while true {
            if let app = installed[String(end)] { return .program(app) }
            if let known = Self.identifiers[String(end)] { return known }
            guard let dot = end.lastIndex(of: ".") else { break }
            end = end[..<dot]
        }
        if low.hasPrefix("com.apple.") || Self.systems.contains(name) { return .system }
        return .program(Self.known(name))
    }

    /// Several names, one program.
    static func known(_ name: String) -> String {
        if name.hasPrefix("Xcode") { return "Xcode" }
        return aliases[name.lowercased()] ?? name
    }

    private static let aliases: [String: String] = [
        "claude-cli-nodejs": "Claude", "claude": "Claude", "claude-code": "Claude", "code": "VS Code", "visual studio code": "VS Code", "docker desktop": "Docker", "docker": "Docker",
        "homebrew": "Homebrew", "ms-playwright": "Playwright", "ms-playwright-go": "Playwright", "pip": "Python", "uv": "Python", "cocoapods": "CocoaPods",
        "yarn": "Yarn", "go-build": "Go", "huggingface": "Hugging Face", "electron": "Electron", "electron-builder": "Electron", "codex": "Codex", "codex-runtimes": "Codex",
        "cursor-agent": "Cursor", "cursor": "Cursor", "puppeteer": "Puppeteer", "node-gyp": "Node", "composer": "Composer", "pnpm": "pnpm", "opencode": "opencode",
        "lm-studio": "LM Studio", "torch": "PyTorch", "bluestacks": "BlueStacks",
    ]
    private static let identifiers: [String: DiskOwner] = [
        "com.docker": .program("Docker"), "com.docker.docker": .program("Docker"), "org.swift.swiftpm": .program("Xcode"), "com.apple.dt": .program("Xcode"),
        "com.apple.iphonesimulator": .program("Xcode"), "com.apple.coresimulator": .program("Xcode"), "com.anthropic": .program("Claude"), "com.openai.codex": .program("Codex"),
        "com.todesktop.230313mzl4w4u92": .program("Cursor"), "com.microsoft.vscode": .program("VS Code"), "com.google.android.studio": .program("Android"),
        "com.apple.safari": .program("Safari"), "com.apple.mail": .mail, "com.apple.mobilesms": .messages, "com.apple.photos": .photos, "com.apple.photolibraryd": .photos,
        "com.apple.podcasts": .program("Podcasts"), "com.apple.tv": .program("TV"), "com.apple.music": .program("Music"), "com.apple.garageband": .program("GarageBand"),
        "com.google.chrome": .program("Google Chrome"), "ru.keepcoder.telegram": .program("Telegram"), "uz.chinni.app": .program("Cubeam"),
    ]
    /// Folders of tools in the home folder.
    private static let hidden: [String: String] = [
        ".claude": "Claude", ".codex": "Codex", ".cursor": "Cursor", ".codeium": "Windsurf", ".windsurf": "Windsurf", ".gemini": "Gemini", ".antigravity": "Antigravity",
        ".ollama": "Ollama", ".lmstudio": "LM Studio", ".docker": "Docker", ".npm": "npm", ".nvm": "Node", ".yarn": "Yarn", ".bun": "Bun", ".cargo": "Rust", ".rustup": "Rust",
        ".gradle": "Gradle", ".m2": "Maven", ".android": "Android", ".pub-cache": "Flutter", ".composer": "Composer", ".nuget": "NuGet", ".vscode": "VS Code", ".orbstack": "OrbStack",
        ".colima": "Colima", ".pyenv": "Python", ".conda": "Python", ".rbenv": "Ruby", ".swiftpm": "Xcode", ".expo": "Expo", ".copilot": "Copilot",
    ]
    private static let clouds = ["GoogleDrive": "Google Drive", "OneDrive": "OneDrive", "Dropbox": "Dropbox", "iCloud Drive": "iCloud Drive"]
    private static let shelves: Set<String> = ["Application Support", "Caches", "Containers", "Group Containers", "Daemon Containers", "Logs", "HTTPStorages", "WebKit",
                                               "Saved Application State", "Application Scripts", "Preferences", "Cookies"]
    private static let systems: Set<String> = [
        "Metadata", "Biome", "IntelligencePlatform", "Suggestions", "Trial", "Assistant", "DuetExpertCenter", "Spotlight", "Photos", "Fonts", "Calendars", "Reminders", "Keychains",
        "Accounts", "Application Support", "ContainerManager", "LanguageModeling", "Daemon Containers", "News", "Weather", "Shortcuts", "Staging", "UnifiedAssetFramework", "Finance", "HomeKit",
        "CloudDocs", "CallHistoryDB", "Knowledge", "FileProvider", "Dock", "icdd", "DiskImages", "CrashReporter", "AddressBook", "Animoji", "CoreParsec", "GeoServices", "FamilyCircle",
        "PassKit", "familycircled", "GameKit", "DiagnosticReports",
    ]
    private static let agents: Set<String> = [".claude", ".claude-worktrees", ".codex", ".cursor", ".grok", ".windsurf"]
    /// Nothing of another owner lies in these.
    private static let closed: Set<String> = ["node_modules", "Pods", "DerivedData"]
}

extension DiskOwner {
    public var isPlace: Bool { if case .place = self { true } else { false } }
}
