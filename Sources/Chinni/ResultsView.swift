import ChinniCore
import SwiftUI

struct ResultsHeader: View {
    let bytes: Int64
    let caption: String
    var hasBell = false
    /// nil when nothing has been looked for yet.
    let rescan: (() -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BigSize(bytes: bytes, size: 50)
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(caption).font(.ui(.body)).foregroundStyle(.soft)
                if let rescan {
                    Button(tr("Qayta tekşiriş"), action: rescan)
                        .buttonStyle(.words)
                        .font(.ui(.body))
                }
                if hasBell { WatchBell() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 50)
        .padding(.bottom, 20)
        // Room for the plate resting in the corner.
        .padding(.trailing, 230)
    }
}

struct Panel: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .background(scheme == .dark ? Color(red: 0.075, green: 0.092, blue: 0.150) : Color(red: 0.995, green: 0.995, blue: 0.992), in: shape)
            .clipShape(shape)
            .overlay { shape.strokeBorder(scheme == .dark ? .white.opacity(0.09) : .black.opacity(0.05)) }
            .shadow(color: .black.opacity(scheme == .dark ? 0.30 : 0.08), radius: 22, y: 10)
    }
}

struct ResultsView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app
    @State private var asking = false

    private var caption: String {
        if model.section == .copies { return tr("ortiqça, \(model.groups.reduce(0) { $0 + $1.sets.count }) ta fayl bir neça marta saqlangan") }
        return tr("\(model.section == .apps ? model.apps.count : model.items.count { $0.parentID == nil }) ta topildi")
    }

    var body: some View {
        VStack(spacing: 0) {
            ResultsHeader(bytes: model.found, caption: caption, hasBell: model.section == .agents) { app.scan(model.section) }
            if model.items.isEmpty {
                EmptyResult(notice: model.notice)
            } else if model.section == .copies {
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
                // Another kind starts at the top of its own list.
                .id(model.family)
                .transition(.opacity.combined(with: .offset(y: 8)))
                .modifier(Panel())
                CleanBar(count: model.selection.count, bytes: model.selectedSize, direct: model.selected.count(where: \.skipsTrash)) { asking = true }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 28)
        .padding(.bottom, 20)
        .confirmClean(isPresented: $asking, section: model.section)
    }
}

