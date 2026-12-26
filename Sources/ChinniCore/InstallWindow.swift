import Foundation

/// Cubeam can be opened right in the window it is installed from. It works there, but only until the disk image is put away:
/// it stays out of the menu bar and cannot update.
public enum InstallWindow {
    /// macOS runs a freshly downloaded app from a hidden copy that nothing can be written to; without that it runs from the image itself.
    public static func isTemporary(_ app: URL) -> Bool { isHidden(app) || isOnImage(app) }
    /// The volume of an image that people download cannot be written to. Neither can the hidden copy, which says nothing about where it came from.
    public static func isOnImage(_ app: URL) -> Bool { !isHidden(app) && (try? app.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true }
    private static func isHidden(_ app: URL) -> Bool { app.path.contains("/AppTranslocation/") }

    /// Where the person really opened it. The hidden copy is a mount of that place, and the system names the place it was made from.
    public static func origin(of app: URL) -> URL {
        var place = statfs()
        guard isHidden(app), statfs(app.path, &place) == 0 else { return app }
        let from = withUnsafeBytes(of: &place.f_mntfromname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return from.hasPrefix("/") ? URL(filePath: from) : app
    }

    public enum Advice: Equatable, Sendable {
        /// Drag it over in this window.
        case move(window: URL)
        /// That was done already, and the wrong one of the two was opened.
        case open(installed: URL)
    }
    /// nil when it was opened from anywhere but an image. An older one in Applications is replaced by dragging, as if nothing were there.
    public static func advice(id: String, version: String, origin: URL, isOnImage: Bool, applications: [URL]) -> Advice? {
        guard isOnImage else { return nil }
        for folder in applications {
            for name in ["Cubeam.app", "Chinni.app"] {
                let app = folder.appending(path: name)
                guard let data = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")),
                      let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      info["CFBundleIdentifier"] as? String == id, let its = info["CFBundleShortVersionString"] as? String,
                      its.compare(version, options: .numeric) != .orderedAscending else { continue }
                return .open(installed: app)
            }
        }
        return .move(window: origin.deletingLastPathComponent())
    }
}
