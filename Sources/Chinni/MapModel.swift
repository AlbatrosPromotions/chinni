import ChinniCore
import Observation
import SwiftUI

/// Everything the map says, in one place.
enum MapText {
    static var disk: String { tr("Disk") }
    static var home: String { tr("Uy papkasi") }
    static var system: String { tr("macOS va boşqalar") }
    static var shared: String { tr("Umumiy nusxalar") }
    static var free: String { tr("Böş joy") }
    static func small(_ count: Int) -> String { tr("\(count.formatted(.number.locale(Format.locale))) ta mayda narsa") }
    static func files(_ count: Int) -> String { tr("\(count.formatted(.number.locale(Format.locale))) ta fayl") }
    static func used(of total: String) -> String { tr("band, jami \(total)") }
    static var bare: String { tr("oq çinni, hali böş") }
    static var open: String { tr("Oçiş uçun bosing") }
    static var back: String { tr("Orqaga") }
    static var rescan: String { tr("Qayta tekşiriş") }
    static var stale: String { tr("Tozalaşdan oldingi holat") }
    static var reveal: String { tr("Finderʼda körsatiş") }
    static var systemHelp: String { tr("macOS, uning vaqtinçalik fayllari va oçib bölmaydigan papkalar") }
    static var sharedHelp: String { tr("Bir neça nusxa birga işlatadigan joy. Barça nusxalari öçirilsagina böşaydi") }
    static var closed: String { tr("Töliq disk ruxsati berilsa, yana köproq papka körinadi.") }
    static func cleanIn(_ section: String) -> String { tr("Bu yerni “\(section)” bölimida bexatar tozalaş mumkin") }
    static func share(_ part: Double) -> String {
        part < 0.01 ? "<1%" : "\(Int((part * 100).rounded()))%"
    }

    static func name(_ node: DiskNode) -> String {
        switch node.kind {
        case .disk: disk
        case .home: home
        case .system: system
        case .shared: shared
        case .free: free
        case .small: small(node.count)
        case .folder, .file: node.name
        }
    }
}

/// Where the plate and the list go. The renderer and the views both ask here, so they always agree.
struct MapFrame {
    static let top: CGFloat = 92, bottom: CGFloat = 24, lead: CGFloat = 20, trail: CGFloat = 28, gap: CGFloat = 26
    let list: CGFloat
    let radius: CGFloat
    let center: CGPoint

    init(_ size: CGSize) {
        list = min(340, max(262, size.width * 0.34))
        let left = size.width - list - Self.lead - Self.trail - Self.gap, high = size.height - Self.top - Self.bottom
        radius = max(60, min(left, high) / 2)
        center = CGPoint(x: Self.lead + left / 2, y: Self.top + high / 2)
    }
}

/// A folder's place on the plate while some folder is in the middle. Angles are turns from the top.
struct Placed: Equatable {
    let node: DiskNode
    /// Set when this tile stands for everything too thin to draw inside that folder.
    let isTail: Bool
    let ring: Int
    let from: Double, to: Double
    let color: SIMD3<Float>

    var id: Int { isTail ? -1 - node.id : node.id }
    static func == (a: Placed, b: Placed) -> Bool { a.node === b.node && a.isTail == b.isTail && a.ring == b.ring }

    func tile(ring: Int? = nil, from: Double? = nil, to: Double? = nil, visible: Bool = true) -> MapTile {
        let ring = ring ?? self.ring, rings = MapScene.rings
        // Folders on their way in or out shrink into the middle or onto the rim.
        let radii = ring < 0 ? MapScene.well...MapScene.well : ring >= rings.count ? rings.last!.upperBound...rings.last!.upperBound : rings[ring]
        return MapTile(id: id, from: Float(from ?? self.from), to: Float(to ?? self.to), inner: radii.lowerBound, outer: radii.upperBound,
                       color: color, alpha: visible && rings.indices.contains(ring) && node.kind != .free ? 1 : 0)
    }
}

