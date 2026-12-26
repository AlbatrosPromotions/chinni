import ChinniCore
import QuickLook
import SwiftUI

/// Reading goes on, here or on another page.
struct LookingNow: View {
    var body: some View {
        HStack(spacing: 7) {
            ProgressView().controlSize(.mini)
            Text(tr("Tekşirilmoqda")).font(.ui(.body)).foregroundStyle(.soft)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ResultsHeader: View {
    @Environment(AppModel.self) private var app
    let bytes: Int64
    /// Instead of the number, where it would be a zero.
    var title: String?
    let caption: String
    var hasBell = false
    var section: Section?
    /// nil when nothing has been looked for yet.
    let rescan: (() -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title { Text(title).display(fitting: 40).frame(height: 60) } else { BigSize(bytes: bytes, size: 50) }
            // In a small window the time gives way first, then the name of the order.
            ViewThatFits(in: .horizontal) { line(withTime: true); line(withTime: false); line(withTime: false, isTight: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 50)
        .padding(.bottom, 20)
        // Room for the plate resting in the corner.
        .padding(.trailing, 116)
    }

    private func line(withTime: Bool, isTight: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: isTight ? 10 : 14) {
            Text(caption).font(.ui(.body)).foregroundStyle(.soft)
            if let section, app.isLooking(section) {
                LookingNow()
            } else if let rescan {
                Button(tr("Qayta tekşiriş"), action: rescan)
                    .buttonStyle(.words)
                    .font(.ui(.body))
                // Said once it is no longer news.
                if withTime {
                    TimelineView(.everyMinute) { now in
                        if let at = section.flatMap(app.lookedAt), now.date.timeIntervalSince(at) > 10 * 60 {
                            Text(Format.looked(at, now: now.date)).font(.ui(.note)).foregroundStyle(.soft)
                        }
                    }
                }
            }
            if hasBell { WatchBell() }
            if let section, !ListOrder.of(section).isEmpty {
                Spacer(minLength: 0)
                OrderMenu(model: app[section], isTight: isTight)
            }
        }
        .lineLimit(1)
    }
}

/// In which order the rows stand.
private struct OrderMenu: View {
    @Bindable var model: SectionModel
    let isTight: Bool
    var body: some View {
        Menu {
            Picker(tr("Tartib"), selection: $model.order) { ForEach(ListOrder.of(model.section), id: \.self) { Text($0.title).tag($0) } }
                .pickerStyle(.inline).labelsHidden()
        } label: {
            HStack(spacing: 4) {
                if isTight { Image(systemName: "arrow.up.arrow.down").font(.system(size: 12, weight: .medium)) } else { Text(model.order.title) }
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.words)
        .font(.ui(.body))
        .fixedSize()
        // A menu does not say where its text stands, and is a little higher than the line.
        .frame(height: 17)
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
        .help(model.order.title)
        .accessibilityLabel(tr("Tartib"))
        .accessibilityValue(model.order.title)
    }
}

struct Panel: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .background(.sheet, in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(scheme == .dark ? .white.opacity(0.09) : .black.opacity(0.05)) }
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.045), radius: 10, y: 3)
    }
}

struct ResultsView: View {
    @Bindable var model: SectionModel
    @Environment(AppModel.self) private var app
    @State private var asking = false

    private var caption: String {
        if let missed = model.missed { return tr("“\(missed)” içida bu yerda tozalanadigan narsa yöq") }
        if model.section == .copies { return tr("ortiqça, \(model.groups.reduce(0) { $0 + $1.sets.count }) ta fayl bir neça marta saqlangan") }
        // Nothing here is rubbish until the person says so.
        if model.section == .apps { return tr("jami \(Format.size(model.found)). Keraksizini özingiz tanlaysiz.") }
        let count = tr("\(model.items.count { $0.parentID == nil }) ta topildi")
        // The same figure as on "Umumiy".
        return model.safeSize > 0 && model.safeSize < model.found ? count + ", " + tr("bexatari \(Format.size(model.safeSize))") : count
    }

