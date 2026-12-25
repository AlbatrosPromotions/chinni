import AVFoundation
import ChinniCore
import CoreVideo
import MetalKit
import SwiftUI

/// The plate as something to send to a friend: a picture, or a short film in which it is wiped and blooms.
/// Neither says anything about the Mac or its files.
@MainActor
final class PlateCard {
    static let size = CGSize(width: 540, height: 675), scale: CGFloat = 2
    static let address = "albatrospromotions.github.io/chinni"

    private let renderer: PlateRenderer, words: CGImage, mark: CGImage
    private let style: PlateStyle, bloom: Double

    init?(_ own: OwnPlate, dark: Bool) {
        guard let device = MTLCreateSystemDefaultDevice(), let r = PlateRenderer(device: device, format: .bgra8Unorm),
              let words = Self.draw(CardWords(name: own.naqsh.name.text, line: CardWords.line(own.life)), dark: dark), let mark = Self.draw(CardMark(), dark: dark) else { return nil }
        r.dark = dark
        renderer = r
        self.words = words
        self.mark = mark
        (style, bloom) = (own.style, own.life.bloom)
    }

    private static func draw(_ view: some View, dark: Bool) -> CGImage? {
        let r = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(\.colorScheme, dark ? .dark : .light))
        r.scale = scale
        return r.cgImage
    }

    private func target(dust: Double, sweep: Double) -> PlateTarget {
        PlateTarget(center: CGPoint(x: 0.5, y: 0.43), radius: 200, dust: dust, sweep: sweep, style: style, bloom: bloom)
    }

    // MARK: Picture

    func picture() -> CGImage? {
        guard let f = renderer.frame(target(dust: 0, sweep: 0), .init(), size: Self.size, scale: Self.scale) else { return nil }
        var bytes = f.bytes
        return bytes.withUnsafeMutableBytes { raw -> CGImage? in
            guard let c = Self.context(raw.baseAddress!, f.width, f.height, f.width * 4) else { return nil }
            for i in [mark, words] { c.draw(i, in: CGRect(x: 0, y: 0, width: f.width, height: f.height)) }
            return c.makeImage()
        }
    }
    private static func context(_ data: UnsafeMutableRawPointer, _ width: Int, _ height: Int, _ row: Int) -> CGContext? {
        CGContext(data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    // MARK: Film

    private static let rate = 30, seconds = 7.6

    /// Wiped from the first half second, in bloom by the sixth, then still long enough to be read.
    private func pose(_ t: Double) -> (PlateTarget, PlateRenderer.Pose, words: Double) {
        func ease(_ from: Double, _ to: Double) -> Double { let x = min(1, max(0, (t - from) / (to - from))); return x * x * (3 - 2 * x) }
        let sweep = ease(0.5, 2.7), grown = 1 - pow(1 - min(1, max(0, (t - 2.6) / 3.2)), 2.2), turning = 1 - pow(1 - min(1, t / 5.8), 3)
        let calm = 1 - ease(5.6, 6.8)
        return (target(dust: sweep < 1 ? 0.9 : 0, sweep: sweep < 1 ? sweep : 0),
                .init(gleam: min(1, max(0, (t - 2.5) / 1.6)), grown: grown, tilt: SIMD2(0.075 * sin(t * 1.05), 0.050 * cos(t * 0.85)) * calm, spin: -0.75 * (1 - turning), time: t), ease(4.0, 5.0))
    }

    func film(to url: URL, progress: (Double) -> Void) async throws {
        try? FileManager.default.removeItem(at: url)
        let width = Int(Self.size.width * Self.scale), height = Int(Self.size.height * Self.scale)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_500_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        writer.shouldOptimizeForNetworkUse = true
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        let count = Int(Self.seconds * Double(Self.rate))
        for i in 0..<count {
            do { try Task.checkCancellation() } catch { writer.cancelWriting(); throw error }
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(4)) }
            let (t, pose, loud) = pose(Double(i) / Double(Self.rate))
            var buffer: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer,
                  let f = renderer.frame(t, pose, size: Self.size, scale: Self.scale) else { throw CocoaError(.fileWriteUnknown) }
            CVPixelBufferLockBaseAddress(buffer, [])
            let to = CVPixelBufferGetBaseAddress(buffer)!, row = CVPixelBufferGetBytesPerRow(buffer)
            f.bytes.withUnsafeBytes { from in for y in 0..<height { memcpy(to + y * row, from.baseAddress! + y * width * 4, width * 4) } }
            if let c = Self.context(to, width, height, row) {
                let all = CGRect(x: 0, y: 0, width: width, height: height)
                c.draw(mark, in: all)
                if loud > 0 { c.setAlpha(loud); c.draw(words, in: all) }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            guard adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: CMTimeScale(Self.rate))) else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            progress(Double(i + 1) / Double(count))
            await Task.yield()
        }
        input.markAsFinished()
        await writer.finishWriting()
        if let e = writer.error { throw e }
    }
}

private struct CardMark: View {
    var body: some View {
        Text("Çinni").display(23, isName: true).padding(.top, 30).frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct CardWords: View {
    let name: String, line: String
    static func line(_ life: PlateLife) -> String {
        let n = PlateText.days(life)
        return n > 0 && life.isFresh ? tr("Macʼimning öz lagani. \(n) toza kun.") : tr("Macʼimning öz lagani")
    }
    var body: some View {
        VStack(spacing: 0) {
            Text(name).display(40).lineLimit(1).minimumScaleFactor(0.6)
            Text(line).font(.ui(16)).foregroundStyle(.secondary).padding(.top, 7)
            Text(PlateCard.address).font(.ui(13, .medium)).foregroundStyle(.secondary).padding(.top, 25)
        }
        .padding(.horizontal, 30)
        .padding(.bottom, 32)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}
