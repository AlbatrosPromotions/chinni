import Foundation

/// Where to look for the picture of a program or of a folder, the best place first. Only says where; the app reads and draws.
public struct PictureSource: Hashable, Sendable {
    /// Apps on the disk. One without a picture of its own is passed over.
    public var bundles: [String]
    /// Apps known only by their inner names.
    public var ids: [String]
    /// Drawn when none of them has a picture.
    public var symbol: String
    public init(bundles: [String], ids: [String] = [], symbol: String) { self.bundles = bundles; self.ids = ids; self.symbol = symbol }
}

extension Program {
    public var picture: PictureSource {
        let own = bundle.isEmpty ? [] : [bundle]
        // Claude Code comes packed as an app without a picture, and a terminal beside its name says something else.
        if let tool, tool != .other { return PictureSource(bundles: own, ids: tool.apps, symbol: tool.symbol) }
        // What runs inside a simulator goes under one name in the record.
        if name == "Simulator", bundle.isEmpty { return PictureSource(bundles: [], symbol: "iphone") }
        let symbol = isSystem || isOfXcode ? "gearshape.fill" : Self.runsContainers(name, bundle) ? Tool.docker.symbol : bundle.isEmpty ? "terminal.fill" : "macwindow"
        return PictureSource(bundles: own, symbol: symbol)
    }
}

extension Tool {
    /// Apps of the same maker under the same name, whose picture people know the tool by.
    var apps: [String] {
        switch self {
        case .claude: ["com.anthropic.claudefordesktop"]
        case .codex: ["com.openai.codex", "com.openai.chat"]
        case .cursor: ["com.todesktop.230313mzl4w4u92"]
        case .xcode: ["com.apple.dt.Xcode"]
        default: []
        }
    }
    var symbol: String {
        switch self {
        case .claude, .codex, .cursor: "sparkles"
        case .database: "cylinder.split.1x2.fill"
        case .docker: "shippingbox.fill"
        case .swift: "swift"
        case .xcode: "hammer.fill"
        case .shell, .other: "terminal.fill"
        case .node, .vite, .next, .nuxt, .expo, .php, .python, .ruby, .java, .gradle, .go, .cargo: "chevron.left.forwardslash.chevron.right"
        }
    }
}

extension PictureSource {
    /// The app a folder of caches or records belongs to, by its inner name or by its own.
    public static func folder(_ name: String, home: URL) -> PictureSource {
        let parts = name.split(separator: ".")
        // "com.app.name.helper" is still that app's.
        var ids = parts.count < 2 ? [] : stride(from: parts.count, through: 2, by: -1).map { parts.prefix($0).joined(separator: ".") }
        if name.hasPrefix("claude-") { ids += Tool.claude.apps }
        return PictureSource(bundles: ["/Applications/\(name).app", home.appending(path: "Applications/\(name).app").path], ids: ids, symbol: "folder")
    }
}