    var body: some View {
        if app.isBare(model.section) { EmptyResult(section: model.section, notice: model.notice) } else { list }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ResultsHeader(bytes: model.found, title: model.section == .apps ? tr("\(model.apps.count) ta ilova") : nil, caption: model.notice?.text ?? caption, hasBell: model.section == .agents, section: model.section) { app.scan(model.section) }
            if model.section == .copies {
                CopiesList(model: model).modifier(Panel())
                CleanBar(count: model.selection.count, bytes: model.selectedSize, direct: 0) { asking = true }
            } else {
                if model.families.count > 1 { FamilyStrip(model: model) }
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        if model.section == .apps {
                            ForEach(model.apps) { AppRow(model: model, app: $0) }
                        } else {
                            ForEach(model.visible) { group in
                                SwiftUI.Section {
                                    ForEach(group.items) { ItemRow(model: model, item: $0) }
                                } header: { GroupHeader(model: model, group: group) }
                            }
                        }
                    }
                    .padding(.bottom, 8)
                }
                .modifier(KeyWalk(rows: { model.section == .apps ? KeyRow.of(model.apps, in: model) : KeyRow.of(model.visible) }, press: model.press, look: model.look, fold: model.unfold))
                // Another kind starts at the top of its own list.
                .id(model.family)
                .transition(.opacity.combined(with: .offset(y: 8)))
                .modifier(Panel())
                CleanBar(count: model.selection.count, bytes: model.selectedSize, direct: model.selected.count(where: \.skipsTrash), word: model.section == .apps ? tr("Öçiriş") : nil) { asking = true }
            }
        }
        .quickLookPreview($model.shown)
        .padding(.leading, 20)
        .padding(.trailing, 28)
        .padding(.bottom, 20)
        .confirmClean(isPresented: $asking, section: model.section)
    }
}

/// Nothing to clean here is good news, but whoever still needs room is told where to look next.
struct EmptyResult: View {
    let section: Section
    let notice: Phrase?
    @Environment(AppModel.self) private var app
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 10) {
                Text(notice != nil ? tr("Tekşirib bölmadi") : section == .home ? tr("Macʼingiz çinnidek toza") : tr("Bu yer allaqaçon toza")).display(.huge)
                if let notice { Text(notice.text).font(.ui(.strong)).foregroundStyle(.soft).multilineTextAlignment(.center) } else { NextPlace(after: section) }
                if app.isLooking(section) { LookingNow().padding(.top, 8) } else {
                    Button(tr("Qayta tekşiriş")) { app.scan(section) }.buttonStyle(.words).font(.ui(.body)).padding(.top, 8)
                }
                if section == .home { TrashWaiting().padding(.top, 8) }
            }
            .frame(maxWidth: 540)
            .frame(maxWidth: .infinity)
            .padding(.top, geo.size.height * 0.645)
        }
    }
}

/// The section that most often helps when this one had nothing.
struct NextPlace: View {
    let after: Section
    @Environment(AppModel.self) private var app
    var body: some View {
        if let next = after.next {
            Text(tr("Yana joy kerakmi?")).font(.ui(.strong)).foregroundStyle(.soft)
            Button { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { app.current = next } } label: { Label(next.title, systemImage: next.symbol) }
                .buttonStyle(QuietButtonStyle())
                .padding(.top, 10)
        }
    }
}

/// The big button of the list on screen, for the menu. nil while it cannot be pressed.
struct CleanCommand: Equatable, Sendable {
    let title: String
    /// Which button: two lists may give it the same name.
    let id: UUID
    let run: @MainActor @Sendable () -> Void
    static func == (a: Self, b: Self) -> Bool { a.title == b.title && a.id == b.id }

    struct Key: PreferenceKey {
        static let defaultValue: CleanCommand? = nil
        static func reduce(value: inout CleanCommand?, nextValue: () -> CleanCommand?) { value = nextValue() ?? value }
    }
}

