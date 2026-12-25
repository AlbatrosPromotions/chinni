import AVFoundation
import ChinniCore
import SwiftUI
import UniformTypeIdentifiers

/// Shows exactly what a friend will get, and sends it.
struct ShareSheet: View {
    let own: OwnPlate
    enum Kind: CaseIterable { case picture, film }
    @Environment(\.colorScheme) private var scheme
    @State private var kind = Kind.picture
    @State private var card: PlateCard?
    @State private var picture: CGImage?
    @State private var files: [Kind: URL] = [:]
    @State private var progress = 0.0
    @State private var failed = false
    @State private var copied = false
    @State private var anchor = Anchor()

    private static let width: CGFloat = 248

    var body: some View {
        let ready = files[kind]
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let picture { Image(decorative: picture, scale: 2).resizable().scaledToFill() } else { Color.primary.opacity(0.05) }
                if kind == .film {
                    if let ready { Film(url: ready).transition(.opacity) } else if !failed {
                        FilmProgress(share: progress).transition(.opacity)
                    }
                }
            }
            .frame(width: Self.width, height: Self.width * PlateCard.size.height / PlateCard.size.width)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 1) }
            // Straight into a chat window.
            .onDrag { ready.flatMap(NSItemProvider.init(contentsOf:)) ?? NSItemProvider() }
            .animation(.easeOut(duration: 0.25), value: ready)

            Picker("", selection: $kind) {
                Text(tr("Rasm")).tag(Kind.picture)
                Text(tr("Qisqa video")).tag(Kind.film)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: Self.width)
            .padding(.top, 12)

            HStack(spacing: 6) {
                SmallButton(title: tr("Yuboriş…"), isStrong: true) { if let ready { anchor.send(ready) } }.background(AnchorView(anchor: anchor))
                SmallButton(title: tr("Saqlaş…")) { if let ready { save(ready) } }
                SmallButton(title: copied ? tr("Olindi") : tr("Nusxa oliş")) { if let ready { copy(ready) } }
                Spacer(minLength: 0)
            }
            .disabled(ready == nil)
            .opacity(ready == nil ? 0.45 : 1)
            .padding(.top, 12)

            Text(failed ? tr("Video çiqmadi. Rasmni yuborib köring.") : tr("Içida faqat lagan va uning nomi bor, Macʼingiz va fayllaringiz haqida heç narsa yöq."))
                .font(.ui(11)).lineSpacing(1.5).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .frame(width: Self.width, alignment: .leading)
                .padding(.top, 11)
        }
        .padding(16)
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.environment["CHINNI_WALK"] == "home:film" { kind = .film }
            #endif
            await makePicture()
        }
        .task(id: kind) { copied = false; if kind == .film { await makeFilm() } }
    }

    private func file(_ name: String) -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ChinniLagan")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: name)
    }

    private func makePicture() async {
        // Lets the popover open first.
        try? await Task.sleep(for: .milliseconds(120))
        guard card == nil, let made = PlateCard(own, dark: scheme == .dark), let image = made.picture() else { return }
        card = made
        picture = image
        let to = file("Chinni-lagan.png")
        guard let out = CGImageDestinationCreateWithURL(to as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(out, image, nil)
        if CGImageDestinationFinalize(out) { files[.picture] = to }
    }

    private func makeFilm() async {
        while card == nil, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
        guard files[.film] == nil, let card else { return }
        failed = false
        progress = 0
        let to = file("Chinni-lagan.mp4")
        do {
            try await card.film(to: to) { progress = $0 }
            files[.film] = to
        } catch is CancellationError {
        } catch { failed = true }
    }

    private func save(_ from: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = ["Çinni", own.naqsh.name.text].joined(separator: ", ") + "." + from.pathExtension
        panel.allowedContentTypes = [kind == .picture ? .png : .mpeg4Movie]
        guard panel.runModal() == .OK, let to = panel.url else { return }
        // The panel has already asked about a file of the same name.
        do {
            if FileManager.default.fileExists(atPath: to.path) { _ = try FileManager.default.replaceItemAt(to, withItemAt: copyOf(from)) } else { try FileManager.default.copyItem(at: from, to: to) }
        } catch { NSAlert(error: error).runModal() }
    }
    private func copyOf(_ from: URL) throws -> URL {
        let to = file(UUID().uuidString + "." + from.pathExtension)
        try FileManager.default.copyItem(at: from, to: to)
        return to
    }

    private func copy(_ from: URL) {
        let board = NSPasteboard.general
        board.clearContents()
        // A chat takes the picture itself, Finder takes the file.
        if kind == .picture, let picture { board.writeObjects([NSImage(cgImage: picture, size: PlateCard.size)]) } else { board.writeObjects([from as NSURL]) }
        copied = true
    }
}

/// Where macOS shows its list of apps to send with.
@MainActor private final class Anchor {
    weak var view: NSView?
    func send(_ url: URL) {
        guard let view else { return }
        NSSharingServicePicker(items: [url]).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }
}
private struct AnchorView: NSViewRepresentable {
    let anchor: Anchor
    func makeNSView(context: Context) -> NSView { let v = NSView(); anchor.view = v; return v }
    func updateNSView(_ view: NSView, context: Context) { anchor.view = view }
}

private struct FilmProgress: View {
    let share: Double
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Circle().stroke(.primary.opacity(0.12), lineWidth: 3)
                .overlay { Circle().trim(from: 0, to: share).stroke(.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)) }
                .frame(width: 38, height: 38)
        }
        .accessibilityLabel(tr("Video tayyorlanmoqda"))
        .accessibilityValue("\(Int(share * 100))%")
    }
}

/// Plays without sound or controls, over and over.
private struct Film: NSViewRepresentable {
    let url: URL
    final class Screen: NSView {
        let player = AVQueuePlayer()
        var loop: AVPlayerLooper?
        override func makeBackingLayer() -> CALayer { let l = AVPlayerLayer(player: player); l.videoGravity = .resizeAspectFill; return l }
    }
    func makeNSView(context: Context) -> Screen {
        let v = Screen()
        v.wantsLayer = true
        v.loop = AVPlayerLooper(player: v.player, templateItem: AVPlayerItem(url: url))
        v.player.isMuted = true
        v.player.play()
        return v
    }
    func updateNSView(_ view: Screen, context: Context) {}
    static func dismantleNSView(_ view: Screen, coordinator: ()) { view.player.pause(); view.loop?.disableLooping() }
}
