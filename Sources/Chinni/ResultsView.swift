import ChinniCore
import SwiftUI

struct ResultsHeader: View {
    let bytes: Int64
    let caption: String
    let rescan: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BigSize(bytes: bytes, size: 50)
            HStack(spacing: 14) {
                Text(caption).font(.system(size: 13)).foregroundStyle(.secondary)
                Button("Qayta tekshirish", action: rescan)
                    .buttonStyle(.link)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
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

    var body: some View {
        VStack(spacing: 0) {
            ResultsHeader(bytes: model.found, caption: "\(model.section == .apps ? model.apps.count : model.items.count { $0.parentID == nil }) ta topildi") { app.scan(model.section) }
            if model.items.isEmpty {
                EmptyResult(notice: model.notice)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        if model.section == .apps {
                            ForEach(model.apps) { AppRow(model: model, app: $0) }
                        } else {
                            ForEach(model.groups) { group in
                                SwiftUI.Section {
                                    ForEach(group.items) { ItemRow(model: model, item: $0) }
                                } header: { GroupHeader(model: model, group: group) }
                            }
                        }
                    }
                    .padding(.bottom, 8)
                }
                .modifier(Panel())
                CleanBar(count: model.selection.count, bytes: model.selectedSize) { asking = true }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 28)
        .padding(.bottom, 20)
        .confirmClean(isPresented: $asking, section: model.section)
    }
}

struct EmptyResult: View {
    let notice: String?
    var body: some View {
        VStack(spacing: 8) {
            Text(notice == nil ? "Bu yer allaqachon toza" : "Tekshirib boʻlmadi").font(.display(26))
            if let notice { Text(notice).font(.system(size: 13)).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CleanBar: View {
    let count: Int
    let bytes: Int64
    let action: () -> Void
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(count == 0 ? "Hech narsa tanlanmagan" : "\(Format.size(bytes)) tanlandi")
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
                    .contentTransition(.numericText())
                Text("\(count) ta, avval Savatga koʻchadi").font(.system(size: 12)).foregroundStyle(.secondary)
                    .opacity(count == 0 ? 0 : 1)
            }
            Spacer()
            Button("Tozalash", action: action).buttonStyle(GlazeButtonStyle()).disabled(count == 0)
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
            ConfirmSheet(items: app.pending(section).sorted { ($0.verdict, $1.size) > ($1.verdict, $0.size) }) {
                isPresented = false
                app.clean(section)
            } cancel: { isPresented = false }
            .environment(\.palette, Palette(section.style))
        }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["CHINNI_CONFIRM"] != nil { isPresented = true } }
        #endif
    }
}

/// Shows exactly what will move, risky things first.
struct ConfirmSheet: View {
    let items: [CleanItem]
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        let risky = items.filter { $0.verdict == .review }.count
        VStack(alignment: .leading, spacing: 0) {
            Text("\(Format.size(items.reduce(0) { $0 + $1.size })) Savatga koʻchirilsinmi?").font(.display(24))
            Text(risky == 0 ? "Hammasi qayta yaratiladi yoki serverda saqlangan."
                 : "\(risky) tasini oʻzingiz tanladingiz. Ularni yana bir koʻrib chiqing.")
                .font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 6)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                // On its own, "node_modules" does not say which worktree it is from.
                                Text(item.parentID.map { "\(($0 as NSString).lastPathComponent)/\(item.name)" } ?? item.name)
                                    .font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                                Text(item.note).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            if item.verdict == .review {
                                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).accessibilityLabel("Diqqat")
                            }
                            Text(Format.size(item.size)).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(height: 260)
            .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.vertical, 18)
            HStack(spacing: 12) {
                Spacer()
                Button("Bekor qilish", action: cancel).buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Savatga koʻchirish", action: confirm).buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 520)
    }
}

// MARK: Rows

struct Tick: View {
    let isOn: Bool
    var enabled = true
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isOn ? palette.glaze : .clear)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isOn ? palette.mark(scheme).opacity(0.6) : .primary.opacity(enabled ? 0.28 : 0.10), lineWidth: 1.2)
            Image(systemName: enabled ? "checkmark" : "lock.fill")
                .font(.system(size: enabled ? 10 : 8, weight: .bold))
                .foregroundStyle(enabled ? AnyShapeStyle(.white) : AnyShapeStyle(.tertiary))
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
        .foregroundStyle(.secondary)
        .help("Finderʼda koʻrsatish")
    }
}