/// The button itself, with its keys.
struct CleanButton: View {
    let title: String
    let isOff: Bool
    let action: @MainActor @Sendable () -> Void
    @State private var id = UUID()
    var body: some View {
        Button(title, action: action).buttonStyle(GlazeButtonStyle()).keyboardShortcut(.return, modifiers: .command).disabled(isOff)
            .preference(key: CleanCommand.Key.self, value: isOff ? nil : CleanCommand(title: title, id: id, run: action))
    }
}

struct CleanBar: View {
    let count: Int
    let bytes: Int64
    /// How many of them no Trash can bring back.
    let direct: Int
    /// How many the person ticked in other sections, where that is not seen from here.
    var own = 0
    /// For what is not cleaning, such as taking an app away.
    var word: String?
    let action: @MainActor @Sendable () -> Void

    private var detail: String {
        let how = direct == 0 ? tr("\(count) ta, avval Savatga köçadi") : tr("\(count) ta, şundan \(direct) tasi Savatsiz öçadi")
        return own == 0 ? how : how + ". " + tr("\(own) tasini özingiz tanlagansiz")
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(count == 0 ? tr("Heç narsa tanlanmagan") : tr("\(Format.size(bytes)) tanlandi"))
                    .font(.ui(.strong, .semibold, digits: true))
                    .contentTransition(.numericText())
                Text(detail).font(.ui(.note)).foregroundStyle(.soft)
                    .opacity(count == 0 ? 0 : 1)
            }
            Spacer()
            // With ⌘: Return alone, pressed twice, would go through the question as well.
            CleanButton(title: word ?? tr("Tozalaş"), isOff: count == 0, action: action)
        }
        .animation(.snappy(duration: 0.25), value: bytes)
        .padding(.horizontal, 6)
        .padding(.top, 16)
    }
}

extension View {
    func confirmClean(isPresented: Binding<Bool>, section: Section) -> some View {
        modifier(ConfirmClean(isPresented: isPresented, section: section))
    }
}

private struct ConfirmClean: ViewModifier {
    @Binding var isPresented: Bool
    let section: Section
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented) {
            ConfirmSheet(section: section, parts: ConfirmSheet.parts(section, in: app)) {
                isPresented = false
                app.clean(section)
            } cancel: { isPresented = false }
            .presentationBackground(.dialog)
        }
        #if DEBUG
        .onAppear {
            guard let word = ProcessInfo.processInfo.environment["CHINNI_CONFIRM"] else { return }
            if word == "all" { app[section].selection = Set(app[section].items.filter { $0.verdict != .blocked }.map(\.id)) }
            isPresented = true
        }
        #endif
    }
}

/// Shows exactly what will move, by the place it is from, risky things first. A tick can still be taken back here.
struct ConfirmSheet: View {
    struct Part: Identifiable { let id: String, title: String, model: SectionModel, items: [CleanItem] }
    /// As they were when the question came up: what is unticked here stays in sight.
    @State private var parts: [Part]
    let section: Section
    let confirm: () -> Void
    let cancel: () -> Void

    init(section: Section, parts: [Part], confirm: @escaping () -> Void, cancel: @escaping () -> Void) {
        self.section = section
        _parts = State(initialValue: parts)
        self.confirm = confirm
        self.cancel = cancel
    }

    @MainActor static func parts(_ section: Section, in app: AppModel) -> [Part] {
        func order(_ items: [CleanItem]) -> [CleanItem] { items.sorted { ($0.skipsTrash ? 1 : 0, $0.verdict, $0.size) > ($1.skipsTrash ? 1 : 0, $1.verdict, $1.size) } }
        let model = app[section]
        switch section {
        case .home:
            return app.parts.map { Part(id: $0.rawValue, title: $0.title, model: app[$0], items: order(app[$0].selected)) }.filter { !$0.items.isEmpty }
        // An app comes with what it left.
        case .apps:
            let ticked = model.selection
            return model.apps.map { a in Part(id: a.id, title: a.app.name, model: model, items: ([a.app] + a.leftovers).filter { ticked.contains($0.id) }) }.filter { !$0.items.isEmpty }
        default:
            let ticked = model.selected, titles = Dictionary(grouping: ticked, by: \.group)
            return titles.map { Part(id: $0.text, title: $0.text, model: model, items: order($1)) }.sorted { $0.items.reduce(0) { $0 + $1.size } > $1.items.reduce(0) { $0 + $1.size } }
        }
    }

