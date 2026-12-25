import ChinniCore
import SwiftUI

/// Everything that can be set, in one window (⌘,). The same switches stand where they are needed too, such as the bell of the worktrees.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Form {
            General()
            MenuBar()
            Notices()
            Access()
            Keys()
            Version()
        }
        .formStyle(.grouped)
        .font(.ui(.body))
        .toggleStyle(.switch)
        .tint(Palette.mark(scheme))
        .scrollContentBackground(.hidden)
        .frame(width: 540, height: 640)
        .containerBackground(.dialog, for: .window)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .navigationTitle(tr("Sozlamalar"))
        // Everything is worded anew.
        .id(app.language)
        .environment(\.locale, app.language.locale)
    }
}

/// A name with what it means under it.
private struct Named: View {
    let title: String
    var note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
            if let note { Text(note).font(.ui(.note)).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

private struct Heading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.ui(.body, .semibold)) }
}

private struct General: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        SwiftUI.Section {
            Picker(tr("Til"), selection: Binding(get: { app.language }, set: { app.speak($0) })) {
                ForEach(Language.allCases) { Text($0.name).tag($0) }
            }
            Toggle(isOn: Binding(get: { app.showsDeveloper }, set: { app.showDeveloper($0) })) {
                Named(title: tr("Dasturçilar uçun bölimlar"), note: tr("AI agentlar, Dasturçi axlati va Muzlatgiç. Dastur yozmasangiz, kerak emas."))
            }
        }
    }
}

private struct MenuBar: View {
    @AppStorage("bar.wanted") private var isWanted = true
    @AppStorage("bar.login") private var startsAtLogin = false
    @AppStorage("bar.beside") private var beside = BarModel.Beside.space.rawValue
    @State private var isRefused = false
    var body: some View {
        SwiftUI.Section {
            Toggle(isOn: Binding(get: { isWanted }, set: { BarControl.set($0) })) {
                Named(title: tr("Menyu qatorida tursin"), note: tr("Ekran tepasidagi kiçik lagan: disk, xotira, protsessor va batareya holati."))
            }
            if isWanted {
                Toggle(isOn: Binding(get: { startsAtLogin }, set: { on in Task { isRefused = await !BarControl.setLoginHere(on) } })) {
                    Named(title: tr("Mac yonganda özi çiqsin"), note: isRefused ? tr("macOS ruxsat bermadi. Tizim sozlamalarida Kiriş obyektlariga qarang.") : nil)
                }
                Picker(tr("Lagan yonida turadigan son"), selection: Binding(get: { beside }, set: { beside = $0; BarControl.tellChanged() })) {
                    ForEach(BarModel.Beside.allCases, id: \.rawValue) { Text(BarText.title($0)).tag($0.rawValue) }
                }
            }
        } header: { Heading(tr("Menyu qatori")) } footer: {
            if isWanted { Text(tr("Kataklarni tanlaş va joyini almaştiriş panelning öz sozlamalarida.")).font(.ui(.note)).foregroundStyle(.soft).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
}

private struct Notices: View {
    @Environment(AppModel.self) private var app
    @Environment(Watch.self) private var watch
    @AppStorage(DiaryWork.off) private var isOff = false
    var body: some View {
        SwiftUI.Section {
            Toggle(isOn: Binding(get: { watch.warns }, set: { watch.set($0, .filling) })) {
                Named(title: tr("Disk tölişidan oldin ogohlantirsin"), note: tr("Ikki hafta qolganda bitta xabar keladi: neça kun qolgani va kim eng köp joy olayotgani. Haftasiga köpi bilan bir marta."))
            }
            if app.showsDeveloper {
                Toggle(isOn: Binding(get: { watch.isOn }, set: { watch.set($0) })) {
                    Named(title: tr("Loyiha nusxalari yiğilsa, ogohlantirsin"), note: tr("Çinni yopiq bölsa ham kuniga bir marta qaraydi. Disk töla boşlasa, haftasiga köpi bilan bitta xabar keladi. Özi heç narsa öçirmaydi."))
                }
            }
            if let trouble = watch.trouble {
                LabeledContent { if watch.problem != .place { Button(tr("Sozlamani oçiş")) { watch.openSettings() } } } label: { Text(trouble).font(.ui(.note)).foregroundStyle(Warn()) }
            }
            Toggle(isOn: Binding(get: { !isOff }, set: { isOff = !$0 })) {
                Named(title: tr("Disk tarixini yozib borsin"), note: tr("Kuniga bir marta diskni jimgina ölçaydi. Yozuv faqat şu Macʼda turadi, içida papka nomlari va hajmlari bor."))
            }
        } header: { Heading(tr("Ogohlantiriş")) }
    }
}

private struct Access: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        // Where macOS does not say, there is nothing to show.
        if app.fullAccess || app.asksForAccess {
            SwiftUI.Section {
                LabeledContent {
                    if app.fullAccess { Label(tr("Berilgan"), systemImage: "checkmark").foregroundStyle(.soft) } else { Button(tr("Ruxsat beriş")) { AccessNote.openSettings() } }
                } label: {
                    Named(title: tr("Töliq disk ruxsati"), note: app.fullAccess ? nil : tr("Berilsa, macOS har papka uçun alohida söramaydi. Bermasangiz ham işlayveradi."))
                }
            } header: { Heading(tr("Ruxsat")) }
        }
    }
}

private struct Keys: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var parting: AIProvider?
    var body: some View {
        SwiftUI.Section {
            ForEach(app.assistant.connected) { p in
                LabeledContent { Button(tr("Kalitni öçiriş…")) { parting = p } } label: { Named(title: p.name, note: tr("Kalit şu Macʼning Keychainʼida")) }
            }
            LabeledContent {
                Button(tr("Kalit qöşiş…")) {
                    app.current = .assistant
                    app.assistant.addKey()
                    openWindow(id: "main")
                }
            } label: {
                Named(title: app.assistant.connected.isEmpty ? tr("Kalit ulanmagan") : tr("Yana bitta kalit"),
                      note: app.assistant.connected.isEmpty ? tr("Yordamçi öz Claude, OpenAI yoki Gemini kalitingiz bilan işlaydi. Kalitsiz ham Çinni töliq işlaydi.") : nil)
            }
        } header: { Heading(tr("Yordamçi")) }
        .modifier(PartingKey(provider: $parting))
    }
}

private struct Version: View {
    @Environment(AppModel.self) private var app
    @Environment(Updates.self) private var updates
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        SwiftUI.Section {
            LabeledContent {
                Button(tr("Yangi versiyani tekşiriş…")) {
                    openWindow(id: "main")
                    updates.check()
                }
                .disabled(!updates.canCheck || app.working > 0)
            } label: { Text(verbatim: "Çinni \(Updates.current)") }
        }
    }
}

/// The way in from the main window, for whoever does not know ⌘, or the menu.
struct SettingsButton: View {
    @State private var hovering = false
    var body: some View {
        SettingsLink {
            Image(systemName: "gearshape")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                .frame(width: 26, height: 22)
                .background(.primary.opacity(hovering ? 0.09 : 0.05), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(tr("Sozlamalar"))
        .accessibilityLabel(tr("Sozlamalar"))
    }
}
