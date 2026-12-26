import ChinniCore
import QuickLook
import SwiftUI

/// The things themselves, beside the cube or beside the one piece they are in. There is no card under them: they stand in the same room.
struct InsideList: View {
    let part: CubePart
    let list: InsideModel.List
    let at: CubeLayout
    @Environment(AppModel.self) private var app

    /// The left edge of the list. What is left of it belongs to the cube.
    static func left(_ width: CGFloat) -> CGFloat { max(292, width * 0.285) }
    private static let right: CGFloat = 26

    var body: some View {
        let groups = app.rows(part, list), ways = list == .all ? app.ways(part) : [], isLong = groups.reduce(0) { $0 + $1.count } > 3
        let left = Self.left(at.size.width), top = at.title + 44, bottom = at.button - 34
        VStack(spacing: 0) {
            if !ways.isEmpty, isLong || !app.inside.query.isEmpty || app.inside.way != .reason {
                Capsules(items: ways, chosen: app.inside.way, title: name) { way in withAnimation(.easeOut(duration: 0.2)) { app.inside.way = way; app.inside.folded = [] } }
                    .padding(.bottom, 10)
                    // Under the title, which stands in the middle of the window.
                    .offset(x: at.middle - (left + at.size.width - Self.right) / 2)
            }
            if list == .ice { IceShelf() } else {
                Columns(part: part, sections: part == .disk || part == .ice ? [] : app.lists(part), groups: groups)
                if groups.isEmpty { empty } else { rows(groups) }
            }
        }
        .frame(width: at.size.width - left - Self.right, height: bottom - top + 34, alignment: .top)
        .position(x: (left + at.size.width - Self.right) / 2, y: (top + bottom + 34) / 2)
        .modifier(Looks(sections: app.lists(part)))
    }

    private func name(_ way: InsideModel.Way) -> String {
        switch way { case .reason: tr("Sababi"); case .kind: tr("Turi"); case .age: tr("Eskiligi") }
    }
    private var empty: some View {
        Text(app.inside.query.isEmpty ? tr("Bu yerda heç narsa qolmadi") : tr("“\(app.inside.query)” topilmadi")).font(.ui(.strong)).foregroundStyle(.soft).padding(.top, 60)
    }

    @ViewBuilder private func rows(_ groups: [InsideGroup]) -> some View {
        if list == .reason(.copies), app.inside.query.isEmpty { CopiesList(model: app[.copies]).mask(Fade()) } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(groups) { g in
                        let isOpen = !app.inside.folded.contains(g.id)
                        if list == .all, part != .disk { GroupBar(group: g, isOpen: isOpen) }
                        if isOpen { InsideRows(group: g).padding(.leading, list == .all && part != .disk ? 20 : 0) }
                    }
                }
                // The last row can be brought above the button.
                .padding(.bottom, 64)
                .background(ThinScroller())
            }
            .modifier(KeyWalk(rows: { stops(groups) }, press: press, look: { id in app.lists(part).contains { app[$0].look(id) } }, fold: { id, on in app.lists(part).forEach { app[$0].unfold(id, on) } }))
            .mask(Fade())
            // Parted anew it starts at the top.
            .id(app.inside.way)
        }
    }

    private func stops(_ groups: [InsideGroup]) -> [KeyRow] {
        groups.filter { !app.inside.folded.contains($0.id) }.flatMap { g -> [KeyRow] in
            if !g.nodes.isEmpty { return g.nodes.filter(\.canOpen).map { KeyRow("\($0.id)") } }
            if !g.projects.isEmpty { return g.projects.filter { $0.blocked == nil }.map { KeyRow($0.id) } }
            return g.apps.isEmpty ? g.items.filter { $0.verdict != .blocked }.map { KeyRow($0.id) } : KeyRow.of(g.apps, in: app[g.section])
        }
    }
    private func press(_ id: String) {
        switch part {
        case .disk: if let node = app.map.things.first(where: { "\($0.id)" == id }) { LayerRow.open(node, in: app) }
        case .ice: app.freezer.projects?.first { $0.id == id }.map(app.freezer.toggle)
        // A file that is on both lists is ticked on the one it is shown on.
        default: app.lists(part).first { s in app[s].items.contains { $0.id == id } && !(s == .large && app[.copies].piles.contains { $0.items.contains { $0.id == id } }) }.map { app[$0].press(id) }
        }
    }
}

