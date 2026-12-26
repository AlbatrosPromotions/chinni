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

@MainActor @Observable
final class MapModel {
    private(set) var map: DiskMap?
    /// From the disk down to the folder that is open.
    private(set) var path: [DiskNode] = []
    /// Something was cleaned since the disk was read.
    var isStale = false

    /// Free room at this moment. The map knows only what it was when the disk was read, and other pages would say something else.
    var free: Int64?

    var isEmpty: Bool { map == nil }
    var focus: DiskNode? { path.last }

    func show(_ map: DiskMap) {
        self.map = map
        isStale = false
        path = [map.root]
    }

    func open(_ node: DiskNode) {
        guard let focus, node.canOpen, node !== focus, let steps = Self.steps(from: focus, to: node) else { return }
        path += steps
    }
    func goUp() { if path.count > 1 { path.removeLast() } }
    func go(to node: DiskNode) {
        guard let i = path.firstIndex(where: { $0 === node }) else { return }
        path = Array(path[...i])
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
            else if Workspace.freezerNames.contains(where: { p.hasPrefix("\(h)/\($0)/") }) { .freezer }
            else if isOwn, !p.contains("/."), !p.hasPrefix(h + "/Library/"), p.hasPrefix(h + "/") { .large }
            else { nil }
        return match
    }
}

/// One layer of the disk: a folder, or all that is too thin for a layer of its own.
struct Layer: Identifiable {
    let id: Int
    let size: Int64
    /// nil for the rest.
    var node: DiskNode?
    var isFree: Bool { node?.kind == .free }
    @MainActor var title: String { node.map(MapText.name) ?? tr("Boşqa") }
    static let others = -1
}

extension MapModel {
    /// The home folder is no layer of its own: nobody thinks of it, only of what is in it.
    var isAtTop: Bool { path.count < 2 || path.count == 2 && path[1].kind == .home }
    /// Everything in the folder that is open, the largest first.
    var things: [DiskNode] {
        guard let focus = isAtTop ? path.first : focus else { return [] }
        return focus.children.flatMap { $0.kind == .home ? $0.children : [$0] }.sorted { ($0.kind == .small ? 0 : 1, $0.size) > ($1.kind == .small ? 0 : 1, $1.size) }
    }
    /// The seven largest from the ground up, then all the others as one, and on the disk itself the room that is free.
    var layers: [Layer] {
        let all = things, own = all.filter { $0.kind != .free && $0.kind != .small && $0.size > 0 }, top = own.prefix(7)
        let rest = own.dropFirst(7).reduce(0) { $0 + $1.size } + all.reduce(0) { $1.kind == .small ? $0 + $1.size : $0 }
        return top.map { Layer(id: $0.id, size: $0.size, node: $0) } + (rest > 0 ? [Layer(id: Layer.others, size: rest)] : []) + all.filter { $0.kind == .free && $0.size > 0 }.map { Layer(id: $0.id, size: free ?? $0.size, node: $0) }
    }
    /// One folder up. From a folder in the home folder that is the disk.
    func climb() { if path.count == 3, path[1].kind == .home { go(to: path[0]) } else { goUp() } }
    var above: String { isAtTop ? "" : path.count == 3 && path[1].kind == .home ? MapText.disk : MapText.name(path[path.count - 2]) }
}
