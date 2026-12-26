import Foundation

/// Why a thing could go. It is the first question of whoever looks at a list, so a section shows its reasons before its files.
/// A thing has one reason at most. What has none stays where it is.
public enum Reason: String, CaseIterable, Sendable, Codable {
    case caches, logs
    case finished, chats, versions, scratch
    case builds, packages, deadSimulators
    case untouched, recordings, copies, installers
    case halfYear, month
    case oldProjects, idleProjects

    public var title: Phrase {
        switch self {
        case .caches, .scratch: "Vaqtinça fayllar"
        case .logs: "Eski iş yozuvlari"
        case .finished: "Tugagan işlar"
        case .chats: "Eski suhbatlar"
        case .versions: "Eski versiyalar"
        case .builds: "Yiğiş natijalari"
        case .packages: "Paketlar"
        case .deadSimulators: "Oçilmaydigan simulyatorlar"
        case .untouched: "Uzoq oçilmaganlar"
        case .recordings: LargeFileScanner.recordings
        case .copies: "Bir xil nusxalar"
        case .installers: LargeFileScanner.installers
        case .halfYear: "Yarim yil oçilmagan"
        case .month: "Bir oy oçilmagan"
        case .oldProjects: "Yarim yil tegilmagan"
        case .idleProjects: "Ikki oy tegilmagan"
        }
    }
    /// What makes it safe, or what the person should know before ticking it.
    public var why: Phrase {
        switch self {
        case .caches: "Ilova özi qayta yaratadi"
        case .logs: "Ilova işlaş payti yozib borgan"
        case .finished: "Hammasi serverda saqlangan"
        case .chats: "Öçirilsa, qaytib kelmaydi"
        case .versions: "Örniga yangisi kelgan"
        case .scratch: "Eskirgan yoki özi qayta yaratiladi"
        case .builds: "Dastur özi qayta yaratadi"
        case .packages: "Kerak bölsa, özi qayta yuklaydi"
        case .deadSimulators: "Tizimi bu Macʼda yöq"
        case .untouched: "Bir yildan beri oçilmagan"
        case .recordings: "3 oydan beri oçilmagan"
        case .copies: "Har biridan bittasi joyida qoladi"
        case .installers: "Ilovasi allaqaçon örnatilgan"
        case .halfYear, .month: "Oxirgi oçilgan kuniga qarab"
        case .oldProjects, .idleProjects: "Muzlatilsa, şunça joy böşaydi"
        }
    }

    /// nil when it has to stay, or when nobody can say without looking.
    public static func of(_ item: CleanItem) -> Reason? {
        guard item.verdict != .blocked else { return nil }
        switch item.kind {
        case .junk: return item.verdict != .safe ? nil : item.group == JunkScanner.logs ? .logs : .caches
        case .largeFile:
            return switch item.group { case LargeFileScanner.installers: .installers; case LargeFileScanner.recordings: .recordings; case LargeFileScanner.old: .untouched; default: nil }
        case .copy: return .copies
        case .worktree: return item.verdict == .safe ? .finished : nil
        // Made anew from the worktree, which itself stays.
        case .buildCache: return .scratch
        case .agent, .pieces:
            if item.group == AgentScanner.chats || item.group == AgentScanner.helpers { return .chats }
            // Models, histories and whatever still seems to be in use are nobody's rubbish.
            guard item.verdict == .safe else { return nil }
            return item.note == AgentScanner.replaced ? .versions : .scratch
        case .simulator, .developer, .tool:
            if item.group == DeveloperScanner.deadSimulators { return .deadSimulators }
            guard item.verdict == .safe else { return nil }
            return [DeveloperScanner.packages, DeveloperScanner.android].contains(item.group) ? .packages : .builds
        // An app is judged as a whole, by the day it was opened.
        case .application, .leftover, .project, .thawed: return nil
        }
    }

    /// An app nobody opened for long. One whose day macOS does not know is left alone.
    public static func of(_ app: InstalledApp, now: Date = .now) -> Reason? {
        guard app.app.verdict != .blocked, let opened = app.opened else { return nil }
        let days = now.timeIntervalSince(opened) / 86_400
        return days >= 180 ? .halfYear : days >= 30 ? .month : nil
    }
    public static func of(_ project: OldProject) -> Reason? {
        guard project.blocked == nil else { return nil }
        return switch project.age { case .halfYear: .oldProjects; case .months: .idleProjects; case .recent: nil }
    }
}

