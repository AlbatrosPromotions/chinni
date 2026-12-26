import ChinniCore
import Observation
import SwiftUI

/// What somebody is looking at on the page of one piece.
@MainActor @Observable
final class InsideModel {
    enum List: Hashable { case all, reason(Reason), rest, ice }
    /// How the whole list is parted.
    enum Way: Hashable { case reason, kind, age }

    /// nil shows the cube.
    private(set) var list: List?
    var query = ""
    var way = Way.reason
    /// Groups somebody has folded.
    var folded: Set<String> = []
    /// The question whether the Trash is to be emptied stands on the page.
    var asks = false

    /// Somebody who came for one folder sees it first, in the list that is parted by kind.
    func enter(_ s: Section, forFolder: Bool = false) {
        show(forFolder ? .all : s == .copies ? .reason(.copies) : nil)
        if forFolder { way = .kind }
        asks = false
    }
    func show(_ list: List?) {
        self.list = list
        query = ""
        way = .reason
        folded = []
    }

    @ObservationIgnored fileprivate var kept: (key: RowsKey, rows: [InsideGroup])?
}

/// What is left of one reason, as the cube shows it.
struct Shelf: Identifiable, Equatable {
    var id: Reason
    var section: Section
    var count = 0, size: Int64 = 0, whole: Int64 = 0
    var ticked = 0, tickedSize: Int64 = 0
    var tick: TickState { ticked == 0 ? .off : ticked < count ? .mixed : .on }
}
enum TickState { case off, mixed, on }

extension Reason {
    var sign: CubeSign {
        switch self {
        case .caches: .again
        case .logs: .lines
        case .finished: .check
        case .chats: .talk
        case .versions: .stack
        case .scratch: .glass
        case .builds: .build
        case .packages: .pack
        case .deadSimulators: .dead
        case .untouched, .halfYear, .oldProjects: .clock
        case .recordings: .record
        case .copies: .copies
        case .installers: .tray
        case .month, .idleProjects: .month
        }
    }
}

extension AppModel {
    /// The piece that is open.
    var openPart: CubePart? { isInside ? CubePart(current) : nil }
    /// Two lists answer the question of the large files: which are large, and which are there twice.
    func lists(_ p: CubePart) -> [Section] { p == .large ? [.large, .copies] : p.section.map { [$0] } ?? [] }
    /// The list that does the work of the page.
    func main(_ p: CubePart) -> SectionModel { self[p.section ?? .junk] }

    func stage(_ p: CubePart) -> CubeStage {
        let m = main(p)
        switch m.phase {
        case .intro: return lists(p).contains { self[$0].phase == .results } ? .found : .start
        case .scanning: return .scanning
        case .results: return .found
        case .cleaning: return .cleaning
        case .done:
            if m.isErasing || p == .ice && freezer.isErasing { return .erasing }
            if m.outcome.erased || trashed(p).isEmpty && !m.outcome.removed.isEmpty { return .free }
            return inside.asks ? .asking : .trash
        }
    }
    /// What this page has put in the Trash, as long as it lies there.
    func trashed(_ p: CubePart) -> [Removed] { p == .ice ? freezer.waiting(main(p).outcome) : main(p).outcome.trashed }

    // MARK: Reasons

