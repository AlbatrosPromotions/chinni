import ChinniCore
import SwiftUI

/// Blocks of ice on the shelf, and under them the projects that could join them.
struct FreezerView: View {
    @Environment(AppModel.self) private var app
    @State private var asking = false

    var body: some View {
        let f = app.freezer, m = app[.freezer]
        VStack(spacing: 0) {
            if f.inside.isEmpty, f.projects == nil {
                // Nobody has looked for projects yet, so there is no number to show.
                Text(tr("Muzda loyiha qolmadi")).display(32).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 50).padding(.bottom, 20).padding(.trailing, 230)
            } else {
                ResultsHeader(bytes: f.inside.isEmpty ? gain(f) : f.saved, caption: caption(f), rescan: f.projects == nil ? nil : { app.scan(.freezer) })
            }
            if !f.frozen.isEmpty { Shelf().padding(.bottom, 18) }
            if let projects = f.projects {
                if projects.isEmpty { nothing } else {
                    ScrollView {
                        LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                            ForEach(f.groups) { g in
                                SwiftUI.Section { ForEach(g.items) { ProjectRow(item: $0) } } header: { AgeHeader(group: g) }
                            }
                        }
                        .padding(.bottom, 8)
                    }
                    .modifier(Panel())
                    FreezeBar(picked: f.picked, isFree: !f.isBusy) { asking = true }
                }
            } else { invitation(m) }
        }
        .padding(.leading, 20)
        .padding(.trailing, 28)
        .padding(.bottom, 20)
        .animation(.spring(duration: 0.45, bounce: 0.1), value: f.frozen)
        .onAppear { f.reload(app.workspace) }
        .onDisappear { f.settled() }
        .sheet(isPresented: $asking) {
            FreezeSheet(items: f.picked) { asking = false; app.freezePicked() } cancel: { asking = false }
                .environment(\.palette, Palette(.freezer))
        }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["CHINNI_CONFIRM"] != nil { f.selection = Set((f.projects ?? []).filter { $0.blocked == nil && $0.age != .recent }.map(\.id)); asking = true } }
        #endif
    }

    /// What the long untouched ones would give, not everything there is.
    private func gain(_ f: FreezerModel) -> Int64 { (f.projects ?? []).filter { $0.blocked == nil && $0.age != .recent }.reduce(0) { $0 + $1.gain } }
    private func caption(_ f: FreezerModel) -> String {
        f.inside.isEmpty ? tr("eski loyihalar muzlatilsa, taxminan şunça joy böşaydi") : tr("qisqardi, \(f.inside.count) ta loyiha muzda")
    }

    private var nothing: some View {
        VStack(spacing: 8) {
            Text(tr("Muzlatadigan loyiha yöq")).display(26)
            Text(tr("Git yoki loyiha fayli bor, 5 MB dan katta papkalar qidirildi.")).font(.ui(13)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func invitation(_ m: SectionModel) -> some View {
        VStack(spacing: 0) {
            Text(tr("Yana qaysi loyihalar uxlab yotibdi?")).display(26)
            Text(m.notice?.text ?? tr("Uzoq vaqt oçilmaganlarini topib, qança joy böşaşini aytaman.")).font(.ui(13)).foregroundStyle(.secondary).padding(.top, 8)
            Button(tr("Tekşiriş")) { app.scan(.freezer) }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction).padding(.top, 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The ice in one row. What does not fit fades out at the edge, with a button there for those who have no trackpad.
private struct Shelf: View {
    @Environment(AppModel.self) private var app
    @State private var position = ScrollPosition()
    @State private var reach = Reach()
    struct Reach: Equatable { var x = 0.0, left = false, right = false, page = 0.0 }

    var body: some View {
        let f = app.freezer
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(f.frozen) { IceCard(item: $0, fate: f.fates[$0.id], isFresh: f.fresh.contains($0.id), isFree: !f.isBusy).transition(.opacity.combined(with: .scale(scale: 0.94))) }
            }
            .padding(.horizontal, Self.air)
            .padding(.top, Self.air)
            .padding(.bottom, 26)
        }
        .scrollIndicators(.never)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Reach.self) { g in
            let x = g.contentOffset.x, end = g.contentSize.width - g.containerSize.width
            return Reach(x: x, left: x > 4, right: x < end - 4, page: max(240, g.containerSize.width - 240))
        } action: { reach = $1 }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(reach.left ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing).frame(width: 56)
                Color.black
                LinearGradient(colors: [.black, .black.opacity(reach.right ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: 56)
            }
        }
        .overlay(alignment: .leading) { arrow("chevron.left", tr("Oldingilari"), shown: reach.left, by: -reach.page) }
        .overlay(alignment: .trailing) { arrow("chevron.right", tr("Keyingilari"), shown: reach.right, by: reach.page) }
        .animation(.easeOut(duration: 0.2), value: reach.left)
        .animation(.easeOut(duration: 0.2), value: reach.right)
        .frame(height: IceCard.size.height + Self.air + 26)
        // The shadows need room beside the cards, the first card still stands in line with the panel.
        .padding(.horizontal, -Self.air)
        .padding(.top, 4 - Self.air)
    }
    private static let air = 16.0

    private func arrow(_ symbol: String, _ title: String, shown: Bool, by step: Double) -> some View {
        Button { withAnimation(.spring(duration: 0.5, bounce: 0.05)) { position.scrollTo(x: max(0, reach.x + step)) } } label: {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold)).frame(width: 34, height: 34).background(.regularMaterial, in: Circle())
                .overlay { Circle().strokeBorder(.primary.opacity(0.10)) }.shadow(color: .black.opacity(0.16), radius: 6, y: 3).contentShape(Circle())
        }
        .buttonStyle(.plain).help(title).accessibilityLabel(title)
        .padding(.horizontal, 10).padding(.bottom, 26 - Self.air)
        .opacity(shown ? 1 : 0).allowsHitTesting(shown).accessibilityHidden(!shown)
    }
}