/// A file as macOS shows it on the space bar, from whichever list it is.
private struct Looks: ViewModifier {
    let sections: [Section]
    @Environment(AppModel.self) private var app
    func body(content: Content) -> some View {
        content.quickLookPreview(Binding(get: { sections.lazy.compactMap { app[$0].shown }.first }, set: { url in for s in sections { app[s].shown = s == sections.first { app[$0].shown != nil } ? url : nil } }))
    }
}

/// Rows go under at both ends instead of being cut off.
private struct Fade: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 70)
        }
    }
}

/// Apart from the list, so that a tick draws the rows it is on and not thousands of others.
private struct InsideRows: View {
    let group: InsideGroup
    @Environment(AppModel.self) private var app
    var body: some View {
        let model = app[group.section]
        if !group.nodes.isEmpty { ForEach(group.nodes) { LayerRow(node: $0) } }
        else if !group.projects.isEmpty { ForEach(group.projects) { ProjectRow(item: $0) } }
        else if !group.apps.isEmpty { ForEach(group.apps) { AppRow(model: model, app: $0) } }
        else { ForEach(group.items) { ItemRow(model: model, item: $0, nested: false) } }
    }
}

/// The names of the columns. A press on one puts the rows in its order.
private struct Columns: View {
    let part: CubePart
    let sections: [Section]
    let groups: [InsideGroup]
    @Environment(AppModel.self) private var app
    var body: some View {
        let orders = sections.first.map(ListOrder.of) ?? []
        VStack(spacing: 6) {
            HStack(spacing: 13) {
                if groups.contains(where: { !$0.quick.isEmpty }) { MasterTick(groups: groups) }
                word(tr("Nomi"), orders.contains(.name) ? .name : nil)
                Spacer()
                if part == .apps || part == .ice || orders.contains(.date) { word(part == .ice ? tr("Işlatilgan") : tr("Oçilgan"), orders.contains(.date) ? .date : nil).frame(minWidth: 84, alignment: .trailing) }
                word(tr("Hajmi"), orders.contains(.size) ? .size : nil).frame(width: part == .ice ? 130 : 84, alignment: .trailing)
            }
            .font(.ui(.note))
            .padding(.leading, 20)
            .padding(.trailing, 20)
            Rectangle().fill(CubeInk.soft).opacity(0.18).frame(height: 1).padding(.horizontal, 8)
        }
    }
    @ViewBuilder private func word(_ title: String, _ order: ListOrder?) -> some View {
        if let order, let now = sections.first.map({ app[$0].order }) {
            Button { for s in sections where ListOrder.of(s).contains(order) { app[s].order = order } } label: {
                HStack(spacing: 3) {
                    Text(title)
                    if now == order { Image(systemName: order == .name ? "arrow.up" : "arrow.down").font(.system(size: 9, weight: .bold)) }
                }
                .foregroundStyle(now == order ? CubeInk.strong : CubeInk.soft)
                .frame(height: 20)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(order.title)
            .accessibilityLabel(order.title)
            .accessibilityAddTraits(now == order ? .isSelected : [])
        } else { Text(title).foregroundStyle(CubeInk.soft).frame(height: 20) }
    }
}

/// Everything that is shown and has a reason to go.
private struct MasterTick: View {
    let groups: [InsideGroup]
    @Environment(AppModel.self) private var app
    var body: some View {
        let all = groups.reduce(0) { $0 + $1.quick.count }, on = groups.reduce(0) { n, g in n + g.quick.count { app.ticks(g).contains($0) } }
        Button { for g in groups where !g.quick.isEmpty { app.tick(g, on != all) } } label: { Tick(isOn: on > 0, isMixed: on > 0 && on < all).padding(4).contentShape(Rectangle()) }
            .buttonStyle(.plain).padding(-4)
            .accessibilityLabel(on == all ? tr("Belgini oliş") : tr("Hammasini tanlaş"))
    }
}

private extension AppModel {
    func ticks(_ g: InsideGroup) -> Set<String> { g.section == .freezer ? freezer.selection : self[g.section].selection }
    /// All of it or none.
    func tick(_ g: InsideGroup, _ on: Bool) {
        if g.section == .freezer {
            if on { freezer.selection.formUnion(g.quick) } else { freezer.selection.subtract(g.quick) }
        } else { self[g.section].tick(g.quick, on) }
    }
}

/// The head of a group: its tick, its name, how many and how much.
struct GroupBar: View {
    let group: InsideGroup
    let isOpen: Bool
    @Environment(AppModel.self) private var app