    /// The largest at first stands nearest to the eye, and every reason keeps its place until the list is read anew.
    func shelves(_ p: CubePart) -> [Shelf] {
        var all: [Shelf] = p == .ice ? freezer.shelves : lists(p).flatMap { s in
            self[s].piles.map { Shelf(id: $0.id, section: s, count: $0.items.count, size: $0.size, whole: $0.whole, ticked: $0.ticked, tickedSize: $0.tickedSize) }
        }
        // While things go, the light goes with them.
        if !leaving.isEmpty, main(p).phase == .cleaning {
            for i in all.indices {
                for item in self[all[i].section].piles.first(where: { $0.id == all[i].id })?.items ?? [] where leaving.contains(item.id) {
                    all[i].count -= 1
                    all[i].size = max(0, all[i].size - item.size)
                }
            }
        }
        return all.enumerated().sorted { ($1.element.whole, $0.offset) < ($0.element.whole, $1.offset) }.map(\.element)
    }
    /// What stays: how many, and how much.
    func rest(_ p: CubePart) -> (count: Int, size: Int64) {
        if p == .ice { let r = freezer.staying; return (r.count, r.reduce(0) { $0 + $1.size }) }
        let r = main(p).rest
        return (p == .apps ? r.apps.count : r.items.count, r.size)
    }
    /// Everything on the page, with what stays.
    func whole(_ p: CubePart) -> Int64 {
        p == .ice ? (freezer.projects ?? []).reduce(0) { $0 + $1.size } : lists(p).reduce(rest(p).size) { n, s in n + self[s].piles.reduce(0) { $0 + $1.size } }
    }
    func restName(_ p: CubePart) -> String { p == .junk ? tr("Hozir oçiq ilovalar") : tr("Qolgani") }
    func restWhy(_ p: CubePart) -> String {
        switch p {
        case .junk: tr("Avval ilovani yoping")
        case .agents: tr("Işi tugamagan yoki yaqinda oçilgan")
        case .developer: tr("Içida iş maʼlumotlari bölişi mumkin")
        case .large: tr("Bir yil içida oçilgan")
        case .apps: tr("Şu oyda oçilgan")
        default: tr("Yaqinda işlatilgan")
        }
    }

    /// The ticked things, of the whole page or of one list. A file that stays for its copies goes first, and then the copies are not touched.
    func going(_ p: CubePart, in list: InsideModel.List?) -> [(section: Section, items: [CleanItem])] {
        lists(p).compactMap { s in
            let m = self[s]
            let all: [CleanItem] = switch list {
            case nil, .all: m.items
            case .reason(let r): m.piles.first { $0.id == r }?.items ?? []
            case .rest: s == p.section ? m.rest.items : []
            case .ice: []
            }
            let on = all.filter { m.selection.contains($0.id) }
            return on.isEmpty ? nil : (s, on)
        }
    }
    func goingSize(_ p: CubePart, in list: InsideModel.List?) -> Int64 {
        if p == .ice { return freezer.picked(in: list).reduce(0) { $0 + $1.gain } }
        return list == nil || list == .all ? lists(p).reduce(0) { $0 + self[$1].selectedSize } : going(p, in: list).reduce(0) { $0 + $1.items.reduce(0) { $0 + $1.size } }
    }
    func toggle(_ shelf: Shelf) {
        if shelf.section == .freezer { freezer.toggle(shelf.id) } else if let pile = self[shelf.section].piles.first(where: { $0.id == shelf.id }) { self[shelf.section].toggle(pile) }
    }

    /// For the question before anything moves.
    func asked(_ p: CubePart, in list: InsideModel.List?) -> [ConfirmSheet.Part] {
        going(p, in: list).flatMap { s, items in ConfirmSheet.parts(of: items, in: self[s]) }
    }
    func clean(_ p: CubePart, _ parts: [ConfirmSheet.Part]) {
        guard let s = p.section else { return }
        let items = parts.flatMap { part in part.items.filter { part.model.selection.contains($0.id) } }
        inside.show(nil)
        clean(s, only: items)
    }
    /// Both lists of the large files, but only those that somebody has asked for before.
    func rescan(_ p: CubePart) {
        for s in lists(p) where s == p.section || self[s].readAt != nil { scan(s) }
    }

    // MARK: The cube

