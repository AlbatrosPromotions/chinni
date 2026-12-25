import ChinniCore
import SwiftUI

/// The first thing a new person sees: what Çinni does, what it never does, and one button. Shown until it is answered once.
struct WelcomeView: View {
    /// Set by `LanguageChoice` where the app has never been opened before.
    static let due = "welcome.due"
    @Environment(AppModel.self) private var app
    @AppStorage(AccessNote.asked) private var hasAsked = false

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                LanguagePicker()
                Spacer(minLength: 16)
                Headline(text: tr("Macʼingiz\nçinnidek toza bölsin"), size: min(46, geo.size.width * 0.041))
                VStack(alignment: .leading, spacing: 18) {
                    promise("magnifyingglass", tr("Joy olgan narsani topadi"), tr("Vaqtinça fayllar, katta videolar, bir xil fayllar, öçirilgan ilovalar qoldiği."))
                    promise("checkmark.circle", tr("Avval sizdan söraydi"), tr("Siz tasdiqlamagunça heç narsa öçmaydi. Fayllar avval Savatga köçadi."))
                    promise("lock", tr("Fayllaringiz Macʼda qoladi"), tr("Tekşiruv şu Macʼning özida bajariladi, fayllar heç qayerga yuborilmaydi."))
                    access
                }
                .padding(.top, 28)
                HStack(spacing: 12) {
                    Button(tr("Birinçi tekşiruv")) { app.leaveWelcome(looking: true) }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
                    Button(tr("Keyinroq")) { app.leaveWelcome() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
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
            VStack(alignment: .leading, spacing: 6) {
                promise("key", tr("Bitta ruxsat kerak bölişi mumkin"), tr("Töliq disk ruxsati berilsa, macOS har papka uçun alohida söramaydi. Bermasangiz ham işlayveradi."))
                Button(tr("Ruxsat beriş")) { AccessNote.openSettings() }.buttonStyle(.words).font(.ui(.body)).padding(.leading, 42)
            }
        } else if app.fullAccess, hasAsked {
            promise("checkmark", tr("Ruxsat berildi"), tr("Endi macOS papkalar haqida söramaydi."))
        }
    }

    private func promise(_ symbol: String, _ title: String, _ text: String) -> some View { Promise(symbol: symbol, title: title, text: text) }

    private struct Promise: View {
        let symbol: String, title: String, text: String
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.mark(scheme)).frame(width: 26, height: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.ui(.lead, .semibold))
                    Text(text).font(.ui(.body)).lineSpacing(2).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
        }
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
