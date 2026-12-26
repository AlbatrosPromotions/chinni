import ChinniCore
import SwiftUI

/// Everything that can be set, in one window (⌘,). A picture shows what a setting does and a blue square that it is on; the words are only names.
/// The longer explanation is under the pointer, and beside the same switches elsewhere in the app.
struct SettingsView: View {
    enum Room: String, CaseIterable { case general, bar, notices, assistant }
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @State private var room = Room.first

    var body: some View {
        TabView(selection: $room) {
            Tab(tr("Asosiy"), systemImage: "gearshape", value: Room.general) { page { General() } }
            Tab(tr("Menyu qatori"), systemImage: "menubar.rectangle", value: Room.bar) { page { MenuBar() } }
            Tab(tr("Ogohlantiriş"), systemImage: "bell", value: Room.notices) { page { Notices() } }
            Tab(tr("Yordamçi"), systemImage: Section.assistant.symbol, value: Room.assistant) { page { Keys() } }
        }
        .font(.ui(.body))
        .toggleStyle(.switch)
        .tint(Palette.mark(scheme))
        .containerBackground(Ground(light: 0.957, dark: 0.088), for: .window)
        .navigationTitle(tr("Sozlamalar"))
        // Everything is worded anew.
        .id(app.language)
        .environment(\.locale, app.language.locale)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 14, content: content)
            .padding(20)
            .frame(width: 520)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension SettingsView.Room {
    fileprivate static var first: Self {
        #if DEBUG
        ProcessInfo.processInfo.environment["CHINNI_SETTINGS"].flatMap(Self.init) ?? .general
        #else
        .general
        #endif
    }
}

// MARK: Parts

/// Blue while the setting is on.
struct SettingTile: View {
    let symbol: String
    var isOn = true
    var size: CGFloat = 30
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.47, weight: .medium))
            .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.soft))
            .frame(width: size, height: size)
            .background(isOn ? AnyShapeStyle(Palette.glaze.gradient) : AnyShapeStyle(.primary.opacity(0.08)), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .animation(.easeOut(duration: 0.2), value: isOn)
            .accessibilityHidden(true)
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider().padding(.leading, 56) }
                    row
                }
            }
        }
        .modifier(Panel())
    }
}

private struct Row<End: View>: View {
    let symbol: String, title: String
    var isOn = true
    /// The whole explanation, for whoever waits over the row.
    var help = ""
    @ViewBuilder let end: End
    var body: some View {
        HStack(spacing: 12) {
            SettingTile(symbol: symbol, isOn: isOn)
            Text(title).font(.ui(.body, .medium)).lineLimit(1)
            Spacer(minLength: 8)
            end
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
        .contentShape(Rectangle())
        .help(help)
    }
}

private struct SwitchRow: View {
    let symbol: String, title: String
    @Binding var isOn: Bool
    var help = ""
    var body: some View {
        Row(symbol: symbol, title: title, isOn: isOn, help: help) { Toggle(title, isOn: $isOn).labelsHidden().accessibilityHint(help) }
    }
}

private struct Given: View {
    let text: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.mark(scheme))
            Text(text)
        }
        .font(.ui(.body, .medium))
    }
}

/// The desktop that a picture of a setting stands on.
private struct Scene<Content: View>: View {
    var height: CGFloat = 132
    @ViewBuilder let content: Content
    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(.sRGB, red: 0.36, green: 0.54, blue: 0.84), Color(.sRGB, red: 0.68, green: 0.80, blue: 0.95)], startPoint: .topLeading, endPoint: .bottomTrailing)
            content
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        // Always the same daylight, whatever the look of the app.
        .environment(\.colorScheme, .light)
        .accessibilityHidden(true)
    }
}

// MARK: The four pages

