import Foundation

/// The name a person knows an app by, for folders that carry only its inner one: "com.tinyspeck.slackmacgap" is Slack.
/// Only for showing: what is removed is always decided by the path.
public struct AppNames: Sendable {
    /// By inner name in small letters.
    private let installed: [String: String]

    public init(_ workspace: Workspace) {
        var found: [String: String] = [:]
        for (url, id) in AppScanner.bundles(in: workspace) { found[id.lowercased()] = url.deletingPathExtension().lastPathComponent }
        installed = found
    }
    init(installed: [String: String]) { self.installed = installed }

    /// nil when the folder is not named after an app's inner name; then its own name says enough.
    public func name(for folder: String) -> String? {
        let parts = folder.split(separator: ".").map(String.init)
        guard Self.isInner(parts) else { return nil }
        // The longest beginning that is an app wins, so that a helper's folder is still under its app's name.
        for n in stride(from: parts.count, through: 2, by: -1) {
            let id = parts.prefix(n).joined(separator: ".").lowercased()
            guard let app = installed[id] ?? Self.known[id] else { continue }
            let rest = parts.dropFirst(n).filter { !Self.empty.contains($0.lowercased()) }.joined(separator: " ")
            return rest.isEmpty ? app : "\(app): \(rest)"
        }
        return Self.guess(parts)
    }

    /// "com.figma.Desktop", but not "Google" and not "data.v2".
    private static func isInner(_ parts: [String]) -> Bool {
        guard parts.count >= 3, let first = parts.first?.lowercased(), (2...4).contains(first.count) else { return false }
        return first.allSatisfy { $0.isASCII && $0.isLetter }
    }

    /// The last word that says something, or the maker's.
    private static func guess(_ parts: [String]) -> String {
        let words = parts.dropFirst().filter { !empty.contains($0.lowercased()) }
        guard let last = words.last else { return parts[1].capitalizedFirst }
        return last.split { $0 == "-" || $0 == "_" }.joined(separator: " ").capitalizedFirst
    }

    /// Say what a folder is for, not whose it is.
    private static let empty: Set<String> = ["app", "apps", "application", "client", "desktop", "desktopapp", "mac", "macos", "macosx", "osx", "main", "shipit", "savedstate", "helper", "stable", "release", "ios"]

    /// Inner names nobody could guess the app from.
    private static let known: [String: String] = [
        "com.tinyspeck.slackmacgap": "Slack", "us.zoom.xos": "Zoom", "com.microsoft.vscode": "VS Code", "com.microsoft.teams2": "Microsoft Teams",
        "com.microsoft.edgemac": "Microsoft Edge", "com.google.chrome": "Google Chrome", "com.google.drivefs": "Google Drive", "com.todesktop.230313mzl4w4u92": "Cursor",
        "com.anthropic.claudefordesktop": "Claude", "com.openai.chat": "ChatGPT", "com.openai.codex": "Codex", "ru.keepcoder.telegram": "Telegram", "org.telegram.desktop": "Telegram",
        "com.brave.browser": "Brave", "com.operasoftware.opera": "Opera", "ru.yandex.desktop.yandex-browser": "Yandex Browser", "company.thebrowser.browser": "Arc",
        "com.adobe.acc.adobecreativecloud": "Adobe Creative Cloud", "com.valvesoftware.steam": "Steam", "com.epicgames.epicgameslauncher": "Epic Games", "org.videolan.vlc": "VLC",
        "com.getdropbox.dropbox": "Dropbox", "com.readdle.smartemail-mac": "Spark", "com.hnc.discord": "Discord", "com.lemon.lvoverseas": "CapCut", "com.viber.osx": "Viber",
    ]
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