    private func isOn(_ item: CleanItem, _ part: Part) -> Bool { part.model.selection.contains(item.id) }

    var body: some View {
        let items = parts.flatMap { p in p.items.filter { isOn($0, p) } }
        let direct = items.count(where: \.skipsTrash), size = Format.size(items.reduce(0) { $0 + $1.size })
        VStack(alignment: .leading, spacing: 0) {
            Text(title(items, size, direct)).display(.medium).contentTransition(.numericText())
            Text(items.isEmpty ? tr("Belgilasangiz, şu yerda çiqadi.") : reason(items, direct))
                .font(.ui(.body)).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(parts) { part in
                        SwiftUI.Section {
                            ForEach(part.items) { row($0, part) }
                        } header: { header(part) }
                    }
                }
                .padding(.bottom, 6)
            }
            .frame(height: 300)
            .background(.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.vertical, 18)
            HStack(spacing: 12) {
                Spacer()
                Button(tr("Bekor qiliş"), action: cancel).buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(direct == 0 ? tr("Savatga köçiriş") : tr("Tozalaş"), action: confirm).buttonStyle(GlazeButtonStyle())
                    // What cannot be brought back needs a deliberate click.
                    .keyboardShortcut(direct == 0 ? .defaultAction : nil)
                    .disabled(items.isEmpty)
            }
        }
        .animation(.snappy(duration: 0.2), value: items.count)
        .padding(28)
        .frame(width: 560)
    }

    private func header(_ part: Part) -> some View {
        let on = part.items.filter { isOn($0, part) }
        return HStack {
            Text(part.title).font(.ui(.note, .semibold)).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(on.isEmpty ? tr("olinmaydi") : Format.size(on.reduce(0) { $0 + $1.size })).font(.ui(.note, .semibold, digits: true))
        }
        .foregroundStyle(.soft)
        .padding(.horizontal, 14)
        .frame(height: 32)
        .background { Rectangle().fill(.heading) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func row(_ item: CleanItem, _ part: Part) -> some View {
        let on = isOn(item, part)
        return HStack(spacing: 11) {
            Tick(isOn: on)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.fullName).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                // The orange sign stands next to its reason.
                NoteLine(item: item)
            }
            Spacer()
            Text(Format.size(item.size)).font(.ui(.note, digits: true)).foregroundStyle(.soft)
        }
        .opacity(on ? 1 : 0.55)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { part.model.toggle(item) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { part.model.toggle(item) }
    }

    private func title(_ items: [CleanItem], _ size: String, _ direct: Int) -> String {
        if items.isEmpty { return tr("Heç narsa tanlanmagan") }
        let gone = items.filter { if case .application = $0.kind { true } else { false } }
        if section == .apps, let one = gone.first { return gone.count == 1 ? tr("\(one.name) öçirilsinmi?") : tr("\(gone.count) ta ilova öçirilsinmi?") }
        return direct == 0 ? tr("\(size) Savatga köçirilsinmi?") : tr("\(size) tozalansinmi?")
    }

    private func reason(_ items: [CleanItem], _ direct: Int) -> String {
        let risky = items.count { $0.verdict == .review }
        if section == .apps { return tr("Ilova qoldiqlari bilan Savatga köçadi, u yerdan qaytarsa böladi.") }
        if direct > 0 { return tr("\(direct) tasi Savatga tuşmaydi: darhol öçadi va qaytarib bölmaydi.") }
        if risky == 0 {
            return items.contains { if case .pieces(let p) = $0.kind { p.sort == .scratch } else { false } }
                ? tr("Hammasi qayta yaratiladi, serverda bor yoki eskirgan vaqtinça fayl.") : tr("Hammasi qayta yaratiladi yoki serverda saqlangan.")
        }
        if items.allSatisfy({ if case .copy = $0.kind { true } else { false } }) { return tr("Har bir fayldan kamida bitta nusxa joyida qoladi.") }
        return tr("\(risky) tasini özingiz tanladingiz. Ularni yana bir körib çiqing.")
    }
}