    var body: some View {
        let ticks = app.ticks(group)
        let on = group.quick.count { ticks.contains($0) }
        HStack(spacing: 13) {
            if group.quick.isEmpty { Color.clear.frame(width: 19, height: 19) } else {
                Button { app.tick(group, on != group.quick.count) } label: { Tick(isOn: on > 0, isMixed: on > 0 && on < group.quick.count).padding(4).contentShape(Rectangle()) }
                    .buttonStyle(.plain).padding(-4)
                    .accessibilityLabel(on == group.quick.count ? tr("Belgini oliş") : tr("Hammasini tanlaş"))
            }
            Button { withAnimation(.snappy(duration: 0.25)) { if isOpen { app.inside.folded.insert(group.id) } else { app.inside.folded.remove(group.id) } } } label: {
                HStack(spacing: 9) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(CubeInk.soft).rotationEffect(.degrees(isOpen ? 90 : 0)).frame(width: 12)
                    Text(group.title).font(.ui(.body, .semibold)).foregroundStyle(CubeInk.strong)
                    Text(tr("\(group.count) ta")).font(.ui(.note)).foregroundStyle(.soft)
                    Spacer()
                    Text(Format.size(group.size)).font(.ui(.body, .semibold, digits: true)).foregroundStyle(CubeInk.strong)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 20)
        .frame(height: 48)
    }
}

/// A bar that shows itself only while the list moves. With a mouse macOS would draw a white track over the room.
struct ThinScroller: NSViewRepresentable {
    final class Finder: NSView {
        override func viewDidMoveToWindow() { DispatchQueue.main.async { [weak self] in self?.thin() } }
        override func layout() { super.layout(); thin() }
        private func thin() { if let s = enclosingScrollView, s.scrollerStyle != .overlay { s.scrollerStyle = .overlay } }
    }
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) {}
}

/// A folder of the disk. Nothing is ticked here: a press leads into it.
private struct LayerRow: View {
    let node: DiskNode
    @Environment(AppModel.self) private var app
    @State private var hovering = false

    static func open(_ node: DiskNode, in app: AppModel) {
        guard node.canOpen else { return }
        withAnimation(.easeInOut(duration: 0.35)) { app.inside.show(nil); app.map.open(node) }
    }

    /// Where it lies too: the disk and the home folder each have a Library.
    private var about: String {
        if node.kind == .system { return MapText.systemHelp }
        if node.kind == .shared { return MapText.sharedHelp }
        let share = MapText.share(Double(node.size) / Double(max(1, app.map.focus?.size ?? 1)))
        guard app.map.isAtTop, let folder = node.url?.deletingLastPathComponent().path else { return share }
        return share + ", " + (folder == app.workspace.home.path ? "~" : folder)
    }

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: node.canOpen ? "folder" : node.kind == .file ? "doc" : "circle.dotted").font(.system(size: 14, weight: .medium)).foregroundStyle(CubeInk.mark).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(MapText.name(node)).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                Text(about).font(.ui(.note, digits: true)).foregroundStyle(.soft).lineLimit(1)
            }
            Spacer(minLength: 12)
            if let url = node.url { RevealButton(url: url) }
            Text(Format.size(node.size)).font(.ui(.body, .medium, digits: true)).frame(width: 84, alignment: .trailing)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.faint).opacity(node.canOpen ? 1 : 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .contentShape(Rectangle())
        .modifier(RowBackground(hovering: hovering && node.canOpen, id: "\(node.id)"))
        .onHover { hovering = $0 }
        .onTapGesture { Self.open(node, in: app) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(node.canOpen ? .isButton : [])
        .accessibilityAction { Self.open(node, in: app) }
    }
}

/// What lies in the freezer, each project in its own block of ice.
private struct IceShelf: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let f = app.freezer, query = app.inside.query
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: IceCard.size.width), spacing: 16)], alignment: .leading, spacing: 18) {
                ForEach(f.frozen.filter { query.isEmpty || $0.name.localizedStandardContains(query) }) { IceCard(item: $0, fate: f.fates[$0.id], isFresh: f.fresh.contains($0.id), isFree: !f.isBusy) }
            }
            .padding(.horizontal, 12)
            .padding(.top, 14)
            .padding(.bottom, 64)
            .background(ThinScroller())
        }
        .mask(Fade())
        .onAppear { f.reload(app.workspace, keepingBack: true) }
        .onDisappear { f.settled() }
    }
}
