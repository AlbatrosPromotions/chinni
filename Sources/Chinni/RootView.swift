import ChinniCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(Updates.self) private var updates
    @Environment(Watch.self) private var watch
    @State private var pointer: CGPoint?
    #if DEBUG
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        @Bindable var updates = updates
        @Bindable var feedback = model.feedback
        let hasCube = model.isAtCube || model.isInside
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                // One of the two draws, never both.
                if hasCube { CubeRoom().transition(.opacity) } else {
                    PlateView(target: model.plate(for: geo.size), pointer: pointer)
                        .accessibilityHidden(true)
                        .transition(.opacity)
                    if model.isWelcome { WelcomeView().id(model.language).transition(.opacity) } else { rooms(geo.size) }
                }
            }
            .animation(.easeInOut(duration: 0.35), value: hasCube)
            .onContinuousHover { phase in
                if case .active(let p) = phase {
                    pointer = CGPoint(x: p.x / max(1, geo.size.width), y: p.y / max(1, geo.size.height))
                } else { pointer = nil }
            }
        }
        .ignoresSafeArea()
        .onPreferenceChange(CleanCommand.Key.self) { command in MainActor.assumeIsolated { model.cleaning = command } }
        .font(.ui(.body))
        .sheet(isPresented: $updates.isShown) { UpdateSheet().presentationBackground(.dialog) }
        .sheet(isPresented: $feedback.isShown) { FeedbackSheet().presentationBackground(.dialog) }
        .onChange(of: model.cubeStage) { model.leaveNote() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in model.leaveNote() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
            watch.refresh()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if NSApp.isActive { model.lookAtRoom() }
            }
        }
        #if DEBUG
        .task {
            guard ProcessInfo.processInfo.environment["CHINNI_SETTINGS"] != nil else { return }
            try? await Task.sleep(for: .seconds(1))
            openSettings()
        }
        #endif
    }

    @ViewBuilder private func rooms(_ size: CGSize) -> some View {
        PlateDoor(place: model.plate(for: size), size: size, pointer: pointer)
            .id(model.language)
        // From the top, so that a sidebar too long for the window can never push the button of a section out of it.
        HStack(alignment: .top, spacing: 0) {
            Sidebar(height: size.height)
                .id(model.language)
                .frame(width: Metrics.sidebar)
            SectionScreen(model: model[model.current])
                .id([model.current.rawValue, model.language.rawValue])
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(y: 14)).animation(.easeOut(duration: 0.45).delay(0.16)),
                    removal: .opacity.animation(.easeIn(duration: 0.12))))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .transition(.opacity)
    }
}

struct Sidebar: View {
    /// Of the window, which decides how close together the rows stand.
    let height: CGFloat
    @Environment(AppModel.self) private var model
    @Environment(Updates.self) private var updates
    @Namespace private var marker
    @AppStorage(AccessNote.hidden) private var noteIsHidden = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text("Çinni").display(.medium)
                Spacer(minLength: 0)
                if FeedbackModel.address != nil { FeedbackButton() }
                LanguageMenu()
                SettingsButton()
            }
            .padding(.leading, 12)
            .padding(.trailing, 6)
            .padding(.bottom, 16)
            ForEach(model.rows) { section in
                if section == Section.forDevelopers.first {
                    Text(tr("Dasturçilar uçun")).font(.ui(.small, .medium)).foregroundStyle(.soft)
                        .padding(.leading, 12).padding(.top, 16).padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                }
                SidebarRow(section: section, isCurrent: model.current.row == section, figure: figure(of: section), isBusy: isBusy(section), height: row, marker: marker) {
                    withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.open(row: section) }
                }
            }
            Spacer(minLength: 12)
            // One note at a time: the smallest window has no room for both.
            if updates.isWaiting {
                UpdateNote(version: updates.version) { updates.isShown = true }
                    .disabled(model.working > 0)
                    .transition(.opacity.combined(with: .offset(y: 10)))
            }
            if model.asksForAccess, !noteIsHidden, !updates.isWaiting { AccessNote().transition(.opacity.combined(with: .offset(y: 10))) }
            if let disk = model.disk { DiskMeter(disk: disk, forecast: model.history.forecast) { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.showHistory() } } }
        }
        .padding(.top, 58)
        .padding(.horizontal, 14)
        .padding(.bottom, 20)
        .animation(.spring(duration: 0.5), value: updates.isWaiting)
        .animation(.spring(duration: 0.5), value: model.asksForAccess && !noteIsHidden)
    }

    /// All rows are equally high. In the smallest window they move closer together, where a note takes room too.
    private var row: CGFloat {
        let hasNote = updates.isWaiting || model.asksForAccess && !noteIsHidden
        return min(34, max(26, ((height - (hasNote ? 324 : 208)) / CGFloat(model.rows.count)).rounded(.down) - 2))
    }

    /// Something goes on in one of its screens, so nobody has to go there to find out.
    private func isBusy(_ row: Section) -> Bool {
        row.pair.contains { model.isLooking($0) || model[$0].phase == .cleaning || model[$0].meter != nil }
    }

    /// What was found there. Apps are counted, because their size is nothing that waits to be cleaned.
    private func figure(of section: Section) -> String? {
        let m = model[section]
        switch section {
        case .home, .search: return nil
        case .apps: return m.apps.isEmpty ? nil : tr("\(m.apps.count) ta")
        case .large:
            // Both lists of this row, and a file that is in both only once.
            let ids = Set(m.items.map(\.id)), extras = model[.copies].groups.flatMap(\.sets).flatMap(\.extras).filter { !ids.contains($0.id) }
            let size = extras.reduce(m.found) { $0 + $1.size }
            return size > 0 ? Format.size(size) : nil
        default: return m.items.isEmpty ? nil : Format.size(m.found)
        }
    }
}