extension CleanItem {
    /// An app that is not open, or what it left. Picked by the person, so nothing to warn of.
    var isOfApp: Bool { switch kind { case .application, .leftover: verdict != .blocked; default: false } }
    /// A file with something to look at, not a folder.
    var canBeSeen: Bool { switch kind { case .largeFile, .copy: true; default: false } }
    /// On its own, "node_modules" does not say which worktree it is from.
    var fullName: String { parentID.map { "\(($0 as NSString).lastPathComponent)/\(name)" } ?? name }
}

// MARK: Rows

struct Tick: View {
    let isOn: Bool
    /// Some of what it stands for is ticked, some is not.
    var isMixed = false
    var enabled = true
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isOn ? Palette.glaze : .clear)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isOn ? Palette.mark(scheme).opacity(0.6) : .primary.opacity(enabled ? 0.28 : 0.10), lineWidth: 1.2)
            Image(systemName: !enabled ? "lock.fill" : isMixed ? "minus" : "checkmark")
                .font(.system(size: enabled ? 10 : 8, weight: .bold))
                .foregroundStyle(enabled ? AnyShapeStyle(.white) : AnyShapeStyle(.faint))
                .scaleEffect(isOn || !enabled ? 1 : 0.3)
                .opacity(isOn || !enabled ? 1 : 0)
        }
        .frame(width: 19, height: 19)
        .animation(.spring(duration: 0.28, bounce: 0.35), value: isOn)
    }
}

struct RowBackground: ViewModifier {
    let hovering: Bool
    /// For the arrow keys.
    var id = ""
    func body(content: Content) -> some View {
        content
            .background(.primary.opacity(hovering ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .modifier(KeyMark(id: id))
            .padding(.horizontal, 8)
    }
}

struct RevealButton: View {
    let url: URL
    var body: some View {
        Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
            Image(systemName: "folder").font(.system(size: 12, weight: .medium)).frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(IconInRow())
        .help(tr("Finderʼda körsatiş"))
        .accessibilityLabel(tr("Finderʼda körsatiş"))
    }
}

/// A file as macOS shows it on the space bar.
struct LookButton: View {
    let model: SectionModel
    let url: URL
    var body: some View {
        Button { model.shown = url } label: { Image(systemName: "eye").font(.system(size: 12, weight: .medium)).frame(width: 26, height: 26).contentShape(Rectangle()) }
            .buttonStyle(IconInRow())
            .help(tr("Oçmasdan köriş (böş joy tugmasi)"))
            .accessibilityLabel(tr("Oçmasdan köriş"))
    }
}

/// Always there, so nothing has to be found first. It only lights up under the pointer.
private struct IconInRow: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
            .background(.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .onHover { hovering = $0 }
    }
}

/// What the right button offers on a row.
struct RowMenu: View {
    let model: SectionModel
    let item: CleanItem
    var body: some View {
        if item.verdict != .blocked { Button(model.selection.contains(item.id) ? tr("Belgini oliş") : tr("Belgilaş")) { model.press(item.id) } }
        if item.canBeSeen { Button(tr("Oçmasdan köriş")) { model.shown = item.url } }
        if !item.skipsTrash {
            Divider()
            Button(tr("Finderʼda körsatiş")) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            Button(tr("Yölini nusxalaş")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.url.path, forType: .string)
            }
        }
    }
}

struct ItemRow: View {
    let model: SectionModel
    let item: CleanItem
    /// False when a cache is listed without its worktree, so its name has to say where it is.
    var nested: Bool?
    @State private var hovering = false