@MainActor @Observable
final class MapModel {
    private(set) var map: DiskMap?
    /// From the disk down to the folder in the middle.
    private(set) var path: [DiskNode] = []
    private(set) var placed: [Placed] = []
    private(set) var scene = MapScene.ornament
    /// The tile under the pointer, or the one whose row is.
    var hovered: Int?
    /// Something was cleaned since the disk was read.
    var isStale = false
    @ObservationIgnored private var stamp = 0

    var isEmpty: Bool { map == nil }
    var focus: DiskNode? { path.last }
    var lit: Set<Int> { hovered.map { [$0] } ?? [] }
    var hoveredPlace: Placed? { hovered.flatMap { id in placed.first { $0.id == id } } }

    func show(_ map: DiskMap) {
        self.map = map
        isStale = false
        hovered = nil
        path = [map.root]
        placed = Self.place(map.root)
        // The first picture opens like a fan from the top of the plate.
        let tiles = placed.map { $0.tile() }
        paint(from: placed.map { $0.tile(from: 0, to: 0, visible: false) }, to: tiles, duration: 1.25)
    }

    func open(_ node: DiskNode) {
        guard let focus, node.canOpen, node !== focus, let steps = Self.steps(from: focus, to: node) else { return }
        move(to: path + steps, inward: true)
    }
    func goUp() { if path.count > 1 { move(to: path.dropLast(), inward: false) } }
    func go(to node: DiskNode) {
        guard let i = path.firstIndex(where: { $0 === node }), i < path.count - 1 else { return }
        move(to: Array(path[...i]), inward: false)
    }

    private func paint(from start: [MapTile], to tiles: [MapTile], duration: Double) {
        stamp += 1
        scene = MapScene(stamp: stamp, start: start, tiles: tiles, duration: duration)
    }

    /// Both pictures are the same circle seen from two heights, so every tile has a place in either.
    private func move(to next: [DiskNode], inward: Bool) {
        let old = placed, new = Self.place(next.last!)
        let upper = inward ? path : next, lower = inward ? next : path
        let depth = lower.count - upper.count
        var low = 0.0, width = 1.0
        for (outer, inner) in zip(lower[(upper.count - 1)...], lower[upper.count...]) {
            let before = outer.children.prefix { $0 !== inner }.reduce(Int64(0)) { $0 + $1.size }
            low += width * Double(before) / Double(max(1, outer.size))
            width *= Double(inner.size) / Double(max(1, outer.size))
        }
        func fromAbove(_ p: Placed) -> MapTile {  // a tile of the lower picture, seen in the upper one
            p.tile(ring: p.ring + depth, from: low + p.from * width, to: low + p.to * width)
        }
        func fromBelow(_ p: Placed) -> MapTile {  // a tile of the upper picture, seen in the lower one
            func at(_ x: Double) -> Double { min(1, max(0, (x - low) / max(width, 1e-12))) }
            let from = at(p.from), to = at(p.to)
            return p.tile(ring: p.ring - depth, from: from, to: to, visible: to - from > 1e-6)
        }
        let other = inward ? fromAbove : fromBelow, back = inward ? fromBelow : fromAbove
        let staying = Set(new.map(\.id))
        let leaving = old.filter { !staying.contains($0.id) }
        func faded(_ t: MapTile) -> MapTile { var t = t; t.alpha = 0; return t }
        path = next
        placed = new
        hovered = nil
        paint(from: new.map(other) + leaving.map { $0.tile() }, to: new.map { $0.tile() } + leaving.map { faded(back($0)) }, duration: 0.85)
    }

    private static func steps(from: DiskNode, to: DiskNode) -> [DiskNode]? {
        if from === to { return [] }
        for child in from.children {
            // Folders hold what is inside them, so only one branch can lead there.
            if child === to { return [child] }
            if !to.path.isEmpty, child.path.isEmpty || to.path.hasPrefix(child.path + "/"), let rest = steps(from: child, to: to) { return [child] + rest }
        }
        return nil
    }

    // MARK: Laying out

    /// Thinner than this and a tile is only a scratch.
    private static let thinnest = 0.0028
    /// A folder that is nearly everything gets plain ink, so the colours can tell its contents apart.
    private static let trunk = 0.6

