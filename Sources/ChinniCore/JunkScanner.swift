import Foundation

public struct JunkScanner: Sendable {
    public struct Root: Sendable {
        public let url: URL
        public let group: Phrase
        let note: Phrase
        let verdict: Verdict
        /// Shown before the folder name when the name alone says nothing.
        var label: String?
        /// While this app runs its files are only offered for review.
        var owner: String?
    }

    static let appCaches: Phrase = "Ilovalar keşi"
    static let logs: Phrase = "Jurnallar"
    static let developer: Phrase = "Dasturlaş vositalari"

    static func roots(in w: Workspace) -> [Root] {
        func h(_ p: String) -> URL { w.home.appending(path: p) }
        let dev: Phrase = "Kerak bölsa qayta yuklanadi yoki yiğiladi"
        return [
            Root(url: h("Library/Caches"), group: appCaches, note: "Ilova uni özi qayta yaratadi", verdict: .safe),
            Root(url: h("Library/Logs"), group: logs, note: "Eski iş yozuvlari", verdict: .safe),
            Root(url: h("Library/Developer/Xcode/DerivedData"), group: developer, note: "Xcode qayta yiğadi", verdict: .safe, owner: "com.apple.dt.Xcode"),
            Root(url: h("Library/Developer/CoreSimulator/Caches"), group: developer, note: dev, verdict: .safe, owner: "com.apple.iphonesimulator"),
            Root(url: h(".npm/_cacache"), group: developer, note: dev, verdict: .safe, label: "npm"),
            Root(url: h(".gradle/caches"), group: developer, note: dev, verdict: .safe, label: "Gradle"),
            Root(url: h(".cache"), group: developer, note: "Içida katta modellar bölişi mumkin, körib tanlang", verdict: .review),
        ]
    }

    /// Caches whose loss costs a long download, so the person decides.
    private static let slowToRestore: Set<String> = ["ms-playwright", "huggingface", "Homebrew", "pip", "CocoaPods", "org.swift.swiftpm"]

    let workspace: Workspace
    let runningApps: Set<String>
    public init(_ workspace: Workspace, runningApps: Set<String>) {
        self.workspace = workspace
        self.runningApps = runningApps
    }

    public func scan(progress: @escaping ProgressHandler) async throws -> [CleanItem] {
        let meter = ProgressMeter(progress)
        var jobs: [(URL, Root)] = []
        for root in Self.roots(in: workspace) {
            let children = (try? FileManager.default.contentsOfDirectory(at: root.url, includingPropertiesForKeys: nil)) ?? []
            jobs += children.map { ($0, root) }
        }
        let running = runningApps
        let items = try await concurrentMap(jobs) { url, root -> CleanItem? in
            let name = url.lastPathComponent
            // Apple's own caches are managed by the system.
            if name.hasPrefix("com.apple.") || name.hasPrefix(".") || name == "CloudKit" || name == "FamilyCircle" { return nil }
            meter.note(path: url.path)
            let measure = try TreeWalker.measure(url), size = measure.size
            guard size >= 1_000_000 else { return nil }
            var verdict = root.verdict, note = root.note
            if let owner = root.owner, running.contains(owner) {
                verdict = .review; note = "Dastur hozir oçiq, avval yoping"
            } else if running.contains(where: { name == $0 || name.hasPrefix($0 + ".") }) {
                verdict = .review; note = "Ilova hozir oçiq, avval yoping"
            } else if Self.slowToRestore.contains(name) {
                verdict = .review; note = "Qayta yuklaş uzoq çözilişi mumkin"
            }
            meter.note(path: url.path, bytes: size, items: 1)
            return CleanItem(url: url, kind: .junk, name: root.label.map { "\($0): \(name)" } ?? name, group: root.group, note: note,
                             size: size, lastUsed: measure.newest == .distantPast ? nil : measure.newest, verdict: verdict, preselected: verdict == .safe)
        }
        return items.compactMap { $0 }.sorted { $0.size > $1.size }
    }
}