/// A film of the screen or of a call, told by the mark macOS sets on its own recordings or by the name its program gives it. Any other film may be somebody's wedding.
enum Recording {
    static func isOne(_ url: URL, home: URL) -> Bool {
        let sort = FileSort.of(url), name = url.lastPathComponent.precomposedStringWithCanonicalMapping.lowercased()
        // Zoom keeps every call in a folder of its own, and names what the cloud sends after the minute it began.
        if sort == .video || sort == .sound, url.path.hasPrefix(home.path + "/Documents/Zoom/"), name.wholeMatch(of: /(video|audio|zoom_)[0-9a-z_]*\.[a-z0-9]+/) != nil { return true }
        guard sort == .video else { return false }
        if getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, XATTR_NOFOLLOW) >= 0 { return true }
        return name.prefixMatch(of: /(simulator screen recording -.+-|screen recording) [0-9]{4}-[0-9]{2}/) != nil || name.prefixMatch(of: /(запись экрана|ekran kaydı|bildschirmaufnahme) [0-9]{4}-[0-9]{2}/) != nil
            || name.prefixMatch(of: /screenrecording_[0-9]{2}-[0-9]{2}-[0-9]{4}/) != nil || name.prefixMatch(of: /rpreplay_final[0-9]{6}/) != nil || name.prefixMatch(of: /gmt[0-9]{8}-[0-9]{6}_recording/) != nil
    }
}

/// Installers that have done their work: downloaded, named after an app that is here, and older on this Mac than the app itself.
/// Whatever is not plainly so is no installer: a disk image may hold anything.
struct Installers {
    private let apps: [String: Date]

    init(_ workspace: Workspace) {
        var apps: [String: Date] = [:]
        for (url, id) in AppScanner.bundles(in: workspace) {
            guard let came = Self.came(url) else { continue }
            var names = [Self.plain(url.deletingPathExtension().lastPathComponent)]
            if let last = id.split(separator: ".").last.map({ Self.plain(String($0)) }), last.count > 3 { names.append(last) }
            for n in names where n.count > 2 { apps[n] = max(apps[n] ?? .distantPast, came) }
        }
        self.apps = apps
    }

    func isSpent(_ url: URL) -> Bool {
        guard ["dmg", "pkg", "mpkg", "xip"].contains(url.pathExtension.lowercased()), Self.isDownloaded(url), let came = Self.came(url) else { return false }
        // One that came after the app may be its next version, not yet put in.
        return apps[Self.plain(url.deletingPathExtension().lastPathComponent)].map { $0 >= came } ?? false
    }

    /// The day it came to its folder. The dates inside a file travel with it from elsewhere.
    private static func came(_ url: URL) -> Date? { (try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate }
    /// Browsers and messengers leave a mark on what they save. A disk image without one was made here.
    private static func isDownloaded(_ url: URL) -> Bool {
        ["com.apple.quarantine", "com.apple.metadata:kMDItemWhereFroms"].contains { (mark: String) in getxattr(url.path, mark, nil, 0, 0, XATTR_NOFOLLOW) >= 0 }
    }

    private static let noise: Set<String> = ["mac", "macos", "macosx", "osx", "os", "darwin", "universal", "arm64", "arm", "aarch64", "apple", "silicon", "x64", "x86", "amd64", "intel", "installer", "install", "setup", "full",
                                            "latest", "stable", "release", "signed", "app", "desktop", "client", "helper", "launcher", "for", "dmg", "pkg"]
    /// "Figma-116.2 (1)" and "Install Figma" are both "figma".
    static func plain(_ name: String) -> String {
        let words = name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        var all = words.filter { !noise.contains($0) && $0.wholeMatch(of: /v?[0-9]+([a-z]{0,2}[0-9]*)?/) == nil }.joined()
        while let end = ["installer", "setup", "full"].first(where: { all.hasSuffix($0) && all.count > $0.count + 2 }) { all.removeLast(end.count) }
        return all
    }
}