    var insideFacts: InsideFacts? {
        guard let p = openPart else { return nil }
        var f = InsideFacts(from: p)
        let stage = stage(p)
        if p == .disk {
            guard stage == .found, !map.isEmpty else { return f }
            let all = map.layers, sum = Float(max(1, all.reduce(0) { $0 + $1.size }))
            f.layers = all.map { .init(id: $0.id, share: Float($0.size) / sum, isFree: $0.isFree) }
            f.depth = map.path.count
            f.view = inside.list == nil ? .page : .all
            return f
        }
        let shelves = shelves(p), hasLeft = shelves.contains { $0.size > 0 }
        if p == .ice { f.hasIce = !freezer.inside.isEmpty && stage != .cleaning }
        guard stage != .start, stage != .scanning else { f.hasIce = false; return f }
        if hasLeft || stage != .found {
            f.parts = shelves.map { .init(sign: $0.id.sign, gb: Float(Double($0.size) / 1e9), isTicked: $0.ticked > 0) }
            f.isWhole = !hasLeft
        }
        f.hasRest = rest(p).size > 0
        f.isLocked = isRefused(p)
        switch inside.list {
        case nil: break
        case .reason(let r): f.view = shelves.firstIndex { $0.id == r }.map { f.parts.indices.contains($0) ? .one(.part($0)) : .all } ?? .all
        case .rest: f.view = f.parts.count > 1 || f.hasIce ? .one(.rest) : .all
        case .ice: f.view = f.hasIce ? .one(.ice) : .all
        case .all: f.view = .all
        }
        return f
    }
    /// macOS lets nobody look into Desktop, Documents and Downloads, so an empty list of large files says nothing.
    /// The other lists read only open places: there an empty one means clean. So does one that was emptied here.
    func isRefused(_ p: CubePart) -> Bool { asksForAccess && stage(p) == .found && p == .large && lists(p).allSatisfy { self[$0].items.isEmpty && self[$0].piles.isEmpty } }

    /// Every name beside the cube, with what is said under it.
    func names(_ p: CubePart, _ facts: InsideFacts) -> [InsideFacts.Spot: InsideName.Words] {
        var out: [InsideFacts.Spot: InsideName.Words] = [:]
        if p == .disk {
            for l in map.layers where !l.isFree { out[.layer(l.id)] = .init(title: l.title, figure: Format.size(l.size), tick: nil, isInLine: true) }
            return out
        }
        let isAway = [.trash, .asking, .erasing].contains(stage(p))
        for (i, s) in shelves(p).enumerated() where facts.parts.indices.contains(i) {
            out[.part(i)] = .init(title: s.id.title.text, figure: s.size > 0 ? Format.size(s.size) : p == .ice && s.whole > 0 ? tr("muzda") : isAway ? tr("Savatda") : tr("qolmadi"), tick: s.size > 0 ? s.tick : nil)
        }
        let r = rest(p)
        if r.size > 0 { out[.rest] = .init(title: restName(p), figure: Format.size(r.size), tick: nil) }
        if facts.hasIce { out[.ice] = .init(title: tr("Muzda"), figure: tr("\(freezer.inside.count) ta loyiha"), tick: nil) }
        return out
    }
    /// More about what somebody points at.
    func detail(_ spot: InsideFacts.Spot, of p: CubePart) -> String? {
        switch spot {
        case .part(let i):
            let all = shelves(p)
            return all.indices.contains(i) ? all[i].id.why.text + ", " + tr("\(all[i].count) ta") : nil
        case .rest: return restWhy(p)
        case .ice: return tr("Hajmi qisqargan, işi butun")
        case .tank: return nil
        case .layer(let id):
            guard let l = map.layers.first(where: { $0.id == id }) else { return nil }
            if l.node?.kind == .system { return MapText.systemHelp }
            if l.node?.kind == .shared { return MapText.sharedHelp }
            return l.title + ", " + MapText.share(Double(l.size) / Double(max(1, map.focus?.size ?? 1)))
        }
    }
}

// MARK: The freezer