private struct General: View {
    @Environment(AppModel.self) private var app
    @Environment(Updates.self) private var updates
    @Environment(\.openWindow) private var openWindow
    @Environment(\.colorScheme) private var scheme
    @AppStorage(DiaryWork.off) private var isOff = false
    @State private var music = Music.shared
    var body: some View {
        Card {
            LookPicker(chosen: app.look) { app.wear($0) }.padding(12)
            Row(symbol: "globe", title: tr("Til")) { Capsules(items: Language.allCases, chosen: app.language, title: \.name) { app.speak($0) } }
            Row(symbol: music.isOn ? "speaker.wave.2" : "speaker.slash", title: tr("Musiqa"), isOn: music.isOn, help: tr("Faqat Cubeam oldinda turganda çalinadi. Boşqa ilovada ovoz bölsa, kutib turadi.")) {
                Slider(value: $music.level, in: 0.2...1).controlSize(.small).frame(width: 130).disabled(!music.isOn).accessibilityLabel(tr("Musiqa balandligi"))
                Toggle(tr("Musiqa"), isOn: $music.isOn).labelsHidden()
            }
            if music.isOn, music.isWaiting { Text(tr("Boşqa ilovada ovoz bor, musiqa kutib turibdi")).font(.ui(.note)).foregroundStyle(.soft).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 56).padding(.vertical, 12) }
        }
        Card {
            VStack(spacing: 0) {
                SwitchRow(symbol: "chevron.left.forwardslash.chevron.right", title: tr("Dasturçilar uçun bölimlar"), isOn: Binding(get: { app.showsDeveloper }, set: { app.showDeveloper($0) }),
                          help: tr("AI agentlar, Dasturçi axlati va Muzlatgiç. Dastur yozmasangiz, kerak emas."))
                HStack(spacing: 8) {
                    ForEach([Section.agents, .developer, .freezer], id: \.self) { s in
                        Label(s.title, systemImage: s.symbol).font(.ui(.note, .medium)).lineLimit(1).fixedSize()
                            .padding(.horizontal, 10).frame(height: 26)
                            .background(.primary.opacity(0.055), in: Capsule())
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 56).padding(.bottom, 14)
                .opacity(app.showsDeveloper ? 1 : 0.4)
            }
            Row(symbol: Section.history.symbol, title: tr("Disk tarixi"), isOn: !isOff,
                help: tr("Kuniga bir marta diskni jimgina ölçaydi. Yozuv faqat şu Macʼda turadi, içida papka nomlari va hajmlari bor.")) {
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach([8, 5, 12, 7, 16, 10, 22], id: \.self) { Capsule().fill(isOff ? AnyShapeStyle(.primary.opacity(0.15)) : AnyShapeStyle(Palette.mark(scheme).opacity(0.75))).frame(width: 5, height: $0) }
                }
                .padding(.trailing, 10)
                .accessibilityHidden(true)
                Toggle(tr("Disk tarixi"), isOn: Binding(get: { !isOff }, set: { isOff = !$0 })).labelsHidden()
            }
        }
        Card {
            // Where macOS does not say, there is nothing to show.
            if app.fullAccess || app.asksForAccess {
                Row(symbol: "key", title: tr("Töliq disk ruxsati"), isOn: app.fullAccess, help: tr("Berilsa, macOS har papka uçun alohida söramaydi. Bermasangiz ham işlayveradi.")) {
                    if app.fullAccess { Given(text: tr("Berilgan")) } else { Button(tr("Ruxsat beriş")) { AccessNote.openSettings() } }
                }
            }
            Row(symbol: "arrow.down.circle", title: "Cubeam \(Updates.current)", help: tr("Yangi versiyani tekşiriş…")) {
                Button(tr("Yangilaniş bormi?")) {
                    openWindow(id: "main")
                    updates.check()
                }
                .disabled(!updates.canCheck || app.working > 0)
            }
        }
    }
}

private struct MenuBar: View {
    @Environment(AppModel.self) private var app
    // Not `@AppStorage`: the panel is another program, and what it writes there goes unnoticed.
    @State private var isWanted = BarStore().wanted
    @State private var startsAtLogin = BarStore().startsAtLogin
    @State private var beside = BarStore().beside
    @State private var isRefused = false
    private func look() {
        let store = BarStore()
        (isWanted, startsAtLogin, beside) = (store.wanted, store.startsAtLogin, store.beside)
    }

    var body: some View {
        Scene { desk }
        Card {
            SwitchRow(symbol: "menubar.rectangle", title: tr("Menyu qatorida tursin"), isOn: Binding(get: { isWanted }, set: { BarControl.set($0); look() }),
                      help: tr("Ekran tepasidagi kiçik kub: disk, xotira, protsessor va batareya holati."))
            if isWanted {
                BesidePicker(chosen: beside, free: app.disk?.free) { BarStore().beside = $0; look(); BarControl.tellChanged() }.padding(14)
                SwitchRow(symbol: "power", title: tr("Mac yonganda özi çiqsin"), isOn: Binding(get: { startsAtLogin }, set: { on in
                    startsAtLogin = on
                    Task { isRefused = await !BarControl.setLoginHere(on); look() }
                }))
                if isRefused { Text(tr("macOS ruxsat bermadi. Tizim sozlamalarida Kiriş obyektlariga qarang.")).font(.ui(.note)).foregroundStyle(Warn()).padding(14) }
            }
        }
        .animation(.snappy(duration: 0.25), value: isWanted)
        .onAppear(perform: look)
        .onReceive(DistributedNotificationCenter.default().publisher(for: BarControl.changed).receive(on: DispatchQueue.main)) { _ in look() }
    }