private struct AgeHeader: View {
    let group: FreezerModel.Group
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let free = group.items.filter { $0.blocked == nil }, all = !free.isEmpty && free.allSatisfy { app.freezer.selection.contains($0.id) }
        HStack(spacing: 10) {
            Text(group.id.title.text).font(.ui(13, .semibold))
            Text(tr("\(group.items.count) ta")).font(.ui(12)).foregroundStyle(.secondary)
            Spacer()
            // What is in use lately is chosen one by one.
            if group.id != .recent, !free.isEmpty {
                Button(all ? tr("Tanlovni oliş") : tr("Hammasini tanlaş")) { app.freezer.toggle(group) }.buttonStyle(.plain).font(.ui(12)).foregroundStyle(.secondary)
            }
            Text(Format.size(group.items.reduce(0) { $0 + $1.size })).font(.ui(13, .semibold, digits: true)).frame(minWidth: 72, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .frame(height: 42)
        .background(scheme == .dark ? Color(red: 0.090, green: 0.108, blue: 0.170) : Color(red: 0.975, green: 0.977, blue: 0.982))
    }
}

private struct ProjectRow: View {
    let item: OldProject
    @Environment(AppModel.self) private var app
    @State private var hovering = false

    var body: some View {
        let on = app.freezer.selection.contains(item.id)
        HStack(spacing: 13) {
            Tick(isOn: on, enabled: item.blocked == nil)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.ui(13, .medium)).lineLimit(1).truncationMode(.middle)
                Text(item.blocked?.text ?? [item.kind, item.place].compactMap { $0 }.joined(separator: " · "))
                    .font(.ui(12)).foregroundStyle(item.blocked == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Warn())).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 12)
            RevealButton(url: item.url).opacity(hovering ? 1 : 0)
            if let ago = Format.ago(item.lastUsed) { Text(ago).font(.ui(12)).foregroundStyle(.secondary).lineLimit(1).fixedSize().frame(minWidth: 84, alignment: .trailing) }
            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.size(item.size)).font(.ui(13, .medium, digits: true))
                if item.blocked == nil { Text(tr("muzda ~\(Format.size(item.frozenSize))")).font(.ui(11, digits: true)).foregroundStyle(.secondary) }
            }
            .lineLimit(1).fixedSize()
            .frame(minWidth: 104, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .contentShape(Rectangle())
        .modifier(RowBackground(hovering: hovering))
        .onHover { hovering = $0 }
        .onTapGesture { app.freezer.toggle(item) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { app.freezer.toggle(item) }
    }
}