    var body: some View {
        let on = model.selection.contains(item.id)
        let nested = nested ?? (item.parentID != nil)
        HStack(spacing: 13) {
            Tick(isOn: on, enabled: item.verdict != .blocked)
            if item.kind == .junk { OwnerIcon(folder: item.url.lastPathComponent) }
            VStack(alignment: .leading, spacing: 2) {
                Text(nested ? item.name : item.fullName).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                NoteLine(item: item)
            }
            Spacer(minLength: 12)
            HStack(spacing: 2) {
                if item.canBeSeen { LookButton(model: model, url: item.url) }
                if !item.skipsTrash { RevealButton(url: item.url) }
            }
            // Caches are written to all the time, so there every row would only say "today".
            if model.section != .junk, let ago = Format.ago(item.lastUsed) {
                Text(ago).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).fixedSize().frame(minWidth: 84, alignment: .trailing)
            }
            Text(Format.size(item.size)).font(.ui(.body, .medium, digits: true)).frame(width: 84, alignment: .trailing)
        }
        // Caches sit under the worktree they belong to.
        .padding(.leading, nested ? 44 : 12)
        .padding(.trailing, 12)
        .frame(height: nested ? 48 : 56)
        .contentShape(Rectangle())
        .modifier(RowBackground(hovering: hovering, id: item.id))
        .onHover { hovering = $0 }
        .onTapGesture { model.toggle(item) }
        .contextMenu { RowMenu(model: model, item: item) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.toggle(item) }
    }
}

/// The icon of the app a folder in Library belongs to. A folder of an app that is gone gets a plain one.
private struct OwnerIcon: View {
    let folder: String
    var body: some View {
        Group {
            if let icon = Self.icon(folder) {
                Image(nsImage: icon).resizable().interpolation(.high)
            } else {
                Image(systemName: "folder").font(.system(size: 12, weight: .medium)).foregroundStyle(.soft)
                    .frame(width: 24, height: 24)
                    .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }

    /// Asked once per folder; a row is drawn many times while the list moves.
    @MainActor private static var known: [String: NSImage?] = [:]
    @MainActor private static func icon(_ folder: String) -> NSImage? {
        if let found = known[folder] { return found }
        let parts = folder.split(separator: ".")
        var icon: NSImage?
        // "com.app.name.helper" is still that app's.
        for n in stride(from: parts.count, through: 3, by: -1) where icon == nil {
            let id = parts.prefix(n).joined(separator: ".")
            icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
        known[folder] = .some(icon)
        return icon
    }
}

struct NoteLine: View {
    let item: CleanItem
    var body: some View {
        // Large files are always the person's choice, so a warning on every row would say nothing.
        let warns = item.verdict != .safe && item.kind != .largeFile && !item.isOfApp
        HStack(spacing: 5) {
            if warns { Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11)).foregroundStyle(Warn()).accessibilityHidden(true) }
            if case .application = item.kind, item.verdict != .blocked { Text(tr("Ilovaning özi")) } else { Text(item.note.text) }
        }
            .font(.ui(.note))
            .foregroundStyle(.soft)
            .lineLimit(1)
            .truncationMode(.middle)
    }
}

/// Fired-clay tone that stays readable on both rooms.
struct Warn: ShapeStyle {
    func resolve(in e: EnvironmentValues) -> Color {
        // Deeper on the blue beside the cube, where the usual one would be too pale to read.
        e.colorScheme == .dark ? Color(red: 0.95, green: 0.66, blue: 0.42) : e.isByTheCube ? Color(red: 0.56, green: 0.20, blue: 0.03) : Color(red: 0.66, green: 0.29, blue: 0.08)
    }
}

struct GroupHeader: View {
    let model: SectionModel
    let group: RowGroup