    /// The right end of the menu bar, with the icon as it will look there and the panel it opens.
    private var desk: some View {
        VStack(alignment: .trailing, spacing: 7) {
            HStack(spacing: 12) {
                Spacer()
                if isWanted {
                    BesidePicker.sample(beside, free: app.disk?.free)
                        .padding(.horizontal, 8).frame(height: 22)
                        .background(.white.opacity(0.32), in: Capsule())
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
                Text(verbatim: "14:20").monospacedDigit()
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(.black.opacity(0.22))
            if isWanted {
                // The panel in small: the sentence, the cube, the button.
                VStack(spacing: 7) {
                    Capsule().fill(CubeInk.strong.opacity(0.75)).frame(width: 58, height: 5)
                    Image(nsImage: BarGlyph.image(isApart: true)).resizable().frame(width: 40, height: 40).foregroundStyle(Color(hex: 0x1c4fd6))
                    Capsule().fill(Color(hex: 0x1c4fd6)).frame(width: 44, height: 11)
                }
                .frame(width: 104, height: 92)
                .background(LinearGradient(colors: [Color(hex: 0xdfe8fb), Color(hex: 0xa9bfec)], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .environment(\.colorScheme, .light)
                .padding(.trailing, 92)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.3), value: isWanted)
        .animation(.snappy(duration: 0.3), value: beside)
    }
}

/// What stands beside the icon, chosen from pictures of it.
struct BesidePicker: View {
    let chosen: BarModel.Beside
    var free: Int64?
    /// Two by two there, and within reach of its arrow keys.
    var isInPanel = false
    let choose: @MainActor (BarModel.Beside) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: isInPanel ? 2 : 4), spacing: 8) {
            ForEach(BarModel.Beside.allCases, id: \.self) { b in One(beside: b, free: free, isOn: b == chosen, isInPanel: isInPanel) { choose(b) } }
        }
    }

    /// As in the menu bar. Only the free space is known here, the other two are examples.
    static func sample(_ b: BarModel.Beside, free: Int64?) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: BarGlyph.image())
            switch b {
            case .space: Text(Format.size(free ?? 55_000_000_000))
            case .load: Text(BarText.percent(0.12))
            case .heat: Text(BarText.degrees(48))
            case .none: EmptyView()
            }
        }
        .font(.system(size: 13, weight: .medium).monospacedDigit())
        .lineLimit(1).fixedSize()
    }

    private struct One: View {
        let beside: BarModel.Beside, free: Int64?, isOn: Bool, isInPanel: Bool
        let action: @MainActor () -> Void
        @Environment(\.colorScheme) private var scheme
        @State private var hovering = false
        var body: some View {
            Button(action: action) {
                VStack(spacing: 5) {
                    BesidePicker.sample(beside, free: free).frame(height: 20)
                    Text(BarText.short(beside)).font(.ui(.small, isOn ? .semibold : .regular)).foregroundStyle(isOn ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft)).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 62)
                .background(isInPanel ? AnyShapeStyle(isOn || hovering ? BarInk.lit : BarInk.cell) : isOn ? AnyShapeStyle(Palette.mark(scheme).opacity(0.10)) : AnyShapeStyle(.primary.opacity(hovering ? 0.07 : 0.04)), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay { if isOn { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Palette.mark(scheme), lineWidth: 2) } }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .modifier(Reachable(id: isInPanel ? "beside-" + beside.rawValue : nil, action: action))
            .onHover { hovering = $0 }
            .accessibilityElement()
            .accessibilityLabel(BarText.title(beside))
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        }
    }
}

private struct Reachable: ViewModifier {
    let id: String?
    let action: @MainActor () -> Void
    func body(content: Content) -> some View {
        // The arrow keys' mark goes around the picture: on its edge it would look like the chosen one.
        if let id { content.place(id, corner: 14, run: action) } else { content }
    }
}

private struct Notices: View {
    @Environment(AppModel.self) private var app
    @Environment(Watch.self) private var watch

