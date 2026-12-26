import Foundation

public struct JunkScanner: Sendable {
    public struct Root: Sendable {
        public let url: URL
        public let group: Phrase
        let note: Phrase
        let verdict: Verdict
    }

    static let appCaches: Phrase = "Ilovalarning vaqtinça fayllari"
    static let logs: Phrase = "Eski iş yozuvlari"

    static func roots(in w: Workspace) -> [Root] {
        func h(_ p: String) -> URL { w.home.appending(path: p) }
        return [
            Root(url: h("Library/Caches"), group: appCaches, note: "Ilova uni özi qayta yaratadi", verdict: .safe),
            Root(url: h("Library/Logs"), group: logs, note: "Ilova işlaş payti yozib borgan", verdict: .safe),
        ]
    }

    let workspace: Workspace
    let runningApps: Set<String>
    /// Its own files are never offered: it is always open, and an update may lie there half loaded.
    let ownBundleID: String?
    public init(_ workspace: Workspace, runningApps: Set<String>, ownBundleID: String? = nil) {
        self.workspace = workspace
        self.runningApps = runningApps
        self.ownBundleID = ownBundleID
    }

    /// Named after an app that is open now, or after a part of it.
    static func isOpen(_ url: URL, _ running: Set<String>) -> Bool {
        let name = url.lastPathComponent
        return running.contains { name == $0 || name.hasPrefix($0 + ".") }
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress)
        var jobs: [(URL, Root)] = []
        // Listed under developer junk or AI agents, with an explanation of their own.
        let places = DeveloperScanner.places(in: workspace), shared = places.filter { $0.each && !$0.prefix.isEmpty }
        let elsewhere = Set(places.filter { $0.prefix.isEmpty }.map(\.url.path))
            .union(AgentScanner.claimed(in: "Library/Caches").map { workspace.library.appending(path: "Caches/\($0)").path })
        for root in Self.roots(in: workspace) {
            func list(_ url: URL) -> [URL] { (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [] }
            jobs += list(root.url).filter { !elsewhere.contains($0.path) }.flatMap { url -> [URL] in
                // Google keeps a browser and a developer's tool under one roof, and only the browser is meant here.
                guard let place = shared.first(where: { $0.url.path == url.path }) else { return [url] }
                let inside = list(url), rest = inside.filter { !$0.lastPathComponent.hasPrefix(place.prefix) }
                return rest.count == inside.count ? [url] : rest
            }.map { ($0, root) }
        }
        let running = runningApps, names = AppNames(workspace), own = ownBundleID.map { Set([$0]) } ?? [], open = OpenFiles.recent()
        let items = try await concurrentMap(jobs) { url, root -> CleanItem? in
            let name = url.lastPathComponent
            // Apple's own caches are managed by the system.
            if name.hasPrefix("com.apple.") || name.hasPrefix(".") || name == "CloudKit" || name == "FamilyCircle" { return nil }
            if Self.isOpen(url, own) { return nil }
            // Older JetBrains programs keep the history of the person's code among their caches. Nothing makes that anew.
            if FileManager.default.fileExists(atPath: url.appending(path: "LocalHistory").path) { return nil }
            meter.note(path: url.path)
            let measure = try TreeWalker.measure(url), size = measure.size
            guard size >= 1_000_000 else { return nil }
            var verdict = root.verdict, note = root.note
            // Also a service without a window: it would go on writing in the Trash, and the space would never come free.
            if Self.isOpen(url, running) || open.workOn(url) {
                verdict = .review; note = "Ilova hozir oçiq, avval yoping"
            }
            meter.note(path: url.path, bytes: size, items: 1)
            return CleanItem(url: url, kind: .junk, name: names.name(for: name) ?? name, group: root.group, note: note,
                             size: size, lastUsed: measure.newest == .distantPast ? nil : measure.newest, verdict: verdict, preselected: verdict == .safe)
        }
        return items.compactMap { $0 }.sorted { $0.size > $1.size }
    }
}
