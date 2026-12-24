#if DEBUG
import AppKit
import ChinniCore
import MetalKit

/// Only in debug builds: icon drawing and a scripted walk for screenshots.
@MainActor enum DebugTools {
    static func runIfAsked() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--icon"), args.count > i + 1 else { return }
        drawIcon(to: URL(filePath: args[i + 1]))
        exit(0)
    }

    /// `CHINNI_WALK=worktrees:scan` stops after that phase. Removal is allowed only inside a sandbox.
    static func drive(_ model: AppModel) async {
        let env = ProcessInfo.processInfo.environment
        guard let walk = env["CHINNI_WALK"]?.split(separator: ":"), let section = walk.first.flatMap({ Section(rawValue: String($0)) }) else { return }
        if let look = env["CHINNI_LOOK"] { NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        PlateRenderer.drawsWhenCovered = true
        let step = walk.count > 1 ? walk[1] : "intro"
        try? await Task.sleep(for: .seconds(0.5))
        model.current = section
        guard step != "intro" else { return }
        model.scan(section)
        guard step != "scan" else { return }
        while model[section].phase == .scanning { try? await Task.sleep(for: .milliseconds(50)) }
        guard step == "clean" || step == "done", env["CHINNI_SANDBOX"] != nil else { return }
        try? await Task.sleep(for: .seconds(1))
        model.clean(section)
    }

    private static func drawIcon(to file: URL) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = PlateRenderer(device: device, format: .bgra8Unorm) else { return }
        r.dark = true
        let side: CGFloat = 1024, body: CGFloat = 824
        guard let art = r.still(PlateTarget(center: CGPoint(x: 0.5, y: 0.487), radius: 345, dust: 0), size: CGSize(width: body, height: body), scale: 2),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        context.cgContext.interpolationQuality = .high
        let rect = CGRect(x: 100, y: 100, width: body, height: body)
        context.cgContext.addPath(CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil))
        context.cgContext.clip()
        context.cgContext.draw(art, in: rect)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }
}
#endif