private struct FreezeBar: View {
    let picked: [OldProject]
    let isFree: Bool
    let action: () -> Void
    @Environment(AppModel.self) private var app
    var body: some View {
        let gain = picked.reduce(0) { $0 + $1.gain }, need = picked.reduce(0) { $0 + $1.frozenSize } + Freezer.reserve
        // The copy is written while the original is still there.
        let isTight = !picked.isEmpty && (app.disk?.free ?? .max) < need
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(picked.isEmpty ? tr("Heç narsa tanlanmagan") : tr("Taxminan \(Format.size(gain)) böşaydi")).font(.ui(14, .semibold, digits: true)).contentTransition(.numericText())
                Text(isTight ? tr("Avval \(Format.size(need)) böş joy kerak: nusxa asli turganda yoziladi") : tr("\(picked.count) ta loyiha, asli tekşiruvdan keyin Savatga köçadi"))
                    .font(.ui(12)).foregroundStyle(isTight ? AnyShapeStyle(Warn()) : AnyShapeStyle(.secondary))
                    .opacity(picked.isEmpty ? 0 : 1)
            }
            Spacer()
            Button(tr("Muzlatiş"), action: action).buttonStyle(GlazeButtonStyle()).disabled(picked.isEmpty || isTight || !isFree)
        }
        .animation(.snappy(duration: 0.25), value: gain)
        .padding(.horizontal, 6)
        .padding(.top, 16)
    }
}

/// Says what will happen to the originals before anything happens to them.
private struct FreezeSheet: View {
    let items: [OldProject]
    let confirm: () -> Void
    let cancel: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("\(items.count) ta loyiha muzlatilsinmi?")).display(24)
            VStack(alignment: .leading, spacing: 11) {
                stage("archivebox", tr("Loyiha siqilib, bitta faylga joylanadi: git tarixi, saqlanmagan işlar, ruxsatlar va havolalar bilan."))
                stage("checkmark.seal", tr("Fayl diskdan qayta öqiladi va asli bilan baytma-bayt soliştiriladi."))
                stage("trash", tr("Faqat hammasi mos kelsa, asli Savatga köçadi. Farq çiqsa, unga tegilmaydi."))
            }
            .padding(.top, 16)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { p in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.ui(13, .medium)).lineLimit(1).truncationMode(.middle)
                                Text(p.place).font(.ui(11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            if p.age == .recent { Text(tr("Yaqinda işlatilgan")).font(.ui(11)).foregroundStyle(Warn()) }
                            Text("\(Format.size(p.size)) → ~\(Format.size(p.frozenSize))").font(.ui(12, digits: true)).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                        }
                        .padding(.horizontal, 14).frame(height: 48)
                    }
                }
                .padding(.vertical, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(220, CGFloat(items.count) * 48 + 12))
            .background(.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.vertical, 18)
            HStack(spacing: 12) {
                Spacer()
                Button(tr("Bekor qiliş"), action: cancel).buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(tr("Muzlatiş"), action: confirm).buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 540)
    }
    private func stage(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(palette.mark(scheme)).frame(width: 20)
            Text(text).font(.ui(13)).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Under the plate while the ice closes over it.
struct FreezingView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let f = app.freezer
        UnderPlate {
            Text(f.current?.name ?? tr("Muzladi")).display(34).lineLimit(1).truncationMode(.middle).minimumScaleFactor(0.7).contentTransition(.opacity)
            Text(f.isStopping ? tr("Töxtatilmoqda") : what(f.step)).font(.ui(13)).foregroundStyle(.secondary).padding(.top, 8).contentTransition(.opacity).opacity(f.current == nil ? 0 : 1)
            HStack(spacing: 12) {
                GeometryReader { g in
                    Capsule().fill(.primary.opacity(0.10)).overlay(alignment: .leading) { Capsule().fill(Palette(.freezer).glaze.gradient).frame(width: max(4, g.size.width * f.share)) }
                }
                .frame(width: 230, height: 4)
                Text(f.share.formatted(.percent.precision(.fractionLength(0)).locale(Format.locale))).font(.ui(12, .medium, digits: true)).foregroundStyle(.secondary).frame(width: 44, alignment: .leading)
            }
            .padding(.top, 18)
            .padding(.leading, 44)
            Text(tr("\(f.count) tadan \(f.place)-loyiha")).font(.ui(12)).foregroundStyle(.secondary).padding(.top, 8).opacity(f.count > 1 && f.current != nil ? 1 : 0)
            Button(tr("Töxtatiş")) { f.stop() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction).disabled(f.isStopping).opacity(f.current == nil ? 0 : 1).padding(.top, 14)
        }
        .animation(.easeInOut(duration: 0.25), value: f.step)
        .animation(.easeInOut(duration: 0.25), value: f.current)
    }
    private func what(_ step: FreezeProgress.Step) -> String {
        switch step {
        case .looking: tr("Köz yugurtirilmoqda")
        case .pressing: tr("Siqilmoqda, asliga hali tegilmadi")
        case .checking: tr("Asli bilan soliştirilmoqda")
        case .laying, .done: tr("Asli Savatga köçmoqda")
        }
    }
}