struct EmptyResult: View {
    let notice: Phrase?
    var body: some View {
        VStack(spacing: 8) {
            Text(notice == nil ? tr("Bu yer allaqaçon toza") : tr("Tekşirib bölmadi")).display(.large)
            if let notice { Text(notice.text).font(.ui(.body)).foregroundStyle(.soft) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CleanBar: View {
    let count: Int
    let bytes: Int64
    /// How many of them no Trash can bring back.
    let direct: Int
    let action: () -> Void
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(count == 0 ? tr("Heç narsa tanlanmagan") : tr("\(Format.size(bytes)) tanlandi"))
                    .font(.ui(.strong, .semibold, digits: true))
                    .contentTransition(.numericText())
                Text(direct == 0 ? tr("\(count) ta, avval Savatga köçadi") : tr("\(count) ta, şundan \(direct) tasi Savatsiz öçadi")).font(.ui(.note)).foregroundStyle(.soft)
                    .opacity(count == 0 ? 0 : 1)
            }
            Spacer()
            Button(tr("Tozalaş"), action: action).buttonStyle(GlazeButtonStyle()).disabled(count == 0)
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
            ConfirmSheet(items: app.pending(section).sorted { ($0.skipsTrash ? 1 : 0, $0.verdict, $0.size) > ($1.skipsTrash ? 1 : 0, $1.verdict, $1.size) }) {
                isPresented = false
                app.clean(section)
            } cancel: { isPresented = false }
            .environment(\.palette, Palette(section.style))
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

/// Shows exactly what will move, risky things first.
struct ConfirmSheet: View {
    let items: [CleanItem]
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        let risky = items.count { $0.verdict == .review }, direct = items.count(where: \.skipsTrash)
        VStack(alignment: .leading, spacing: 0) {
            let size = Format.size(items.reduce(0) { $0 + $1.size })
            Text(direct == 0 ? tr("\(size) Savatga köçirilsinmi?") : tr("\(size) tozalansinmi?")).display(.medium)
            Text(direct > 0 ? tr("\(direct) tasi Savatga tuşmaydi: darhol öçadi va qaytarib bölmaydi.")
                 : risky == 0 && items.contains { if case .pieces(let p) = $0.kind { p.sort == .scratch } else { false } } ? tr("Hammasi qayta yaratiladi, serverda bor yoki eskirgan vaqtinça fayl.")
                 : risky == 0 ? tr("Hammasi qayta yaratiladi yoki serverda saqlangan.")
                 : items.allSatisfy { if case .copy = $0.kind { true } else { false } } ? tr("Har bir fayldan kamida bitta nusxa joyida qoladi.")
                 : tr("\(risky) tasini özingiz tanladingiz. Ularni yana bir körib çiqing."))
                .font(.ui(.body)).foregroundStyle(.soft).padding(.top, 6)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.fullName)
                                    .font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                                Text(item.note.text).font(.ui(.small)).foregroundStyle(.soft).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            if item.verdict == .review {
                                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).accessibilityLabel(tr("Diqqat"))
                            }
                            Text(Format.size(item.size)).font(.ui(.note, digits: true)).foregroundStyle(.soft)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 9)
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(height: 260)
            .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.vertical, 18)
            HStack(spacing: 12) {
                Spacer()
                Button(tr("Bekor qiliş"), action: cancel).buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(direct == 0 ? tr("Savatga köçiriş") : tr("Tozalaş"), action: confirm).buttonStyle(GlazeButtonStyle())
                    // What cannot be brought back needs a deliberate click.
                    .keyboardShortcut(direct == 0 ? .defaultAction : nil)
            }
        }
        .padding(28)
        .frame(width: 520)
    }
}

extension CleanItem {
    /// On its own, "node_modules" does not say which worktree it is from.
    var fullName: String { parentID.map { "\(($0 as NSString).lastPathComponent)/\(name)" } ?? name }
}

// MARK: Rows

struct Tick: View {
    let isOn: Bool
    /// Some of what it stands for is ticked, some is not.
    var isMixed = false
    var enabled = true
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isOn ? palette.glaze : .clear)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isOn ? palette.mark(scheme).opacity(0.6) : .primary.opacity(enabled ? 0.28 : 0.10), lineWidth: 1.2)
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
    func body(content: Content) -> some View {
        content
            .background(.primary.opacity(hovering ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 8)
    }
}

struct RevealButton: View {
    let url: URL
    var body: some View {
        Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).frame(width: 26, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.soft)
        .help(tr("Finderʼda körsatiş"))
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
            VStack(alignment: .leading, spacing: 2) {
                Text(nested ? item.name : item.fullName).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                NoteLine(item: item)
            }
            Spacer(minLength: 12)
            if !item.skipsTrash { RevealButton(url: item.url).opacity(hovering ? 1 : 0) }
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
        .modifier(RowBackground(hovering: hovering))
        .onHover { hovering = $0 }
        .onTapGesture { model.toggle(item) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.toggle(item) }
    }
}