struct ItemRow: View {
    let model: SectionModel
    let item: CleanItem
    @State private var hovering = false

    var body: some View {
        let on = model.selection.contains(item.id)
        HStack(spacing: 13) {
            Tick(isOn: on, enabled: item.verdict != .blocked)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                NoteLine(item: item)
            }
            Spacer(minLength: 12)
            RevealButton(url: item.url).opacity(hovering ? 1 : 0)
            if let ago = Format.ago(item.lastUsed) {
                Text(ago).font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 84, alignment: .trailing)
            }
            Text(Format.size(item.size)).font(.system(size: 13, weight: .medium).monospacedDigit()).frame(width: 72, alignment: .trailing)
        }
        // Caches sit under the worktree they belong to.
        .padding(.leading, item.parentID == nil ? 12 : 44)
        .padding(.trailing, 12)
        .frame(height: item.parentID == nil ? 50 : 44)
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
        Text(item.note)
            .font(.system(size: 12))
            .foregroundStyle(warns ? AnyShapeStyle(Warn()) : AnyShapeStyle(.secondary))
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
        let safe = group.items.filter { $0.verdict == .safe }
        let all = !safe.isEmpty && safe.allSatisfy { model.selection.contains($0.id) }
        HStack(spacing: 10) {
            Text(group.title).font(.system(size: 13, weight: .semibold))
            Text("\(group.items.count { $0.parentID == nil }) ta").font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            if !safe.isEmpty {
                Button(all ? "Tanlovni olish" : "Bexatarlarini tanlash") { model.toggleSafe(in: group) }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Text(Format.size(group.size)).font(.system(size: 13, weight: .semibold).monospacedDigit()).frame(minWidth: 72, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .frame(height: 42)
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
                    Text(app.app.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Text(app.app.verdict == .blocked ? app.app.note : app.leftovers.isEmpty ? "Qoldiq topilmadi" : "\(app.leftovers.count) ta qoldiq, \(Format.size(app.total - app.app.size))")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                if !app.leftovers.isEmpty {
                    Button { withAnimation(.snappy(duration: 0.28)) { open.toggle() } } label: {
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                            .rotationEffect(.degrees(open ? 90 : 0)).frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Qoldiqlarni koʻrsatish")
                }
                Text(Format.size(app.total)).font(.system(size: 13, weight: .medium).monospacedDigit()).frame(width: 72, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .frame(height: 54)
            .contentShape(Rectangle())
            .modifier(RowBackground(hovering: hovering))
            .onHover { hovering = $0 }
            .onTapGesture { model.toggle(app) }
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            if open {
                ForEach(app.leftovers) { item in
                    HStack(spacing: 10) {
                        Tick(isOn: model.selection.contains(item.id), enabled: item.verdict != .blocked)
                        Text(item.name).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                        Text(item.note).font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        Text(Format.size(item.size)).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.leading, 66).padding(.trailing, 20)
                    .frame(height: 32)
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
        let ready = app[.worktrees].selectedSize + app[.junk].selectedSize
        VStack(spacing: 0) {
            ResultsHeader(bytes: ready, caption: "kamida shuncha joy bexatar boʻshaydi") { app.scan(.home) }
            VStack(spacing: 0) {
                ForEach(AppModel.parts) { part in
                    HomeRow(model: app[part]) {
                        withAnimation(.spring(duration: 0.4, bounce: 0.12)) { app.current = part }
                    }
                    if part != .apps { Divider().padding(.horizontal, 24) }
                }
            }
            .modifier(Panel())
            Spacer(minLength: 0)
            CleanBar(count: app[.worktrees].selection.count + app[.junk].selection.count, bytes: ready) { asking = true }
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
        if let notice = model.notice { return notice }
        switch model.section {
        case .worktrees: return "\(model.items.count { $0.parentID == nil }) ta topildi, \(Format.size(model.selectedSize)) bexatar tozalanadi"
        case .junk: return "\(model.items.count) ta papka, \(model.selection.count) tasi tanlandi"
        case .large: return "\(model.items.count) ta fayl, oʻzingiz tanlaysiz"
        default: return "\(model.apps.count) ta ilova, oʻzingiz tanlaysiz"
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
                    Text(model.section == .worktrees ? "Claude worktreeʼlari" : model.section.title).font(.system(size: 15, weight: .semibold))
                    Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                BigSize(bytes: model.found, size: 24)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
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
