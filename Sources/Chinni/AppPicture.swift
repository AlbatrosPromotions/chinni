import AppKit
import SwiftUI

/// The icon of an app, small and ready to be drawn. What macOS gives is up to a thousand points wide and in colours of its own:
/// drawn as it is, all of it is converted again whenever something beside it changes, and everything on the screen waits for that.
struct AppPicture<Other: View>: View {
    let path: String, size: CGFloat
    /// Tools packed as an app without a picture would all get the same white square of macOS. They get `other` instead.
    var needsOwn = false
    @ViewBuilder let other: () -> Other
    @State private var came = 0

    var body: some View {
        let key = AppPictures.Key(path: path, side: Int(size * 2), needsOwn: needsOwn), _ = came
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
    init(path: String, size: CGFloat) { self.init(path: path, size: size, other: { EmptyView() }) }
}

@MainActor private enum AppPictures {
    struct Key: Hashable, Sendable { let path: String, side: Int, needsOwn: Bool }
    enum Found: @unchecked Sendable { case image(CGImage), nothing }
    private(set) static var known: [Key: Found] = [:]

    /// True when it was not there before.
    static func find(_ k: Key) async -> Bool {
        guard known[k] == nil else { return false }
        let found = await Task.detached(priority: .userInitiated) { make(k) }.value
        if known.count > 500 { known = [:] }
        known[k] = found
        return true
    }

    nonisolated private static func make(_ k: Key) -> Found {
        if k.needsOwn {
            let info = CFBundleCopyInfoDictionaryInDirectory(URL(filePath: k.path) as CFURL) as? [String: Any]
            guard info?["CFBundleIconFile"] != nil || info?["CFBundleIconName"] != nil || info?["CFBundleIcons"] != nil else { return .nothing }
        }
        guard let c = CGContext(data: nil, width: k.side, height: k.side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return .nothing }
        c.interpolationQuality = .high
        let before = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        // Safari in Applications is only a link, and a link's icon carries an arrow.
        NSWorkspace.shared.icon(forFile: URL(filePath: k.path).resolvingSymlinksInPath().path).draw(in: NSRect(x: 0, y: 0, width: k.side, height: k.side))
        NSGraphicsContext.current = before
        return c.makeImage().map(Found.image) ?? .nothing
    }
}