extension FreezerModel {
    private func things(_ r: Reason) -> [OldProject] { (projects ?? []).filter { Reason.of($0) == r } }
    fileprivate var staying: [OldProject] { (projects ?? []).filter { Reason.of($0) == nil } }
    fileprivate var shelves: [Shelf] {
        [Reason.oldProjects, .idleProjects].compactMap { r in
            let all = things(r), whole = wholes[r] ?? 0, on = all.filter { selection.contains($0.id) }
            // Ice stands in front, so there is always one at each side of it.
            guard !all.isEmpty || whole > 0 || !inside.isEmpty && projects?.contains(where: { Reason.of($0) != nil }) == true else { return nil }
            return Shelf(id: r, section: .freezer, count: all.count, size: all.reduce(0) { $0 + $1.gain }, whole: whole, ticked: on.count, tickedSize: on.reduce(0) { $0 + $1.gain })
        }
    }
    func measure() { wholes = Dictionary(uniqueKeysWithValues: [Reason.oldProjects, .idleProjects].map { r in (r, things(r).reduce(0) { $0 + $1.gain }) }) }
    fileprivate func toggle(_ r: Reason) {
        let ids = things(r).map(\.id)
        if ids.allSatisfy(selection.contains) { selection.subtract(ids) } else { selection.formUnion(ids) }
    }
    func picked(in list: InsideModel.List?) -> [OldProject] {
        switch list {
        case nil, .all: picked
        case .reason(let r): picked.filter { Reason.of($0) == r }
        case .rest: picked.filter { Reason.of($0) == nil }
        case .ice: []
        }
    }
}

// MARK: Lists

/// One group of a list. What it holds depends on the page.
struct InsideGroup: Identifiable {
    let id: String
    let title: String
    let section: Section
    var items: [CleanItem] = [], apps: [InstalledApp] = [], projects: [OldProject] = [], nodes: [DiskNode] = []
    var size: Int64 = 0
    /// What its tick stands for. Empty where every row wants a look of its own.
    var quick: [String] = []
    var count: Int { apps.isEmpty ? items.count + projects.count + nodes.count : apps.count }
}

private struct RowsKey: Equatable {
    let part: CubePart, list: InsideModel.List, way: InsideModel.Way, query: String, stamps: [Int], language: Language
}

extension AppModel {
    /// How the whole list of this page can be parted.
    func ways(_ p: CubePart) -> [InsideModel.Way] {
        switch p {
        // Caches are written to all the time, so there a date says nothing.
        case .junk: [.reason, .kind]
        case .agents, .developer, .large: [.reason, .kind, .age]
        case .apps: [.reason, .age]
        default: []
        }
    }

    /// Sorted and parted once, and again only when something in it has changed: there may be thousands of rows.
    func rows(_ p: CubePart, _ list: InsideModel.List) -> [InsideGroup] {
        let query = inside.query.trimmingCharacters(in: .whitespaces)
        if p == .disk {
            let all = map.things.filter { $0.kind != .free && (query.isEmpty || MapText.name($0).localizedStandardContains(query)) }
            return all.isEmpty ? [] : [InsideGroup(id: "disk", title: "", section: .map, nodes: all, size: all.reduce(0) { $0 + $1.size })]
        }
        if p == .ice {
            let all = (freezer.projects ?? []).filter { query.isEmpty || $0.name.localizedStandardContains(query) || $0.place.localizedStandardContains(query) }.sorted { $0.size > $1.size }
            func group(_ r: Reason?) -> InsideGroup? {
                let own = all.filter { Reason.of($0) == r }
                return own.isEmpty ? nil : InsideGroup(id: r?.rawValue ?? "rest", title: r?.title.text ?? restName(p), section: .freezer, projects: own, size: own.reduce(0) { $0 + $1.size }, quick: r == nil ? [] : own.map(\.id))
            }
            return switch list { case .all: [Reason.oldProjects, .idleProjects, nil].compactMap(group); case .reason(let r): [group(r)].compactMap(\.self); case .rest: [group(nil)].compactMap(\.self); case .ice: [] }
        }
        let key = RowsKey(part: p, list: list, way: inside.way, query: query, stamps: lists(p).map { self[$0].stamp }, language: language)
        if let kept = inside.kept, kept.key == key { return kept.rows }
        let rows = part(p, list, key.way).compactMap { filtered($0, by: query) }
        inside.kept = (key, rows)
        return rows
    }