/// The end of a freezing. The room comes back only when the originals leave the Trash too, and that is asked apart.
struct FrozenView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app
    @State private var asking = false

    var body: some View {
        let o = model.outcome, isBusy = app.freezer.isErasing, waiting = app.freezer.waiting(o)
        GeometryReader { geo in
            VStack(spacing: 0) {
                Text(title(o)).display(38)
                if !o.removed.isEmpty {
                    Text(summary(o, waiting)).font(.ui(14)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(3).padding(.top, 10)
                }
                HStack(spacing: 12) {
                    if !waiting.isEmpty {
                        Button(isBusy ? tr("Muz yana bir tekşirilmoqda") : tr("Joyni hozir böşatiş")) { asking = true }.buttonStyle(GlazeButtonStyle()).disabled(isBusy)
                        Button(tr("Savatda qoldiriş")) { app.finish(.freezer) }.buttonStyle(QuietButtonStyle()).disabled(isBusy)
                    } else {
                        Button(tr("Tayyor")) { app.finish(.freezer) }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.top, 24)
                if !o.failures.isEmpty { FailureList(failures: o.failures).padding(.top, 18) }
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.top, geo.size.height * 0.645)
        }
        .confirmationDialog(tr("\(Format.size(waiting.reduce(0) { $0 + $1.item.size })) butunlay öçirilsinmi?"), isPresented: $asking) {
            Button(tr("Butunlay öçiriş"), role: .destructive) { app.eraseOriginals() }
            Button(tr("Bekor qiliş"), role: .cancel) {}
        } message: {
            Text(tr("Savatdagi asl nusxalar öçadi, loyihalar muzda qoladi. Har bir muz avval yana bir marta tekşiriladi: buzuq çiqsa, uning asli öçirilmaydi. Savatdagi boşqa fayllaringizga tegilmaydi."))
        }
    }

    private func title(_ o: Outcome) -> String {
        if !o.removed.isEmpty { return tr("Muzda uyquga ketdi") }
        // Frozen, but its original could not be put back from the Trash: neither "done" nor "nothing happened".
        return app.freezer.fresh.isEmpty ? tr("Heç narsa muzlatilmadi") : tr("Bir narsaga qaraş kerak")
    }

    private func summary(_ o: Outcome, _ waiting: [Removed]) -> String {
        func pressed(_ list: [Removed]) -> Int64 { list.reduce(0) { n, r in if case .project(let f) = r.item.kind { n + f.archiveSize } else { n } } }
        let left = Set(waiting.map(\.item.id)), gone = o.removed.filter { !left.contains($0.item.id) }
        var parts = [tr("\(o.removed.count) ta loyiha: \(Format.size(o.bytes)) edi, muzda \(Format.size(pressed(o.removed))).")]
        if !gone.isEmpty { parts.append(tr("\(Format.size(gone.reduce(0) { $0 + $1.item.size } - pressed(gone))) joy böşadi.")) }
        if !waiting.isEmpty { parts.append(gone.isEmpty ? tr("Asli Savatda, joy Savatdan öçirilgaç böşaydi.") : tr("Qolganining asli Savatda turibdi.")) }
        return parts.joined(separator: " ")
    }
}
