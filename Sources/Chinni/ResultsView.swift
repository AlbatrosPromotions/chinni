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
            ConfirmSheet(section: section, parts: ConfirmSheet.parts(section, in: app)) { _ in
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
    let confirm: ([Part]) -> Void
    let cancel: () -> Void

    init(section: Section, parts: [Part], confirm: @escaping ([Part]) -> Void, cancel: @escaping () -> Void) {
        self.section = section
        _parts = State(initialValue: parts)
        self.confirm = confirm
        self.cancel = cancel
    }

    @MainActor private static func order(_ items: [CleanItem]) -> [CleanItem] { items.sorted { ($0.skipsTrash ? 1 : 0, $0.verdict, $0.size) > ($1.skipsTrash ? 1 : 0, $1.verdict, $1.size) } }
    @MainActor static func parts(_ section: Section, in app: AppModel) -> [Part] {
        guard section == .home else { return parts(of: app[section].selected, in: app[section]) }
        return app.parts.map { Part(id: $0.rawValue, title: $0.title, model: app[$0], items: order(app[$0].selected)) }.filter { !$0.items.isEmpty }
    }
    /// Things of one list, under the names of their groups.
    @MainActor static func parts(of items: [CleanItem], in model: SectionModel) -> [Part] {
        // An app comes with what it left.
        if model.section == .apps {
            let ids = Set(items.map(\.id))
            return model.apps.map { a in Part(id: a.id, title: a.app.name, model: model, items: ([a.app] + a.leftovers).filter { ids.contains($0.id) }) }.filter { !$0.items.isEmpty }
        }
        return Dictionary(grouping: items, by: \.group).map { Part(id: model.section.rawValue + $0.text, title: $0.text, model: model, items: order($1)) }
            .sorted { $0.items.reduce(0) { $0 + $1.size } > $1.items.reduce(0) { $0 + $1.size } }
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
                Button(direct == 0 ? tr("Savatga köçiriş") : tr("Tozalaş")) { confirm(parts) }.buttonStyle(GlazeButtonStyle())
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
    @Environment(\.isByTheCube) private var isByTheCube
    /// In the room of the cube an empty box is a piece of the same white.
    private var empty: Color { isByTheCube && enabled ? .white.opacity(scheme == .dark ? 0.07 : 0.8) : .clear }
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isOn ? Palette.glaze : empty)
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
            // Of a folder the end says the most, of a sentence the beginning.
            .truncationMode(item.kind == .largeFile ? .middle : .tail)
    }
}

/// Fired-clay tone that stays readable on both rooms.
struct Warn: ShapeStyle {
    func resolve(in e: EnvironmentValues) -> Color {
        e.colorScheme == .dark ? Color(red: 0.95, green: 0.66, blue: 0.42) : Color(red: 0.66, green: 0.29, blue: 0.08)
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
                // The head of the column says what day it is.
                Text(Format.ago(app.opened) ?? "").font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).fixedSize().frame(minWidth: 84, alignment: .trailing)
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

/// Lettering comes in once the tiles under it have nearly stopped.
struct Settled: ViewModifier {
    let after: Double
    @State private var isShown = false
    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .onAppear { withAnimation(.easeOut(duration: 0.35).delay(after)) { isShown = true } }
    }
}