    var body: some View {
        let quick = group.quick
        let all = !quick.isEmpty && quick.allSatisfy { model.selection.contains($0.id) }
        HStack(spacing: 10) {
            Text(group.title.text).font(.ui(.body, .semibold))
            Text(tr("\(group.count) ta")).font(.ui(.note)).foregroundStyle(.soft)
            Spacer()
            if !quick.isEmpty {
                Button(all ? tr("Belgini oliş") : !group.sets.isEmpty ? tr("Ortiqçasini tanlaş") : quick.count == group.items.count ? tr("Hammasini tanlaş") : tr("Bexatarlarini tanlaş")) { model.toggleQuick(in: group) }
                    .buttonStyle(.words)
                    .font(.ui(.note))
            }
            Text(Format.size(group.size)).font(.ui(.body, .semibold, digits: true)).frame(minWidth: 84, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .frame(height: 46)
        .background { Rectangle().fill(.heading) }
    }
}

struct AppRow: View {
    let model: SectionModel
    let app: InstalledApp
    @State private var hovering = false

    var body: some View {
        let on = model.selection.contains(app.app.id), open = model.unfolded.contains(app.id)
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                Tick(isOn: on, enabled: app.app.verdict != .blocked)
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.app.url.path)).resizable().frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.app.name).font(.ui(.body, .medium)).lineLimit(1)
                    Text(app.app.verdict == .blocked ? app.app.note.text : app.leftovers.isEmpty ? tr("Qoldiq topilmadi") : tr("\(app.leftovers.count) ta qoldiq, \(Format.size(app.total - app.app.size))"))
                        .font(.ui(.note)).foregroundStyle(.soft)
                }
                Spacer(minLength: 12)
                RevealButton(url: app.app.url)
                if !app.leftovers.isEmpty {
                    Button { model.unfold(app.id, !open) } label: {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                            .rotationEffect(.degrees(open ? 90 : 0)).frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(.soft).accessibilityLabel(tr("Qoldiqlarni körsatiş"))
                }
                Text(Format.ago(app.opened).map { tr("\($0) oçilgan") } ?? "").font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).fixedSize().frame(minWidth: 128, alignment: .trailing)
                Text(Format.size(app.total)).font(.ui(.body, .medium, digits: true)).frame(width: 84, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .frame(height: 60)
            .contentShape(Rectangle())
            .modifier(RowBackground(hovering: hovering, id: app.id))
            .onHover { hovering = $0 }
            .onTapGesture { model.toggle(app) }
            .contextMenu {
                RowMenu(model: model, item: app.app)
                if !app.leftovers.isEmpty {
                    Divider()
                    Button(open ? tr("Qoldiqlarni yaşiriş") : tr("Qoldiqlarni körsatiş")) { model.unfold(app.id, !open) }
                }
            }
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            if open {
                ForEach(app.leftovers) { item in
                    HStack(spacing: 10) {
                        Tick(isOn: model.selection.contains(item.id), enabled: item.verdict != .blocked)
                        Text(item.name).font(.ui(.note)).lineLimit(1).truncationMode(.middle)
                        Text(item.note.text).font(.ui(.small)).foregroundStyle(.soft)
                        Spacer()
                        Text(Format.size(item.size)).font(.ui(.note, digits: true)).foregroundStyle(.soft)
                    }
                    .padding(.leading, 58).padding(.trailing, 12)
                    .frame(height: 38)
                    .modifier(KeyMark(id: item.id))
                    .padding(.horizontal, 8)
                    .contentShape(Rectangle())
                    .onTapGesture { model.toggle(item) }
                    .contextMenu { RowMenu(model: model, item: item) }
                }
            }
        }
        .padding(.top, 2)
    }
}

// MARK: Home

struct HomeResults: View {
    @Environment(AppModel.self) private var app
    @State private var asking = false

    var body: some View {
        if app.isBare(.home) { EmptyResult(section: .home, notice: nil) } else { list }
    }