    private func filtered(_ g: InsideGroup, by query: String) -> InsideGroup? {
        guard !query.isEmpty else { return g.count == 0 ? nil : g }
        var g = g
        g.items = g.items.filter { $0.fullName.localizedStandardContains(query) || $0.url.path.localizedStandardContains(query) || $0.note.text.localizedStandardContains(query) }
        g.apps = g.apps.filter { $0.app.name.localizedStandardContains(query) || $0.leftovers.contains { $0.name.localizedStandardContains(query) } }
        g.size = g.apps.isEmpty ? SectionModel.total(g.items) : g.apps.reduce(0) { $0 + $1.total }
        let left = Set(g.items.map(\.id)).union(g.apps.flatMap { [$0.app.id] + $0.leftovers.map(\.id) })
        g.quick = g.quick.filter(left.contains)
        return g.count == 0 ? nil : g
    }

    private func part(_ p: CubePart, _ list: InsideModel.List, _ way: InsideModel.Way) -> [InsideGroup] {
        func group(_ s: Shelf) -> InsideGroup? {
            guard let pile = self[s.section].piles.first(where: { $0.id == s.id }) else { return nil }
            return InsideGroup(id: s.id.rawValue, title: s.id.title.text, section: s.section, items: p == .apps ? [] : pile.items, apps: pile.apps, size: pile.size, quick: pile.items.map(\.id))
        }
        let r = main(p).rest, rest = InsideGroup(id: "rest", title: restName(p), section: p.section ?? .junk, items: p == .apps ? [] : r.items, apps: r.apps, size: r.size)
        switch list {
        case .reason(let r): return shelves(p).filter { $0.id == r }.compactMap(group)
        case .rest: return [rest]
        case .ice: return []
        case .all: break
        }
        switch way {
        case .reason: return shelves(p).compactMap(group) + [rest]
        case .kind:
            // Copies are of every kind, so they stay together.
            return lists(p).flatMap { s in
                s == .copies ? shelves(p).filter { $0.section == s }.compactMap(group) : self[s].groups.map { g in
                    let items = g.items.filter { !self[s].elsewhere.contains($0.id) }
                    return InsideGroup(id: s.rawValue + g.title.text, title: g.title.text, section: s, items: items, size: SectionModel.total(items), quick: g.quick.map(\.id))
                }
            }
        case .age:
            return lists(p).flatMap { s -> [InsideGroup] in
                let m = self[s], items = s == .apps ? [] : m.piles.flatMap(\.items) + m.rest.items
                return Age.allCases.map { a in
                    let own = items.filter { Age($0.lastUsed) == a }, apps = m.apps.filter { Age($0.opened) == a }
                    return InsideGroup(id: s.rawValue + "\(a)", title: s == .copies ? Reason.copies.title.text + ", " + a.title.lowercased() : a.title, section: s, items: m.order.sorted(own), apps: apps,
                                       size: own.reduce(0) { $0 + $1.size } + apps.reduce(0) { $0 + $1.total })
                }
            }
        }
    }

    private enum Age: CaseIterable {
        case years, halfYear, month, fresh, unknown
        init(_ day: Date?) {
            guard let day else { self = .unknown; return }
            let days = -day.timeIntervalSinceNow / 86_400
            self = days >= 365 ? .years : days >= 180 ? .halfYear : days >= 30 ? .month : .fresh
        }
        var title: String {
            switch self {
            case .years: tr("Bir yildan eski")
            case .halfYear: tr("Yarim yildan eski")
            case .month: tr("Bir oydan eski")
            case .fresh: tr("Şu oyda")
            case .unknown: tr("Sanasi nomaʼlum")
            }
        }
    }
}
