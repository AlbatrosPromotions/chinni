import Foundation

public struct InstalledApp: Identifiable, Sendable, Equatable, Codable {
    public var id: String { app.id }
    public var app: CleanItem
    public var leftovers: [CleanItem]
    public let bundleID: String
    /// When the person opened it last, as Finder says it. nil when macOS does not know.
    public var opened: Date?
    public var total: Int64 { app.size + leftovers.reduce(0) { $0 + $1.size } }
}

public struct AppScanner: Sendable {
    static func leftoverFolders(in w: Workspace) -> [URL] {
        ["Application Support", "Caches", "Preferences", "Containers", "Saved Application State",
         "HTTPStorages", "WebKit", "Logs", "LaunchAgents", "Application Scripts", "Cookies"]
            .map { w.library.appending(path: $0) }
    }

    let workspace: Workspace
    let runningApps: Set<String>
    let ownBundleID: String?
    public init(_ workspace: Workspace, runningApps: Set<String>, ownBundleID: String? = nil) {
        self.workspace = workspace
        self.runningApps = runningApps
        self.ownBundleID = ownBundleID
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> [InstalledApp] {
        let meter = ProgressMeter(progress)
        let fm = FileManager.default
        let found = Self.bundles(in: workspace).filter { !$0.1.hasPrefix("com.apple.") && $0.1 != ownBundleID }
        let ids = Set(found.map { $0.1.lowercased() })
        var index: [(URL, String)] = []
        for folder in Self.leftoverFolders(in: workspace) {
            index += ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).map { ($0, folder.lastPathComponent) }
        }
        let candidates = index, running = runningApps
        let copies = Dictionary(found.map { ($0.1.lowercased(), 1) }, uniquingKeysWith: +)
        return try await concurrentMap(found) { url, id in
            meter.note(path: url.path)
            let isOpen = running.contains(id)
            let m = try TreeWalker.measure(url)
            let used = (try? url.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate
            let opened = LastUse.opened(url)
            let name = url.deletingPathExtension().lastPathComponent
            let app = CleanItem(url: url, kind: .application(bundleID: id), name: name, group: "Ilovalar",
                                note: isOpen ? "Hozir oçiq, avval yoping" : .plain(id), size: m.size, lastUsed: opened ?? used,
                                verdict: isOpen ? .blocked : .review)
            var leftovers: [CleanItem] = []
            // Two copies of one app share their files, so those stay until the last copy goes.
            if copies[id.lowercased()] == 1 {
                for (file, folder) in candidates where Self.belongs(file.lastPathComponent, to: id, installed: ids) {
                    let size = try TreeWalker.measure(file).size
                    leftovers.append(CleanItem(url: file, kind: .leftover(bundleID: id), name: file.lastPathComponent,
                                               group: .plain(name), note: Self.what(folder), size: size,
                                               verdict: isOpen ? .blocked : .review))
                }
            }
            let result = InstalledApp(app: app, leftovers: leftovers.sorted { $0.size > $1.size }, bundleID: id, opened: opened)
            meter.note(path: url.path, bytes: result.total, items: 1)
            return result
        }.sorted { $0.total > $1.total }
    }

    /// What an app keeps in a folder of the library, in words that need no knowledge of macOS.
    static func what(_ folder: String) -> Phrase {
        switch folder {
        case "Application Support", "Containers": "Ilovada saqlangan maʼlumotlar"
        case "Preferences": "Ilova sozlamalari"
        case "Logs": "Iş yozuvlari"
        case "LaunchAgents": "Özi işga tuşadigan qismi"
        default: "Vaqtinça fayllar"
        }
    }

    /// Every app in the folders for apps, with its inner name.
    static func bundles(in w: Workspace) -> [(URL, String)] {
        let fm = FileManager.default
        var found: [(URL, String)] = []
        for folder in w.applicationFolders {
            for e in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                // One level of vendor folders, e.g. /Applications/Vendor/App.app
                let apps = e.pathExtension == "app" ? [e]
                    : ((try? fm.contentsOfDirectory(at: e, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "app" }
                found += apps.compactMap { a in bundleID(a).map { (a, $0) } }
            }
        }
        return found
    }

    static func bundleID(_ app: URL) -> String? {
        guard let data = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let id = plist["CFBundleIdentifier"] as? String, id.contains("."), id.count > 4 else { return nil }
        return id
    }

    /// Matches by bundle identifier only. Matching by display name catches other apps' files.
    static func belongs(_ file: String, to id: String, installed: Set<String>) -> Bool {
        let f = file.lowercased(), id = id.lowercased()
        guard f == id || f.hasPrefix(id + ".") else { return false }
        // "com.foo.app.helper.plist" belongs to com.foo.app.helper when that is installed too.
        return !installed.contains { $0.count > id.count && (f == $0 || f.hasPrefix($0 + ".")) }
    }
}