struct NoteLine: View {
    let item: CleanItem
    var body: some View {
        // Large files are always the person's choice, so a warning on every row would say nothing.
        let warns = item.verdict != .safe && item.kind != .largeFile
        Text(item.note.text)
            .font(.ui(.note))
            .foregroundStyle(warns ? AnyShapeStyle(Warn()) : AnyShapeStyle(.soft))
            .lineLimit(1)
            .truncationMode(.middle)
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
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let quick = group.quick
        let all = !quick.isEmpty && quick.allSatisfy { model.selection.contains($0.id) }
        HStack(spacing: 10) {
            Text(group.title.text).font(.ui(.body, .semibold))
            Text(tr("\(group.count) ta")).font(.ui(.note)).foregroundStyle(.soft)
            Spacer()
            if !quick.isEmpty {
                Button(all ? tr("Tanlovni oliş") : !group.sets.isEmpty ? tr("Ortiqçasini tanlaş") : quick.count == group.items.count ? tr("Hammasini tanlaş") : tr("Bexatarlarini tanlaş")) { model.toggleQuick(in: group) }
                    .buttonStyle(.words)
                    .font(.ui(.note))
            }
            Text(Format.size(group.size)).font(.ui(.body, .semibold, digits: true)).frame(minWidth: 84, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .frame(height: 46)
        .background(scheme == .dark ? Color(red: 0.090, green: 0.108, blue: 0.170) : Color(red: 0.975, green: 0.977, blue: 0.982))
    }
}

struct AppRow: View {
    let model: SectionModel
    let app: InstalledApp
    @State private var hovering = false
    @State private var open = false

    var body: some View {
        let on = model.selection.contains(app.app.id)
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
                if !app.leftovers.isEmpty {
                    Button { withAnimation(.snappy(duration: 0.28)) { open.toggle() } } label: {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                            .rotationEffect(.degrees(open ? 90 : 0)).frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(.soft).accessibilityLabel(tr("Qoldiqlarni körsatiş"))
                }
                Text(Format.size(app.total)).font(.ui(.body, .medium, digits: true)).frame(width: 84, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .frame(height: 60)
            .contentShape(Rectangle())
            .modifier(RowBackground(hovering: hovering))
            .onHover { hovering = $0 }
            .onTapGesture { model.toggle(app) }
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
                    .padding(.leading, 66).padding(.trailing, 20)
                    .frame(height: 38)
                    .contentShape(Rectangle())
                    .onTapGesture { model.toggle(item) }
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
        let ready = AppModel.safeParts.reduce(0) { $0 + app[$1].selectedSize }
        VStack(spacing: 0) {
            ResultsHeader(bytes: ready, caption: tr("kamida şunça joy bexatar böşaydi")) { app.scan(.home) }
            VStack(spacing: 0) {
                ForEach(AppModel.parts) { part in
                    HomeRow(model: app[part]) {
                        withAnimation(.spring(duration: 0.4, bounce: 0.12)) { app.current = part }
                    }
                    if part != AppModel.parts.last { Divider().padding(.horizontal, 24) }
                }
            }
            .modifier(Panel())
            Spacer(minLength: 0)
            CleanBar(count: AppModel.safeParts.reduce(0) { $0 + app[$1].selection.count }, bytes: ready,
                     direct: AppModel.safeParts.reduce(0) { $0 + app[$1].selected.count(where: \.skipsTrash) }) { asking = true }
        }
        .padding(.leading, 20)
        .padding(.trailing, 28)
        .padding(.bottom, 20)
        .confirmClean(isPresented: $asking, section: .home)
    }
}

struct HomeRow: View {
    let model: SectionModel
    let open: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    private var detail: String {
        if let notice = model.notice { return notice.text }
        switch model.section {
        case .agents: return tr("\(model.items.count { $0.parentID == nil }) ta topildi, \(Format.size(model.selectedSize)) bexatar tozalanadi")
        case .developer, .junk: return tr("\(model.items.count) ta papka, \(model.selection.count) tasi tanlandi")
        case .large: return tr("\(model.items.count) ta fayl, özingiz tanlaysiz")
        default: return tr("\(model.apps.count) ta ilova, özingiz tanlaysiz")
        }
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 16) {
                Image(systemName: model.section.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette(model.section.style).mark(scheme))
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.section.title).font(.ui(.lead, .semibold))
                    Text(detail).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1)
                }
                Spacer()
                BigSize(bytes: model.found, size: 24)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.faint)
                    .offset(x: hovering ? 3 : 0)
            }
            .padding(.horizontal, 24)
            .frame(minHeight: 76, maxHeight: 118)
            .background { Rectangle().fill(.primary.opacity(hovering ? 0.035 : 0)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.18), value: hovering)
    }
}
