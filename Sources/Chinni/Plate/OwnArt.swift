import ChinniCore
import MetalKit

/// Keeps the painted ornament of this Mac on the graphics card. The window gets it painted in the background; still pictures wait for it.
@MainActor
final class OwnArt {
    private let device: MTLDevice, queue: MTLCommandQueue
    private(set) var textures: [MTLTexture] = []
    private(set) var ready: Naqsh?
    private(set) var side = 1
    private var starts: [Double] = []
    private var wanted: Naqsh?

    /// Enough for the biggest plate in a window that fills a laptop screen.
    nonisolated private static let windowSide = 1280

    init(device: MTLDevice, queue: MTLCommandQueue) { self.device = device; self.queue = queue }

    func want(_ n: Naqsh, done: @escaping @MainActor () -> Void) {
        guard wanted != n, ready != n else { return }
        wanted = n
        Task {
            let art = await Task.detached(priority: .userInitiated) { NaqshPainter.paint(n, side: Self.windowSide) }.value
            guard wanted == n, ready != n else { return }
            load(art, n)
            done()
        }
    }

    func make(_ n: Naqsh, side: Int) {
        guard ready != n || self.side < side else { return }
        wanted = n
        load(NaqshPainter.paint(n, side: side), n)
    }

    /// The same bloom, moved to midway between two beginnings, so that nothing sits on the edge of being there.
    func settled(_ bloom: Double) -> Double {
        let before = starts.last { $0 <= bloom }, after = starts.first { $0 > bloom }
        return ((before ?? 0) + (after ?? 1.2)) / 2
    }

    private func load(_ art: NaqshArt, _ n: Naqsh) {
        let made = [art.base, art.leaves, art.flowers, art.birth].compactMap { texture($0, art.side) }
        guard made.count == 4, let buffer = queue.makeCommandBuffer(), let e = buffer.makeBlitCommandEncoder() else { return }
        made.forEach(e.generateMipmaps)
        e.endEncoding()
        buffer.commit()
        textures = made
        starts = art.starts
        side = art.side
        ready = n
    }

    private func texture(_ bytes: [UInt8], _ side: Int) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: side, height: side, mipmapped: true)
        d.usage = .shaderRead
        // Intel Macs cannot share textures between the processor and the graphics card.
        d.storageMode = device.hasUnifiedMemory ? .shared : .managed
        let t = device.makeTexture(descriptor: d)
        t?.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: bytes, bytesPerRow: side * 4)
        return t
    }
}
