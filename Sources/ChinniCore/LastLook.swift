import Foundation

/// The last list of one section, kept so that it is there again after the app was closed. On this Mac only, next to the app's own files.
public struct LastLook: Sendable, Equatable {
    public let at: Date
    public let items: [CleanItem]
    public let apps: [InstalledApp]
    public init(at: Date, items: [CleanItem], apps: [InstalledApp] = []) { self.at = at; self.items = items; self.apps = apps }

    /// Older than this says little about the Mac of today.
    static let life: TimeInterval = 3 * 24 * 3600

    private struct Page: Codable {
        /// The texts belong to one version of the app.
        let version: String, at: Date, items: [CleanItem], apps: [InstalledApp], stamps: [String: Stamp]
    }
    /// A file of the person's own is listed again only while it is the one they saw: neither replaced nor written to.
    private struct Stamp: Codable, Equatable {
        let mark: FileMark, size: Int64, modified: Int64
        init?(_ url: URL) {
            var st = stat()
            guard let mark = FileMark(url), lstat(url.path, &st) == 0 else { return nil }
            self.mark = mark
            size = st.st_size
            modified = Int64(st.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(st.st_mtimespec.tv_nsec)
        }
    }

    public static func folder(in w: Workspace, id: String) -> URL { w.library.appending(path: "Application Support/\(id)/looks") }
    private static func file(_ name: String, in folder: URL) -> URL { folder.appending(path: name) }

    private static func isOwnFile(_ item: CleanItem) -> Bool {
        switch item.kind { case .largeFile, .copy: true; default: false }
    }

    public func save(_ name: String, version: String, in folder: URL) {
        var stamps: [String: Stamp] = [:]
        for item in items where Self.isOwnFile(item) { stamps[item.id] = Stamp(item.url) }
        let coder = PropertyListEncoder()
        coder.outputFormat = .binary
        guard let data = try? coder.encode(Page(version: version, at: at, items: apps.isEmpty ? items : [], apps: apps, stamps: stamps)),
              let packed = try? (data as NSData).compressed(using: .lzfse) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? packed.write(to: Self.file(name, in: folder), options: .atomic)
    }

    /// Without what has gone since. nil when it is too old, or from another version of the app.
    public static func load(_ name: String, version: String, in folder: URL, now: Date = .now) -> LastLook? {
        guard let packed = try? Data(contentsOf: file(name, in: folder)) as NSData, let data = try? packed.decompressed(using: .lzfse) as Data,
              let page = try? PropertyListDecoder().decode(Page.self, from: data),
              page.version == version, page.at <= now, now.timeIntervalSince(page.at) < life else { return nil }
        func isThere(_ item: CleanItem) -> Bool {
            switch item.kind {
            // No file of their own to look at. They are asked about again before anything is removed.
            case .tool, .pieces: true
            case .largeFile, .copy: page.stamps[item.id].map { $0 == Stamp(item.url) } ?? false
            default: FileMark(item.url) != nil
            }
        }
        let apps = page.apps.filter { isThere($0.app) }.map { app in
            var app = app
            app.leftovers.removeAll { !isThere($0) }
            return app
        }
        return LastLook(at: page.at, items: page.apps.isEmpty ? page.items.filter(isThere) : apps.flatMap { [$0.app] + $0.leftovers }, apps: apps)
    }
}