    var body: some View {
        // Both notices as they will look; one that is off is only a shadow of itself.
        Scene(height: app.showsDeveloper ? 164 : 100) {
            VStack(spacing: 8) {
                banner(.filling, isOn: watch.warns)
                if app.showsDeveloper { banner(.piles, isOn: watch.isOn) }
            }
            .frame(maxHeight: .infinity)
        }
        Card {
            SwitchRow(symbol: "internaldrive", title: tr("Disk tölişidan oldin"), isOn: Binding(get: { watch.warns }, set: { watch.set($0, .filling) }),
                      help: tr("Ikki hafta qolganda bitta xabar keladi: neça kun qolgani va kim eng köp joy olayotgani. Haftasiga köpi bilan bir marta."))
            if app.showsDeveloper {
                SwitchRow(symbol: Section.agents.symbol, title: tr("Loyiha nusxalari yiğilsa"), isOn: Binding(get: { watch.isOn }, set: { watch.set($0) }),
                          help: tr("Cubeam yopiq bölsa ham kuniga bir marta qaraydi. Disk töla boşlasa, haftasiga köpi bilan bitta xabar keladi. Özi heç narsa öçirmaydi."))
            }
            if let trouble = watch.trouble {
                HStack(spacing: 12) {
                    Text(trouble).font(.ui(.note)).foregroundStyle(Warn()).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if watch.problem != .place { Button(tr("Sozlamani oçiş")) { watch.openSettings() } }
                }
                .padding(14)
            }
        }
    }

    private func banner(_ topic: Watch.Topic, isOn: Bool) -> some View {
        HStack(spacing: 10) {
            Image(nsImage: BarGlyph.image()).resizable().frame(width: 22, height: 22).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(Palette.glaze.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Cubeam").font(.ui(.small)).foregroundStyle(.black.opacity(0.6))
                Text(Watch.example(topic)).font(.ui(.note, .semibold)).foregroundStyle(.black).minimumScaleFactor(0.85)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: isOn ? "bell.fill" : "bell.slash").font(.system(size: 13, weight: .medium)).foregroundStyle(isOn ? Palette.glaze : .black.opacity(0.6))
                .contentTransition(.symbolEffect(.replace))
        }
        .padding(.horizontal, 12)
        .frame(width: 380, height: 56)
        .background(.white.opacity(isOn ? 0.92 : 0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(isOn ? 0.14 : 0), radius: 8, y: 3)
        .opacity(isOn ? 1 : 0.62)
        .scaleEffect(isOn ? 1 : 0.97)
        .animation(.snappy(duration: 0.3), value: isOn)
    }
}

private struct Keys: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openWindow) private var openWindow
    @State private var parting: AIProvider?
    var body: some View {
        // A question in plain words, and what comes back: things to clean, each with its size.
        Scene(height: 148) {
            VStack(spacing: 8) {
                Text(tr("Disk nega töldi?")).font(.ui(.note, .medium)).foregroundStyle(.white)
                    .padding(.horizontal, 14).frame(height: 32)
                    .background(Palette.glaze, in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, bottomTrailingRadius: 5, topTrailingRadius: 16, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                VStack(spacing: 7) {
                    answer(.large, 1)
                    answer(.copies, 0.62)
                    answer(.apps, 0.34)
                }
                .padding(12)
                .frame(width: 230)
                .background(.white.opacity(0.92), in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 5, bottomTrailingRadius: 16, topTrailingRadius: 16, style: .continuous))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: 360)
            .frame(maxHeight: .infinity)
        }
        Card {
            ForEach(AIProvider.allCases) { p in
                let isOn = app.assistant.connected.contains(p)
                Row(symbol: isOn ? "key.fill" : "key", title: p.name, isOn: isOn, help: tr("Yordamçi öz Claude, OpenAI yoki Gemini kalitingiz bilan işlaydi. Kalitsiz ham Cubeam töliq işlaydi.")) {
                    if isOn {
                        Given(text: tr("Ulangan"))
                        Button { parting = p } label: { Image(systemName: "trash") }.help(tr("Kalitni öçiriş…")).accessibilityLabel(tr("Kalitni öçiriş…"))
                    } else {
                        Button(tr("Ulaş")) {
                            app.current = .assistant
                            app.assistant.addKey()
                            openWindow(id: "main")
                        }
                    }
                }
            }
        }
        .modifier(PartingKey(provider: $parting))
        Label(tr("Kalitlar faqat şu Macʼda turadi"), systemImage: "lock").font(.ui(.note)).foregroundStyle(.soft)
    }

    private func answer(_ section: Section, _ share: CGFloat) -> some View {
        HStack(spacing: 8) {
            Image(systemName: section.symbol).font(.system(size: 12, weight: .medium)).frame(width: 18)
            Capsule().fill(Palette.glaze.opacity(0.75)).frame(width: 150 * share, height: 6)
            Spacer(minLength: 0)
            Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
        }
        .foregroundStyle(Palette.glaze)
        .frame(height: 14)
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
