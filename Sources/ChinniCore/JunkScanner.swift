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
    public init(_ workspace: Workspace, runningApps: Set<String>) {
        self.workspace = workspace
        self.runningApps = runningApps
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress)
        var jobs: [(URL, Root)] = []
        // Listed under developer junk or AI agents, with an explanation of their own.
        let elsewhere = Set(DeveloperScanner.places(in: workspace).map(\.url.path))
            .union(AgentScanner.claimed(in: "Library/Caches").map { workspace.library.appending(path: "Caches/\($0)").path })
        for root in Self.roots(in: workspace) {
            let children = (try? FileManager.default.contentsOfDirectory(at: root.url, includingPropertiesForKeys: nil)) ?? []
            jobs += children.filter { !elsewhere.contains($0.path) }.map { ($0, root) }
        }
        let running = runningApps, names = AppNames(workspace)
        let items = try await concurrentMap(jobs) { url, root -> CleanItem? in
            let name = url.lastPathComponent
            // Apple's own caches are managed by the system.
            if name.hasPrefix("com.apple.") || name.hasPrefix(".") || name == "CloudKit" || name == "FamilyCircle" { return nil }
            meter.note(path: url.path)
            let measure = try TreeWalker.measure(url), size = measure.size
            guard size >= 1_000_000 else { return nil }
            var verdict = root.verdict, note = root.note
            if running.contains(where: { name == $0 || name.hasPrefix($0 + ".") }) {
                verdict = .review; note = "Ilova hozir oçiq, avval yoping"
            }
            meter.note(path: url.path, bytes: size, items: 1)
            return CleanItem(url: url, kind: .junk, name: names.name(for: name) ?? name, group: root.group, note: note,
                             size: size, lastUsed: measure.newest == .distantPast ? nil : measure.newest, verdict: verdict, preselected: verdict == .safe)
        }
        return items.compactMap { $0 }.sorted { $0.size > $1.size }
    }
}
