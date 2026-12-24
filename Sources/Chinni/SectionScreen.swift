import ChinniCore
import SwiftUI

struct SectionScreen: View {
    let model: SectionModel

    var body: some View {
        ZStack {
            switch model.phase {
            case .intro: IntroView(model: model).transition(.phase)
            case .scanning: ScanningView(model: model).transition(.phase)
            case .results:
                Group {
                    if model.section == .home { HomeResults() } else { ResultsView(model: model) }
                }
                .transition(.phase)
            case .cleaning: CleaningView(model: model).transition(.phase)
            case .done: DoneView(model: model).transition(.phase)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.4), value: model.phase)
    }
}

private extension AnyTransition {
    static var phase: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(y: 16)).animation(.easeOut(duration: 0.5).delay(0.22)),
                    removal: .opacity.animation(.easeIn(duration: 0.15)))
    }
}

struct IntroView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                Text(model.section.headline)
                    .font(.display(min(40, geo.size.width * 0.044)))
                    .lineSpacing(1)
                    .fixedSize()
                Text(model.section.intro)
                    .font(.system(size: 14))
                    .lineSpacing(4)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                if let notice = model.notice {
                    Text(notice).font(.system(size: 13, weight: .medium)).padding(.top, 12)
                }
                Button("Tekshirish") { app.scan(model.section) }
                    .buttonStyle(GlazeButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 28)
            }
            .frame(width: max(250, geo.size.width * 0.37), alignment: .leading)
            .padding(.leading, Metrics.gutter)
            .frame(maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// A large figure with its unit set smaller beside it.
struct BigSize: View {
    let bytes: Int64
    var size: CGFloat = 60
    var body: some View {
        let p = Format.parts(bytes)
        HStack(alignment: .firstTextBaseline, spacing: size * 0.12) {
            Text(p.number).font(.display(size).monospacedDigit()).contentTransition(.numericText(value: Double(bytes)))
            Text(p.unit).font(.display(size * 0.46)).foregroundStyle(.secondary)
        }
        .animation(.snappy(duration: 0.3), value: bytes)
        .accessibilityElement(children: .combine)
    }
}

/// Text placed under the plate, which sits in the upper part of the space.
private struct UnderPlate<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) { content }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .padding(.top, geo.size.height * 0.665)
        }
    }
}

struct ScanningView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        UnderPlate {
            BigSize(bytes: model.progress.bytesFound)
            Text(short(model.progress.path))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.top, 4)
                .frame(height: 20)
            Button("Toʻxtatish") { app.cancel(model.section) }
                .buttonStyle(QuietButtonStyle())
                .keyboardShortcut(.cancelAction)
                .padding(.top, 20)
        }
    }
    private func short(_ path: String) -> String {
        path.isEmpty ? "Boshlanmoqda" : path.replacingOccurrences(of: app.workspace.home.path, with: "~")
    }
}

struct CleaningView: View {
    let model: SectionModel
    var body: some View {
        UnderPlate {
            Text("Supurilmoqda").font(.display(34))
            Text("Fayllar Savatga koʻchirilmoqda")
                .font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 8)
        }
    }
}

struct DoneView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app
    @State private var asking = false

    var body: some View {
        let o = model.outcome
        GeometryReader { geo in
            VStack(spacing: 0) {
                Text(o.removed.isEmpty ? "Hech narsa koʻchirilmadi" : "Chinnidek toza").font(.display(38))
                if !o.removed.isEmpty {
                    Text(o.erased ? "\(Format.size(o.bytes)) butunlay oʻchirildi." : "\(Format.size(o.bytes)) Savatga koʻchirildi. Joy Savatdan oʻchirilgach boʻshaydi.")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 10)
                }
                HStack(spacing: 12) {
                    if !o.erased, !o.removed.isEmpty {
                        Button("Joyni hozir boʻshatish") { asking = true }.buttonStyle(GlazeButtonStyle())
                        Button("Savatda qoldirish") { app.finish(model.section) }.buttonStyle(QuietButtonStyle())
                    } else {
                        Button("Tayyor") { app.finish(model.section) }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.top, 24)
                if let notice = model.notice {
                    Text(notice).font(.system(size: 12)).multilineTextAlignment(.center).padding(.top, 14)
                }
                if !o.failures.isEmpty { FailureList(failures: o.failures).padding(.top, 16) }
            }
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
            .padding(.top, geo.size.height * 0.645)
        }
        .confirmationDialog("\(Format.size(o.bytes)) butunlay oʻchirilsinmi?", isPresented: $asking) {
            Button("Butunlay oʻchirish", role: .destructive) { app.eraseTrashed(model.section) }
            Button("Bekor qilish", role: .cancel) {}
        } message: {
            Text("Chinni hozir Savatga koʻchirgan \(o.removed.count) ta narsa qaytarib boʻlmaydigan qilib oʻchiriladi. Savatdagi boshqa fayllaringizga tegilmaydi.")
        }
    }
}

struct FailureList: View {
    let failures: [RemovalFailure]
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(failures.count) tasi joyida qoldi").font(.system(size: 12, weight: .semibold))
            ForEach(failures.prefix(3), id: \.item.id) { f in
                Text("\(f.item.name): \(f.reason)").font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
        }
    }
}
