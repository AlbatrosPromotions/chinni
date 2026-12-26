import MetalKit
import SwiftUI

struct PlateView: NSViewRepresentable {
    var target: PlateTarget
    var pointer: CGPoint?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    final class Coordinator {
        var renderer: PlateRenderer?
        var observer: (any NSObjectProtocol)?
        deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    /// Made once, because the plate goes away whenever the cube is on screen.
    private static let device = MTLCreateSystemDefaultDevice()
    private static let made = device.flatMap { PlateRenderer(device: $0, format: .bgra8Unorm) }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: Self.device)
        view.colorPixelFormat = .bgra8Unorm
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.preferredFramesPerSecond = 60
        if let renderer = Self.made {
            renderer.view = view
            view.delegate = renderer
            context.coordinator.renderer = renderer
            // Nothing is drawn while the window is hidden.
            context.coordinator.observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main) { [weak view, weak renderer] _ in
                    MainActor.assumeIsolated {
                        guard let view else { return }
                        if view.window?.occlusionState.contains(.visible) == true { renderer?.wake() } else if !PlateRenderer.drawsWhenCovered { view.isPaused = true }
                    }
                }
        }
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        guard let r = context.coordinator.renderer else { return }
        r.reduceMotion = reduceMotion
        r.dark = scheme == .dark
        r.aim(target)
        r.pointer(pointer)
    }
}