/// Shows its own two letters, so it is found even by someone who cannot read the rest.
struct LanguageMenu: View {
    @Environment(AppModel.self) private var model
    @State private var hovering = false

    var body: some View {
        Menu {
            Picker(tr("Til"), selection: Binding(get: { model.language }, set: { model.speak($0) })) {
                ForEach(Language.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(model.language.rawValue.uppercased())
                .font(.ui(.small, .semibold))
                .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(.primary.opacity(hovering ? 0.09 : 0.05), in: Capsule())
                .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .help(tr("Til"))
        .accessibilityLabel(tr("Til"))
        .accessibilityValue(model.language.name)
    }
}

struct SidebarRow: View {
    let section: Section
    let isCurrent: Bool
    let figure: String?
    let isBusy: Bool
    let height: CGFloat
    let marker: Namespace.ID
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 20)
                    .foregroundStyle(isCurrent ? AnyShapeStyle(Palette.mark(scheme)) : AnyShapeStyle(.soft))
                Text(section.rowTitle)
                    .font(.ui(.body, isCurrent ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                if isBusy {
                    ProgressView().controlSize(.mini).transition(.opacity).accessibilityLabel(tr("Iş davom etyapti"))
                } else if let keys = section == .search ? "⌘F" : section == .assistant ? "⌘K" : nil {
                    Text(keys).font(.ui(.small)).foregroundStyle(.faint).accessibilityHidden(true)
                }
                if let figure, !isBusy {
                    Text(figure)
                        .font(.ui(.small, digits: true))
                        .foregroundStyle(.soft)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: height)
            .background {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(scheme == .dark ? .white.opacity(0.10) : .white.opacity(0.80))
                        .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.07), radius: 6, y: 2)
                        .matchedGeometryEffect(id: "marker", in: marker)
                } else if hovering {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.primary.opacity(0.05))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

struct DiskMeter: View {
    let disk: DiskSpace
    var forecast = DiskHistory.Forecast.steady
    var open: () -> Void = {}
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(tr("\(Format.size(disk.free)) böş"))
                .font(.ui(.note, .medium, digits: true))
                .contentTransition(.numericText())
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.10))
                    Capsule().fill(Palette.mark(scheme))
                        .frame(width: geo.size.width * CGFloat(disk.used) / CGFloat(max(1, disk.total)))
                }
            }
            .frame(height: 4)
            // Said only while there is still time to do something, or it would be one more figure to ignore.
            if case .fills(let days, _) = forecast, days <= Ribbon.sight {
                Text(days < 1 ? tr("Bugun töladi") : tr("\(days) kunda töladi")).font(.ui(.small, .semibold)).foregroundStyle(Warn())
            } else {
                Text(tr("Disk hajmi \(Format.size(disk.total))"))
                    .font(.ui(.small))
                    .foregroundStyle(.soft)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.primary.opacity(hovering ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.vertical, -8)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: open)
        .help(tr("Disk nega töldi"))
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.spring(duration: 0.9), value: disk)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
    }
}

/// For whoever gave the access and still sees the note.
struct AccessSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            step("1.circle.fill", tr("Çinnini yopib, qayta oçing"))
            step("2.circle.fill", tr("Bölmasa, röyxatda − bilan olib, + bilan qayta qöşing"))
            Button(tr("Sozlamani oçiş")) { AccessNote.openSettings() }.buttonStyle(QuietButtonStyle()).padding(.leading, 28)
        }
        .padding(18)
        .frame(width: 270, alignment: .leading)
    }
    private func step(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(.white, Palette.glaze).frame(width: 18)
            Text(text).font(.ui(.body)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct AccessNote: View {
    /// The person went to give the access. If it is still missing after that, macOS may hold a permission for an older signature,
    /// which the switch does not renew.
    static let asked = "access.asked"
    /// Çinni works without the access too, so whoever cannot or will not give it is not reminded for ever. The disk map still offers it.
    static let hidden = "access.hidden"
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false
    @State private var isExplaining = false
    @AppStorage(Self.asked) private var hasAsked = false
    static func openSettings() {
        UserDefaults.standard.set(true, forKey: asked)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }
    var body: some View {
        Button {
            if hasAsked { isExplaining = true } else { Self.openSettings() }
        } label: {
            HStack(spacing: 10) {
                SettingTile(symbol: hasAsked ? "arrow.clockwise" : "key", isOn: false, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(hasAsked ? tr("Ruxsat hali kelmadi") : tr("Töliq disk ruxsati yöq")).font(.ui(.note, .semibold))
                    Text(hasAsked ? tr("Nima qilay?") : tr("Ruxsat beriş")).font(.ui(.note, .medium)).foregroundStyle(Palette.mark(scheme))
                }
                .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(10)
            .padding(.trailing, 12)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .help(hasAsked ? "" : tr("Berilsa, macOS har papka uçun alohida söramaydi. Bermasangiz ham işlayveradi."))
        .popover(isPresented: $isExplaining, arrowEdge: .trailing) { AccessSteps() }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button { UserDefaults.standard.set(true, forKey: Self.hidden) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(tr("Yopiş"))
            .accessibilityLabel(tr("Yopiş"))
        }
        // Whoever comes back from the settings sees it go, without a restart when macOS allows that.
        .task(id: hasAsked) {
            while hasAsked, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                model.lookAtAccess()
            }
        }
        .padding(.bottom, 14)
    }
}
