import AppKit
import ChinniCore
import MetalKit
import SwiftUI

/// The panel's background with this Mac's plate on it. The menu bar never wakes the graphics chip:
/// the main program paints the pictures when the ornament has grown, and leaves them among its caches.
/// Until then, or if they are cleaned away, the panel shows the ones that came with the app.
@MainActor @Observable
final class BarArt {
    static let shared = BarArt()
    /// What the pictures show; nil for the ones that came with the app.
    private var shown: String?
    @ObservationIgnored private var cache: [String: NSImage] = [:]
    @ObservationIgnored private var asked: (mark: String, at: Date)?

    enum Layer: String, CaseIterable { case clean, dust }
    private nonisolated static func file(_ l: Layer, dark: Bool) -> String { "room-\(dark ? "dark" : "light")-\(l.rawValue).heic" }

    func picture(_ l: Layer, dark: Bool) -> NSImage {
        // Read here, so that the panel is drawn again when they change.
        let name = Self.file(l, dark: dark), from = shown == nil ? Self.bundled : Self.folder
        if let i = cache[name] { return i }
        let i = NSImage(contentsOf: from.appending(path: name)) ?? NSImage(contentsOf: Self.bundled.appending(path: name)) ?? NSImage(size: BarFrame.size)
        cache[name] = i
        return i
    }

    func refresh() {
        let wanted = Self.mark, ready = Self.painted
        guard shown != wanted else { return }
        // Yesterday's leaves are better than somebody else's plate.
        if let ready, ready != shown, ready == wanted || ready.hasPrefix(Self.owner) { show(ready) }
        // One that cannot be painted is not asked for every twenty seconds.
        guard ready != wanted, asked.map({ $0.mark != wanted || -$0.at.timeIntervalSinceNow > 600 }) ?? true else { return }
        asked = (wanted, .now)
        Task {
            if await BarControl.paintPlate(), let now = Self.painted { show(now) }
        }
    }
    private func show(_ mark: String) {
        cache = [:]
        shown = mark
    }

    // MARK: On disk

    private static var bundled: URL {
        #if DEBUG
        URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../Resources/Bar").standardizedFileURL
        #else
        BarControl.resources.appending(path: "Bar")
        #endif
    }
    private static var folder: URL {
        #if DEBUG
        // A pretend plate must not end up in the real panel.
        if OwnPlate.shared.isPretend { return FileManager.default.temporaryDirectory.appending(path: "ChinniPlate-\(getpid())") }
        #endif
        return URL.cachesDirectory.appending(path: BarControl.mainID).appending(path: "Plate")
    }
    /// Goes up when the drawing itself changes.
    private static var owner: String { "4-\(OwnPlate.shared.naqsh.hand)-" }
    private static var mark: String { owner + "\(Int((OwnPlate.shared.life.bloom * 100).rounded()))" }
    private static var painted: String? { try? String(contentsOf: folder.appending(path: "painted"), encoding: .utf8) }

    /// Run by the main program, for the menu bar.
    static func paintOwn() -> Bool {
        let own = OwnPlate.shared, mark = mark, done = folder.appending(path: "painted")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard paint(own.style, bloom: own.life.bloom, to: folder) else { return false }
            // Last, so that half a set is never taken for a whole one.
            try mark.write(to: done, atomically: true, encoding: .utf8)
            return true
        } catch {
            NSLog("Chinni plate for the menu bar: \(error)")
            return false
        }
    }

    static func paint(_ style: PlateStyle, bloom: Double, to folder: URL) -> Bool {
        guard let device = MTLCreateSystemDefaultDevice(), let r = PlateRenderer(device: device, format: .bgra8Unorm) else { return false }
        for dark in [false, true] {
            r.dark = dark
            for l in Layer.allCases {
                let size = BarFrame.size, at = BarRoom.plate, data = NSMutableData()
                let t = PlateTarget(center: CGPoint(x: at.x / size.width, y: at.y / size.height), radius: BarRoom.radius, dust: l == .dust ? 0.45 : 0, style: style, bloom: bloom)
                guard let art = r.still(t, size: size, scale: 2), let out = CGImageDestinationCreateWithData(data, "public.heic" as CFString, 1, nil) else { return false }
                CGImageDestinationAddImage(out, art, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
                guard CGImageDestinationFinalize(out), data.write(to: folder.appending(path: file(l, dark: dark)), atomically: true) else { return false }
            }
        }
        return true
    }
}
