import ChinniCore
import SwiftUI

/// The disk as a plate: every folder is a painted tile, free space is bare porcelain.
struct MapView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        GeometryReader { geo in
            let f = MapFrame(geo.size)
            ZStack(alignment: .topLeading) {
                MapHeader()
                    .padding(.leading, MapFrame.lead + 12)
                    .padding(.trailing, MapFrame.trail)
                    .frame(height: MapFrame.top - 38)
                    .offset(y: 32)
                MapPlate(model: app.map, radius: f.radius)
                    .frame(width: f.radius * 2, height: f.radius * 2)
                    .position(f.center)
                MapList(model: app.map)
                    .frame(width: f.list, height: geo.size.height - MapFrame.top - MapFrame.bottom)
                    .offset(x: geo.size.width - f.list - MapFrame.trail, y: MapFrame.top)
            }
        }
        // Escape climbs one folder up.
        .background {
            Button("") { app.map.goUp() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
    }
}

// MARK: Where we are

private struct MapHeader: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let map = app.map
        HStack(spacing: 2) {
            ForEach(crumbs(map.path)) { crumb in
                if crumb.id != 0 {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.faint)
                }
                CrumbButton(title: crumb.title, isLast: crumb.isLast) { map.go(to: crumb.node) }
                    .layoutPriority(crumb.isLast ? 1 : 0)
            }
            Spacer(minLength: 16)
            if map.isStale { Text(MapText.stale).font(.ui(.note)).foregroundStyle(.soft).padding(.trailing, 10) }
            Button(MapText.rescan) { app.scan(.map) }
                .buttonStyle(.words)
                .font(.ui(.body))
                .fixedSize()
        }
        .lineLimit(1)
        .animation(.snappy(duration: 0.3), value: map.path.count)
    }

    private struct Crumb: Identifiable { let id: Int; let title: String; let node: DiskNode; let isLast: Bool }
    /// A long way down keeps its two ends and folds the middle.
    private func crumbs(_ path: [DiskNode]) -> [Crumb] {
        path.enumerated().compactMap { i, node in
            let fromEnd = path.count - 1 - i
            if path.count > 5, i > 1, fromEnd > 1 { return i == path.count - 3 ? Crumb(id: i, title: "…", node: node, isLast: false) : nil }
            return Crumb(id: i, title: MapText.name(node), node: node, isLast: fromEnd == 0)
        }
    }
}

private struct CrumbButton: View {
    let title: String
    let isLast: Bool
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ui(.strong, isLast ? .semibold : .regular))
                .foregroundStyle(isLast || hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                .truncationMode(.middle)
                .padding(.horizontal, 7)
                .frame(height: 28)
                .background(.primary.opacity(hovering && !isLast ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isLast)
        .onHover { hovering = $0 }
    }
}

// MARK: The plate

/// Lettering and touch for the plate, which the renderer draws underneath.
private struct MapPlate: View {
    let model: MapModel
    let radius: CGFloat

