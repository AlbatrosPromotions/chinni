import AppKit
import ChinniCore
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The icon of an app, small and ready to be drawn. What macOS gives is up to a thousand points wide and in colours of its own:
/// drawn as it is, all of it is converted again whenever something beside it changes, and everything on the screen waits for that.
struct AppPicture<Other: View>: View {
    let source: PictureSource, size: CGFloat
    /// Tools packed as an app without a picture would all get the same white square of macOS. They get `other` instead.
    var needsOwn = true
    @ViewBuilder let other: () -> Other
    @State private var came = 0

    var body: some View {
        let key = AppPictures.Key(source: source, side: Int(size * 2), needsOwn: needsOwn, look: AppPictures.Look.shared.count, day: DiskHistory.day()), _ = came
        Group {
            switch AppPictures.known[key] {
            case .image(let i): Image(decorative: i, scale: 2).resizable()
            case .nothing: other()
            case nil: Color.clear
            }
        }
        .frame(width: size, height: size)
        .task(id: key) { if await AppPictures.find(key) { came += 1 } }
        .accessibilityHidden(true)
    }
}
extension AppPicture where Other == EmptyView {
    /// An app as macOS shows it, even when that is the white square.
    init(path: String, size: CGFloat) { self.init(source: PictureSource(bundles: [path], symbol: ""), size: size, needsOwn: false, other: { EmptyView() }) }
}

@MainActor private enum AppPictures {
    /// `look` and `day`: icons change with the theme of the Mac and with an update of their app, and the menu bar runs for weeks.
    struct Key: Hashable, Sendable { let source: PictureSource, side: Int, needsOwn: Bool, look: Int, day: Int }
    enum Found: @unchecked Sendable { case image(CGImage), nothing }
    private(set) static var known: [Key: Found] = [:]

    @MainActor @Observable final class Look {
        static let shared = Look()
        private(set) var count = 0
        private init() {
            DistributedNotificationCenter.default().addObserver(forName: .init("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { _ in MainActor.assumeIsolated { Look.shared.count += 1 } }
        }
    }

    /// True when it was not there before.
    static func find(_ k: Key) async -> Bool {
        guard known[k] == nil else { return false }
        let found = await Task.detached(priority: .userInitiated) { make(k) }.value
        if known.count > 500 { known = [:] }
        known[k] = found
        return true
    }

    nonisolated private static func make(_ k: Key) -> Found {
        for path in k.source.bundles where FileManager.default.fileExists(atPath: path) {
            // Safari in Applications is only a link, and a link's icon carries an arrow.
            if let i = draw(NSWorkspace.shared.icon(forFile: URL(filePath: path).resolvingSymlinksInPath().path), k.side), !k.needsOwn || !isBlank(i, k.side) { return .image(i) }
        }
        for id in k.source.ids {
            // Several copies may lie about, some of them old. The one in Applications is the one people see.
            let all = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id).filter { !$0.path.contains("/.Trash/") }
            guard let app = all.first(where: { $0.path.hasPrefix("/Applications/") }) ?? all.first else { continue }
            if let i = draw(NSWorkspace.shared.icon(forFile: app.path), k.side), !isBlank(i, k.side) { return .image(i) }
        }
        return .nothing
    }

    nonisolated private static func draw(_ icon: NSImage, _ side: Int) -> CGImage? {
        guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.interpolationQuality = .high
        let before = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.current = before
        return c.makeImage()
    }

    /// The white square macOS gives to apps without a picture. What Info.plist promises is not enough: some name a file that is not there.
    nonisolated private static func isBlank(_ i: CGImage, _ side: Int) -> Bool {
        guard let blank = draw(NSWorkspace.shared.icon(for: .applicationBundle), side) else { return false }
        return i.dataProvider?.data == blank.dataProvider?.data
    }
}