    static func place(_ focus: DiskNode) -> [Placed] {
        var out: [Placed] = []
        func tint(_ c: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { c + (MapScene.porcelain - c) * t }

        func fill(_ node: DiskNode, ring: Int, from: Double, to: Double, family: SIMD3<Float>?, depth: Int) {
            guard ring < MapScene.rings.count, node.size > 0 else { return }
            let hasTrunk = ring == 0 && node.children.contains { $0.canOpen && Double($0.size) > trunk * Double(node.size) }
            var at = from, plain = 0
            for (i, child) in node.children.enumerated() {
                let span = (to - from) * Double(child.size) / Double(node.size)
                if span < thinnest, node.kind != .disk {
                    if to - at >= thinnest { out.append(Placed(node: node, isTail: true, ring: ring, from: at, to: to, color: tint(family ?? MapScene.clay, 0.62))) }
                    return
                }
                defer { at += span }
                let isTrunk = hasTrunk && Double(child.size) > trunk * Double(node.size)
                let color: SIMD3<Float>
                switch child.kind {
                case .system, .shared, .small: color = tint(MapScene.clay, (child.kind == .shared ? 0.08 : 0.30) + 0.12 * Float(depth))
                case .free: color = MapScene.porcelain
                default:
                    if let family { color = tint(family, [0, 0.26, 0.46, 0.60][min(3, depth)] + (i % 2 == 0 ? 0 : 0.07)) }
                    else if isTrunk { color = MapScene.ink }
                    else if !hasTrunk, i < MapScene.glazes.count { color = MapScene.glazes[i] }
                    else { color = tint(MapScene.ink, 0.30 + 0.12 * Float(plain % 3)); plain += 1 }
                }
                out.append(Placed(node: child, isTail: false, ring: ring, from: at, to: at + span, color: color))
                fill(child, ring: ring + 1, from: at, to: at + span, family: isTrunk ? nil : family ?? color, depth: isTrunk ? 0 : depth + 1)
            }
        }
        fill(focus, ring: 0, from: 0, to: 1, family: nil, depth: 0)
        return out
    }

    /// The tile at a point of the plate, given in plate radii with y down.
    func tile(at p: CGPoint) -> Placed? {
        let r = Float(hypot(p.x, p.y))
        guard let ring = MapScene.rings.firstIndex(where: { ($0.lowerBound - 0.006...$0.upperBound + 0.006).contains(r) }) else { return nil }
        var turn = atan2(p.x, -p.y) / (2 * .pi)
        if turn < 0 { turn += 1 }
        return placed.first { $0.ring == ring && $0.from <= turn && turn < $0.to }
    }

    func color(of node: DiskNode) -> SIMD3<Float>? { placed.first { $0.node === node && !$0.isTail && $0.ring == 0 }?.color }

    /// The section that can clean this place safely. The map itself never removes anything.
    func cleaner(home: URL) -> Section? {
        guard let node = focus else { return nil }
        return Self.cleaner(node.path, home: home.path, isOwn: node.children.first.map { $0.kind == .file && $0.size >= LargeFileScanner.minimum } == true)
    }

    /// The same for any path. `isOwn` says that the person's own big files lie there.
    static func cleaner(_ path: String, home h: String, isOwn: Bool) -> Section? {
        let p = path + "/"
        let match: Section? = if AgentScanner.covers(path, home: h) { .agents }
            else if p.hasPrefix(h + "/Library/Caches/") || p.hasPrefix(h + "/Library/Logs/") { .junk }
            else if p.hasPrefix(h + "/Library/Developer/") { .developer }
            else if p.hasPrefix("/Applications/") || p.hasPrefix(h + "/Applications/") { .apps }
            else if p.hasPrefix("\(h)/\(Workspace.freezerName)/") { .freezer }
            else if isOwn, !p.contains("/."), !p.hasPrefix(h + "/Library/"), p.hasPrefix(h + "/") { .large }
            else { nil }
        return match.flatMap { Section.shown.contains($0) ? $0 : nil }
    }
}
