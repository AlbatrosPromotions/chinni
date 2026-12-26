import ChinniCore
import SwiftUI

/// The first thing a new person sees: what Cubeam does, what it never does, and one button. Shown until it is answered once.
struct WelcomeView: View {
    /// Set by `LanguageChoice` where the app has never been opened before.
    nonisolated static let due = "welcome.due"
    @Environment(AppModel.self) private var app
    @AppStorage(AccessNote.asked) private var hasAsked = false

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                LanguagePicker()
                Spacer(minLength: 16)
                Headline(text: tr("Macʼingizda ortiqça\nnarsa qolmasin"), size: min(46, geo.size.width * 0.041))
                VStack(alignment: .leading, spacing: 20) {
                    promise("magnifyingglass", tr("Joy olgan narsani topadi"), tr("Katta video, bir xil fayl, eski qoldiq"))
                    promise("hand.raised", tr("Avval sizdan söraydi"), tr("Fayllar oldin Savatga köçadi"))
                    promise("lock", tr("Fayllaringiz Macʼda qoladi"), tr("Heç qayerga yuborilmaydi"))
                    access
                }
                .padding(.top, 28)
                HStack(spacing: 12) {
                    Button(tr("Birinçi tekşiruv")) { app.leaveWelcome(looking: true) }.buttonStyle(CubeButtonStyle()).keyboardShortcut(.defaultAction)
                    Button(tr("Keyinroq")) { app.leaveWelcome() }.buttonStyle(CubeSideStyle()).keyboardShortcut(.cancelAction)
                }
                .padding(.top, 32)
                Spacer(minLength: 16)
            }
            .frame(width: max(400, geo.size.width * 0.41), alignment: .leading)
            .padding(.leading, geo.size.width * 0.06)
            .padding(.top, 54)
            .padding(.bottom, 40)
            .frame(maxHeight: .infinity, alignment: .leading)
        }
        .foregroundStyle(CubeInk.strong)
        .environment(\.isByTheCube, true)
        // Whoever comes back from the settings sees the tick, where macOS allows that without a restart.
        .task(id: hasAsked) {
            while hasAsked, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                app.lookAtAccess()
            }
        }
    }

    /// Nobody is asked for what cannot be known or is already there.
    @ViewBuilder private var access: some View {
        if app.asksForAccess {
            HStack(spacing: 12) {
                promise("key", tr("Töliq disk ruxsati"), tr("macOS kamroq söraydi"), isOn: false)
                Button(tr("Ruxsat beriş")) { AccessNote.openSettings() }.buttonStyle(CubeSideStyle())
            }
            .help(tr("Berilsa, macOS har papka uçun alohida söramaydi. Bermasangiz ham işlayveradi."))
        } else if app.fullAccess, hasAsked {
            promise("key", tr("Töliq disk ruxsati"), tr("Berilgan"))
        }
    }

    private func promise(_ symbol: String, _ title: String, _ text: String, isOn: Bool = true) -> some View {
        HStack(spacing: 14) {
            SettingTile(symbol: symbol, isOn: isOn, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ui(.lead, .semibold))
                Text(text).font(.ui(.body)).foregroundStyle(.soft)
            }
            .lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// All three names at once, each in its own language: here nobody may be made to look for them.
private struct LanguagePicker: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        Capsules(items: Language.allCases, chosen: app.language, title: \.name) { app.speak($0) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tr("Til"))
    }
}
