import ChinniCore
import Foundation
import Testing

@Suite struct InstallWindowTests {
    private func folder(_ name: String, _ app: String? = nil, id: String = "uz.chinni.app", version: String = "1.0.0", in root: URL) throws -> URL {
        let f = root.appending(path: name)
        guard let app else { try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true); return f }
        let inside = f.appending(path: app + "/Contents")
        try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id, "CFBundleShortVersionString": version], format: .xml, options: 0)
            .write(to: inside.appending(path: "Info.plist"))
        return f
    }

    @Test func sendsBackOnlyFromTheInstallWindow() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let window = URL(filePath: "/Volumes/Cubeam")
        func advice(_ isOnImage: Bool, _ applications: [URL]) -> InstallWindow.Advice? {
            InstallWindow.advice(id: "uz.chinni.app", version: "0.11.3", origin: window.appending(path: "Cubeam.app"), isOnImage: isOnImage, applications: applications)
        }
        let empty = try folder("Empty", in: root), stranger = try folder("Stranger", "Cubeam.app", id: "com.example.other", version: "2.0.0", in: root)
        let older = try folder("Older", "Chinni.app", version: "0.9.1", in: root)
        for places in [[empty], [stranger], [older], []] { #expect(advice(true, places)?.window?.path == window.path) }

        let same = try folder("Same", "Cubeam.app", version: "0.11.3", in: root), newer = try folder("Newer", "Cubeam.app", version: "0.12.0", in: root)
        for place in [same, newer] { #expect(advice(true, [empty, place]) == .open(installed: place.appending(path: "Cubeam.app"))) }
        // Opened from where it is installed, also while the image is still there.
        for places in [[empty], [same], [older]] { #expect(advice(false, places) == nil) }
    }

    @Test func knowsAPlaceThatDoesNotLast() {
        let hidden = URL(filePath: "/private/var/folders/x/AppTranslocation/1/d/Cubeam.app")
        #expect(InstallWindow.isTemporary(hidden))
        // Nothing is mounted there, so nothing better is known.
        #expect(InstallWindow.origin(of: hidden) == hidden && !InstallWindow.isOnImage(hidden))
        let here = FileManager.default.temporaryDirectory
        #expect(!InstallWindow.isTemporary(here) && InstallWindow.origin(of: here) == here)
        #expect(!InstallWindow.isTemporary(URL(filePath: "/Applications")))
    }
}

private extension InstallWindow.Advice {
    var window: URL? { if case .move(let w) = self { w } else { nil } }
}
