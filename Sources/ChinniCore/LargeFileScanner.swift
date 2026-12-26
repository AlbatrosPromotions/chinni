import Foundation

public struct LargeFileScanner: Sendable {
    public static let minimum: Int64 = 100_000_000
    static let oldAfter: TimeInterval = 365 * 86_400, recordingAfter: TimeInterval = 90 * 86_400

    static let old: Phrase = "Bir yildan beri oçilmagan", recent: Phrase = "Bir yil içida oçilgan"
    static let recordings: Phrase = "Ekran va Zoom yozuvlari", installers: Phrase = "Örnatuvçi fayllar"

    /// Libraries whose contents only their own app may manage.
    private static let hiddenBundles: Set<String> = ["photoslibrary", "photolibrary", "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle"]
    private static let bundles: Set<String> = ["app", "bundle", "framework", "xcarchive", "sparsebundle", "pvm", "utm", "vmwarevm", "logicx", "band", "pkg", "mpkg", "key", "pages", "numbers", "rtfd", "docset", "xcodeproj", "playground"]

    static func isBundle(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        guard !ext.isEmpty, !hiddenBundles.contains(ext) else { return false }
        return bundles.contains(ext) || (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
    }

    /// True for anything Finder shows as a single file, libraries included.
    static func isOneFile(_ url: URL) -> Bool { hiddenBundles.contains(url.pathExtension.lowercased()) || isBundle(url) }

    let workspace: Workspace
    public init(_ workspace: Workspace) { self.workspace = workspace }

    public func scan(progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress)
        let top = (try? FileManager.default.contentsOfDirectory(at: workspace.home, includingPropertiesForKeys: nil)) ?? []
        let starts = top.filter { !$0.lastPathComponent.hasPrefix(".") && $0.lastPathComponent != "Library" && !Workspace.freezerNames.contains($0.lastPathComponent) }
        let now = Date(), spent = Installers(workspace)
        let found = try await concurrentMap(starts) { start -> [CleanItem] in
            var items: [CleanItem] = []
            var bundles: [URL] = []
            func add(_ url: URL, size: Int64, used: Date) {
                guard size >= Self.minimum else { return }
                let idle = now.timeIntervalSince(used)
                let group = spent.isSpent(url) ? Self.installers : idle > Self.recordingAfter && Recording.isOne(url, home: workspace.home) ? Self.recordings : idle > Self.oldAfter ? Self.old : Self.recent
                meter.note(path: url.path, bytes: size, items: 1)
                items.append(CleanItem(
                    url: url, kind: .largeFile, name: url.lastPathComponent,
                    group: group,
                    note: .plain(url.deletingLastPathComponent().path.replacingOccurrences(of: workspace.home.path, with: "~")),
                    size: size, lastUsed: used, verdict: .review))
            }
            try TreeWalker.walk(start) { e in
                if e.name.hasPrefix(".") { return .skipChildren }
                if e.isDirectory {
                    meter.note(path: e.path)
                    let ext = (e.name as NSString).pathExtension.lowercased()
                    if Self.hiddenBundles.contains(ext) || e.name == "node_modules" { return .skipChildren }
                    let url = URL(filePath: e.path)
                    if Self.isBundle(url) { bundles.append(url); return .skipChildren }
                } else if e.isRegularFile, e.allocated >= Self.minimum {
                    // With a second name somewhere else, nothing comes back when this one goes.
                    add(URL(filePath: e.path), size: e.links > 1 ? 0 : TreeWalker.reclaimable(e.path, allocated: e.allocated), used: LastUse.date(e.path, modified: e.modified, accessed: e.accessed))
                }
                return .go
            }
            for b in bundles {
                let m = try TreeWalker.measure(b)
                add(b, size: m.size, used: LastUse.date(b.path, modified: m.newest, accessed: m.newest))
            }
            return items
        }
        return found.flatMap { $0 }.sorted { $0.size > $1.size }
    }
}