    private var list: some View {
        let safe = app.safeParts, ready = safe.reduce(0) { $0 + app[$1].selectedSize }
        let all = app.pending(.home), others = app.parts.filter { !safe.contains($0) }
        return VStack(spacing: 0) {
            let isPart = !app.unlooked.isEmpty
            ResultsHeader(bytes: ready, title: ready > 0 ? nil : isPart ? tr("Tekşiruv tugamagan") : tr("Hammasi toza"),
                          caption: app[.home].notice?.text ?? (ready > 0 ? tr("şunça joyni hozir bexatar böşatiş mumkin") : isPart ? tr("bir qismi hali körilmagan") : tr("öz-özidan tozalanadigan narsa qolmadi")), section: .home) { app.scan(.home) }
            VStack(spacing: 0) {
                // These add up to the number above.
                rows(safe, isChosen: true)
                Text(tr("Özingiz tanlaysiz")).font(.ui(.note, .semibold)).foregroundStyle(.soft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24).frame(height: 34)
                    .background { Rectangle().fill(.heading) }
                    .accessibilityAddTraits(.isHeader)
                rows(others, isChosen: false)
            }
            .modifier(Panel())
            .modifier(KeyWalk(rows: { (safe + others).map { KeyRow($0.rawValue) } }, press: { id in Section(rawValue: id).map(open) }))
            Spacer(minLength: 0)
            if !app.waiting.isEmpty { TrashWaiting().frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).padding(.top, 16) }
            if all.isEmpty { nextStep } else {
                CleanBar(count: all.count, bytes: app.parts.reduce(0) { $0 + app[$1].selectedSize }, direct: all.count(where: \.skipsTrash),
                         own: others.reduce(0) { $0 + app[$1].selection.count }) { asking = true }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 28)
        .padding(.bottom, 20)
        .confirmClean(isPresented: $asking, section: .home)
    }

    /// Nothing is ticked, so instead of a button that cannot be pressed: where there is more room to find.
    private var nextStep: some View {
        let next: Section = app[.large].items.isEmpty ? .map : .large
        return HStack(spacing: 14) {
            Text(tr("Yana joy kerakmi?")).font(.ui(.strong, .semibold))
            Spacer()
            Button { open(next) } label: { Label(next.title, systemImage: next.symbol) }.buttonStyle(QuietButtonStyle())
        }
        .padding(.horizontal, 6)
        .padding(.top, 16)
        .frame(minHeight: 54)
    }

    private func open(_ part: Section) { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { app.current = part } }

    private func rows(_ parts: [Section], isChosen: Bool) -> some View {
        ForEach(parts) { part in
            HomeRow(model: app[part], isChosen: isChosen) { open(part) }
            if part != parts.last { Divider().padding(.horizontal, 24) }
        }
    }
}

struct HomeRow: View {
    let model: SectionModel
    /// Its number is what will be cleaned, not what was found.
    let isChosen: Bool
    let open: () -> Void
    @State private var hovering = false
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    private var detail: String {
        if let notice = model.notice { return notice.text }
        if app.isLooking(model.section) { return tr("Tekşirilmoqda") }
        if model.readAt == nil { return tr("Hali tekşirilmagan") }
        switch model.section {
        case .large: return tr("\(model.items.count) ta katta fayl") + ticked
        case .apps: return tr("\(model.apps.count) ta ilova") + ticked
        default:
            let count = model.items.count { $0.parentID == nil }
            if count == 0 { return tr("Bu yer toza") }
            // The rest is looked at in the section itself.
            return model.found > model.selectedSize && model.selectedSize > 0 ? tr("\(count) ta topildi, jami \(Format.size(model.found))") : tr("\(count) ta topildi")
        }
    }

    /// Ticked there by hand, and cleaned from here too.
    private var ticked: String { model.selection.isEmpty ? "" : ", " + tr("\(Format.size(model.selectedSize)) tanlangan") }
    /// Bold is what the button below takes, and it adds up to the number above. Grey is only what was found.
    private var isBold: Bool { isChosen && model.selectedSize > 0 }
    private var bytes: Int64 { isBold ? model.selectedSize : model.found }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 16) {
                Image(systemName: model.section.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.mark(scheme))
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.section.title).font(.ui(.lead, .semibold))
                    Text(detail).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1)
                }
                Spacer()
                if bytes > 0 { BigSize(bytes: bytes, size: isBold ? 24 : 20).foregroundStyle(isBold ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft)) }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.faint)
                    .offset(x: hovering ? 3 : 0)
            }
            .padding(.horizontal, 24)
            .frame(minHeight: 64, maxHeight: 104)
            .background { Rectangle().fill(.primary.opacity(hovering ? 0.035 : 0)) }
            .overlay { Color.clear.modifier(KeyMark(id: model.section.rawValue)).padding(.horizontal, 8).padding(.vertical, 4) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)
    }
}