    var body: some View {
        ZStack {
            if let focus = model.focus {
                Inscriptions(placed: model.placed, radius: radius)
                    .modifier(Settled(after: model.scene.duration * 0.62))
                    .id(model.scene.stamp)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.12))))
                MapHeart(model: model, focus: focus, radius: radius * CGFloat(MapScene.well))
                    .modifier(Settled(after: 0.55))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The plate is white in the dark room too.
        .environment(\.colorScheme, .light)
        .contentShape(Circle())
        .onContinuousHover { phase in
            let place: Placed? = if case .active(let p) = phase { tile(p) } else { nil }
            if model.hovered != place?.id { model.hovered = place?.id }
        }
        .pointerStyle(model.hoveredPlace.map { !$0.isTail && $0.node.canOpen } == true ? .link : nil)
        .gesture(SpatialTapGesture().onEnded { tap in
            if hypot(tap.location.x - radius, tap.location.y - radius) < radius * CGFloat(MapScene.well) { return model.goUp() }
            if let place = tile(tap.location), !place.isTail { model.open(place.node) }
        })
        .contextMenu {
            if let url = model.hoveredPlace?.node.url { Button(MapText.reveal) { NSWorkspace.shared.activateFileViewerSelecting([url]) } }
        }
        // The list beside it says and does the same for VoiceOver.
        .accessibilityHidden(true)
    }

    private func tile(_ p: CGPoint) -> Placed? {
        model.tile(at: CGPoint(x: (p.x - radius) / radius, y: (p.y - radius) / radius))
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

/// The middle of the plate names the folder we are in, or the one under the pointer.
private struct MapHeart: View {
    let model: MapModel
    let focus: DiskNode
    let radius: CGFloat

    var body: some View {
        let place = model.hoveredPlace, node = place?.node ?? focus
        let isDisk = node.kind == .disk
        let bytes = isDisk ? node.size - (node.children.first { $0.kind == .free }?.size ?? 0) : place?.isTail == true ? tail(place!) : node.size
        VStack(spacing: 1) {
            Text(place?.isTail == true ? "\(MapText.name(node)): …" : MapText.name(node))
                .font(.ui(.note, .semibold))
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .frame(maxWidth: radius * 1.5)
            BigSize(bytes: bytes, size: min(30, radius * 0.40))
            Text(caption(node, place: place, bytes: bytes))
                .font(.ui(.small))
                .foregroundStyle(.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: radius * 1.6)
        }
        .foregroundStyle(Color(red: 0.11, green: 0.14, blue: 0.20))
        .frame(width: radius * 2, height: radius * 2)
        .allowsHitTesting(false)
    }

    private func tail(_ p: Placed) -> Int64 {
        // What the thin end of a ring adds up to, from the share of the circle it covers.
        Int64((p.to - p.from) * Double(focus.size))
    }
    private func caption(_ node: DiskNode, place: Placed?, bytes: Int64) -> String {
        if node.kind == .disk { return MapText.used(of: Format.size(node.size)) }
        if node.kind == .free { return MapText.bare }
        if place != nil { return MapText.share(Double(bytes) / Double(max(1, focus.size))) }
        return MapText.files(node.count)
    }
}

/// Folder names written along their tiles, the way inscriptions run round old plates.
private struct Inscriptions: View {
    let placed: [Placed]
    let radius: CGFloat

    var body: some View {
        Canvas { context, _ in
            for p in placed where p.ring < 2 && !p.isTail {
                let ring = MapScene.rings[p.ring]
                let middle = CGFloat(ring.lowerBound + ring.upperBound) / 2 * radius
                let room = (p.to - p.from) * 2 * .pi * middle - 16
                guard room > 34 else { continue }
                let ink: Color = MapScene.isPale(p.color) ? Color(red: 0.05, green: 0.08, blue: 0.14) : .white
                let thick = CGFloat(ring.upperBound - ring.lowerBound) * radius
                let size = min(12.5, thick * 0.30)
                let turn = (p.from + p.to) / 2
                // The lower half reads from the outside, so no word stands on its head.
                let flips = turn > 0.25 && turn < 0.75
                let name = glyphs(MapText.name(p.node), .ui(fitting: size, .semibold), ink, room, context)
                let amount = glyphs(Format.size(p.node.size), .ui(fitting: size * 0.86), ink.opacity(0.9), room, context, mayCut: false)
                guard !name.isEmpty else { continue }
                let gap = size * 0.62
                write(name, turn: turn, radius: amount.isEmpty ? middle : middle + (flips ? -gap : gap), flips: flips, context)
                write(amount, turn: turn, radius: middle + (flips ? gap : -gap), flips: flips, context)
            }
        }
        .allowsHitTesting(false)
    }

    private typealias Glyph = (text: GraphicsContext.ResolvedText, width: CGFloat)
    private func glyphs(_ s: String, _ font: Font, _ ink: Color, _ room: CGFloat, _ context: GraphicsContext, mayCut: Bool = true) -> [Glyph] {
        func measure(_ c: String) -> Glyph {
            let t = context.resolve(Text(c).font(font).foregroundStyle(ink))
            return (t, t.measure(in: CGSize(width: 200, height: 100)).width)
        }
        var all = s.map { measure(String($0)) }
        guard all.reduce(0, { $0 + $1.width }) > room else { return all }
        guard mayCut else { return [] }
        let dots = measure("…")
        while !all.isEmpty, all.reduce(dots.width, { $0 + $1.width }) > room { all.removeLast() }
        return all.count < 3 ? [] : all + [dots]
    }

    private func write(_ glyphs: [Glyph], turn: Double, radius r: CGFloat, flips: Bool, _ context: GraphicsContext) {
        let way: CGFloat = flips ? -1 : 1
        var along = -glyphs.reduce(0) { $0 + $1.width } / 2
        for g in glyphs {
            let angle = turn * 2 * .pi + way * (along + g.width / 2) / r
            var c = context
            c.translateBy(x: radius + sin(angle) * r, y: radius - cos(angle) * r)
            c.rotate(by: .radians(angle + (flips ? .pi : 0)))
            c.draw(g.text, at: .zero, anchor: .center)
            along += g.width
        }
    }
}

// MARK: The list

private struct MapList: View {
    let model: MapModel
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            if let focus = model.focus {
                let rows = VStack(spacing: 0) {
                    ForEach(focus.children) { node in MapRow(model: model, node: node, whole: focus.size) }
                }
                .padding(.vertical, 8)
                // A short list hugs its rows and sits level with the middle of the plate.
                ViewThatFits(in: .vertical) {
                    rows
                    ScrollView { rows }
                }
                .id(focus.id)
                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.12)), removal: .opacity.animation(.easeOut(duration: 0.1))))
                if let section = model.cleaner(home: app.workspace.home) {
                    footer {
                        Text(MapText.cleanIn(section.title))
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.right").font(.system(size: 11, weight: .semibold))
                    } action: {
                        app.open(section, at: focus.path)
                    }
                } else if model.path.count == 1, app.asksForAccess, (model.map?.closed ?? 0) > 0 {
                    footer { Text(MapText.closed) } action: { AccessNote.openSettings() }
                }
            }
        }
        .modifier(Panel())
    }

    private func footer(@ViewBuilder _ label: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack { label() }
                .font(.ui(.note))
                .foregroundStyle(.soft)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.primary.opacity(0.035))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct MapRow: View {
    @Environment(\.colorScheme) private var scheme
    let model: MapModel
    let node: DiskNode
    let whole: Int64
    @State private var hovering = false

    var body: some View {
        let isLit = hovering || model.hovered == node.id
        HStack(spacing: 11) {
            swatch
            VStack(alignment: .leading, spacing: 1) {
                // A file's name is cut in the middle; Çinni's own words ("macOS and the rest") are worth a second line.
                Text(MapText.name(node)).font(.ui(.body, .medium)).lineLimit(node.url == nil ? 2 : 1).truncationMode(.middle).minimumScaleFactor(0.85)
                Text(MapText.share(Double(node.size) / Double(max(1, whole)))).font(.ui(.small, digits: true)).foregroundStyle(.soft)
            }
            Spacer(minLength: 6)
            if let url = node.url { RevealButton(url: url) }
            Text(Format.size(node.size)).font(.ui(.body, .medium, digits: true)).fixedSize()
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.faint)
                .opacity(node.canOpen ? 1 : 0)
                .offset(x: hovering ? 2 : 0)
        }
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
        .modifier(RowBackground(hovering: isLit))
        .onHover { inside in
            hovering = inside
            if inside { model.hovered = node.id } else if model.hovered == node.id { model.hovered = nil }
        }
        .onTapGesture { model.open(node) }
        .help(node.kind == .system ? MapText.systemHelp : node.kind == .shared ? MapText.sharedHelp : "")
        .animation(.easeOut(duration: 0.15), value: hovering)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(node.canOpen ? .isButton : [])
        .accessibilityAction { model.open(node) }
    }

    /// A small tile in the colour the folder has on the plate.
    private var swatch: some View {
        let c = model.color(of: node), shape = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
        return shape
            .fill(c.map(Color.init) ?? .primary.opacity(0.12))
            .overlay { shape.strokeBorder(scheme == .dark ? .white.opacity(0.40) : .black.opacity(node.kind == .free ? 0.18 : 0.08)) }
            .frame(width: 12, height: 12)
    }
}
