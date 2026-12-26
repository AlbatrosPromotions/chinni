import AppKit
import ChinniCore
import Observation
import SwiftUI

enum Section: String, CaseIterable, Identifiable {
    case search, assistant, home, agents, developer, junk, large, copies, apps, freezer, map, history
    var id: String { rawValue }

    /// The rows of the sidebar. Two screens that answer the same question share one row and are switched at the top.
    static let everyday: [Section] = [.search, .assistant, .home, .junk, .large, .apps, .map]
    static let forDevelopers: [Section] = [.agents, .developer, .freezer]
    var isForDevelopers: Bool { Self.forDevelopers.contains(self) }
    var row: Section {
        switch self {
        case .copies: .large
        case .history: .map
        default: self
        }
    }
    /// The screens of its row, one or two.
    var pair: [Section] { Self.allCases.filter { $0.row == row } }
    var rowTitle: String { self == .map ? tr("Disk") : title }
    /// Where to look for more room when this one had nothing.
    var next: Section? {
        switch self {
        case .junk, .agents: .large
        case .large: .copies
        case .copies: .apps
        case .developer: .freezer
        case .home, .apps, .freezer: .map
        case .search, .assistant, .map, .history: nil
        }
    }

    var title: String {
        switch self {
        case .search: tr("Qidiruv")
        case .assistant: tr("Yordamçi")
        case .home: tr("Umumiy")
        case .agents: tr("AI agentlar")
        case .developer: tr("Dasturçi axlati")
        case .junk: tr("Keraksiz fayllar")
        case .large: tr("Katta fayllar")
        case .copies: tr("Bir xil fayllar")
        case .apps: tr("Ilovalar")
        case .freezer: tr("Muzlatgiç")
        case .map: tr("Disk xaritasi")
        case .history: tr("Disk tarixi")
        }
    }
    var symbol: String {
        switch self {
        case .search: "magnifyingglass"
        case .assistant: "text.bubble"
        case .home: "cube"
        case .agents: "arrow.triangle.branch"
        case .developer: "hammer"
        case .junk: "wind"
        case .large: "square.stack.3d.up"
        case .copies: "square.on.square"
        case .apps: "square.grid.2x2"
        case .freezer: "snowflake"
        case .map: "chart.pie"
        case .history: "calendar"
        }
    }
    var headline: String {
        switch self {
        case .search: tr("Nimani qidiramiz?")
        case .assistant: tr("Nima qilamiz?")
        case .home: tr("Çangni artamiz,\nçinni qoladi")
        case .agents: tr("AI agentlar\nqoldirgan izlar")
        case .developer: tr("Dasturlaşdan\nqolgan çiqindi")
        case .junk: tr("Yiğilib qolgan\nvaqtinça fayllar")
        case .large: tr("Joyni yeb yotgan\nkatta fayllar")
        case .copies: tr("Ikki marta\nsaqlangan fayllar")
        case .apps: tr("Ilovani izi bilan\nöçiriş")
        case .freezer: tr("Eski loyihalar\nmuzda kutadi")
        case .map: tr("Diskda nima\nqança joy oladi")
        case .history: tr("Disk nega\ntölib qoldi?")
        }
    }
    var intro: String {
        switch self {
        case .search: tr("Oddiy gap bilan yozing: nima, qança katta, qaçondan beri kerak emas.")
        case .assistant: tr("Muammoni öz sözingiz bilan ayting. Yordamçi Çinni bilganlariga qarab reja tuzadi, tanlaş va tasdiqlaş sizda qoladi.")
        case .home: tr("Keraksiz va katta fayllarni, ilovalar qoldiğini bir yöla körib çiqadi. Siz tasdiqlamagunça heç narsa öçmaydi.")
        case .agents: tr("Claude Code, Cursor, Codex va boşqalardan qolgan loyiha nusxalari (worktree), keş, eski suhbat va modellar. Saqlanmagan işingiz bor-yöqligi tekşiriladi, faqat bexatarlari belgilanadi.")
        case .developer: tr("Xcode, simulyator, Docker va npm qoldiqlari. Faqat qayta yiğiladigan yoki yuklanadiganlari belgilanadi.")
        case .junk: tr("Ilovalar özi qayta yaratadigan fayllar. Oçiq turgan ilovalarnikiga tegilmaydi.")
        case .large: tr("100 MB dan katta fayllar, uzoq vaqt oçilmaganlari alohida. Qaysi biri kerakligini özingiz hal qilasiz.")
        case .copies: tr("Nomi har xil bölsa ham, içi aynan bir xil fayllar topiladi. Bittasi har doim joyida qoladi. Fotolar ilovasi va loyihalar içiga tegilmaydi.")
        case .apps: tr("Ilova bilan birga undan qolgan vaqtinça fayl va sozlamalarni ham topadi.")
        case .freezer: tr("Uzoq tegilmagan loyihalar siqilib, bitta faylga joylanadi. Git tarixi va saqlanmagan işlar aynan qoladi, kerak bölganda loyiha bir bosişda joyiga qaytadi.")
        case .map: tr("Har bir papka lagandagi bir bölak: qança katta bölsa, şunça köp joy olgan. Bosib içiga kirasiz, heç narsa öçmaydi.")
        case .history: tr("Oxirgi 30 kun fayllar diskka tuşgan sanadan tiklanadi, keyin Çinni har kunni özi yozib boradi: kim, qaysi kuni, qança joy oldi. Heç narsa öçmaydi.")
        }
    }
    @MainActor var style: PlateStyle {
        switch self {
        case .search: .search
        case .assistant: .assistant
        case .home: OwnPlate.shared.style
        case .agents: .worktrees
        case .developer: .developer
        case .junk: .junk
        case .large: .large
        case .copies: .copies
        case .apps: .apps
        case .freezer: .freezer
        case .map: .map
        case .history: .history
        }
    }
}

enum Phase: Equatable { case intro, scanning, results, cleaning, done }

struct Outcome: Equatable {
    var removed: [Removed] = []
    var failures: [RemovalFailure] = []
    var erased = false
    /// Left in the Trash by an earlier clean-up, and only its erasing is shown here.
    var isOld = false
    /// Ended by the person before all of it was done.
    var wasStopped: Bool { left > 0 }
    /// How many it had not come to.
    var left = 0
    /// Of those moved to the Trash, the ones no longer in it.
    var gone: Set<String> = []
    /// Free space before the erasing and after it, as macOS counts it.
    var room: ClosedSpace?
    struct ClosedSpace: Equatable { var before: Int64, after: Int64 }
    var bytes: Int64 { removed.reduce(0) { $0 + $1.item.size } }
    /// What can still be taken back.
    var trashed: [Removed] { removed.filter { $0.trashed != nil && !gone.contains($0.item.id) } }
}

extension ListOrder {
    var title: String {
        switch self {
        case .size: tr("Kattasi oldin")
        case .date: tr("Eskisi oldin")
        case .name: tr("Nomi böyiça")
        }
    }
    static func of(_ s: Section) -> [ListOrder] {
        switch s {
        case .large, .agents, .developer, .copies, .apps: [.size, .date, .name]
        // Caches are written to all the time, so there a date says nothing.
        case .junk: [.size, .name]
        default: []
        }
    }
}

/// One group of rows, already sorted, so views never sort while drawing.
struct RowGroup: Identifiable, Equatable {
    var id: Phrase { title }
    var title: Phrase
    var items: [CleanItem]
    var size: Int64
    /// Only for files saved more than once.
    var sets: [CopySet] = []
    /// What the button in the group's header ticks: safe rows, simulators that can no longer be opened, logs of helper agents, or all copies but one.
    var quick: [CleanItem] { !sets.isEmpty ? sets.flatMap(\.extras) : items.filter { $0.verdict == .safe || ([DeveloperScanner.deadSimulators, AgentScanner.helpers].contains(title) && $0.verdict == .review) } }
    /// Caches listed under their own worktree are not counted apart.
    var count: Int {
        if !sets.isEmpty { return sets.count }
        let ids = Set(items.map(\.id))
        return items.count { $0.parentID.map(ids.contains) != true }
    }
}

/// What could go for one reason. The things are in the order of the list.
struct Pile: Identifiable, Equatable {
    let id: Reason
    var items: [CleanItem] = []
    var apps: [InstalledApp] = []
    var size: Int64 = 0
    /// As much as there was when the list was read. It decides the place of the piece.
    var whole: Int64 = 0
    /// How many of them are ticked, and how much that is.
    var ticked = 0, tickedSize: Int64 = 0
    var isEmpty: Bool { items.isEmpty }
}

@MainActor @Observable
final class SectionModel: Identifiable {
    let section: Section
    var phase = Phase.intro
    var progress = ScanProgress()
    /// When its list was read last, today or before the app was closed. nil when it never was.
    var readAt: Date?
    var sweep = 0.0
    private(set) var groups: [RowGroup] = []
    private(set) var apps: [InstalledApp] = []
    private(set) var found: Int64 = 0
    private(set) var selectedSize: Int64 = 0
    /// How much of what was found comes ticked by itself, because it is made anew or lies on a server.
    private(set) var safeSize: Int64 = 0
    var order: ListOrder {
        didSet {
            guard order != oldValue else { return }
            UserDefaults.standard.set(order.rawValue, forKey: "order." + section.rawValue)
            layOut()
        }
    }
    /// The file being looked at without opening it.
    var shown: URL?
    /// False when there is nothing to look at but a folder.
    func look(_ id: String) -> Bool {
        guard let item = items.first(where: { $0.id == id }), item.canBeSeen else { return false }
        shown = item.url
        return true
    }
    private(set) var items: [CleanItem] = []
    /// By the reasons why they could go. A reason keeps its place until the list is read anew, also when nothing is left of it.
    private(set) var piles: [Pile] = []
    /// What has no reason to go.
    private(set) var rest = Rest()
    struct Rest: Equatable { var items: [CleanItem] = [], apps: [InstalledApp] = [], size: Int64 = 0 }
    /// Goes up when the rows change, so that whoever arranges them knows when to do it again.
    private(set) var stamp = 0
    /// Files told of on another list, where more is known about them.
    @ObservationIgnored private(set) var elsewhere: Set<String> = []
    /// Their ticks go with them.
    func leaveOut(_ ids: Set<String>) -> Set<String> {
        guard ids != elsewhere else { return [] }
        elsewhere = ids
        let ticks = selection.intersection(ids)
        if !ticks.isEmpty { selection.subtract(ticks) }
        sort()
        return ticks
    }
    /// Told when the files of this list are others than before.
    @ObservationIgnored var arranged: ((SectionModel) -> Void)?
    var selection: Set<String> = [] { didSet { recount() } }
    var outcome = Outcome()
    var notice: Phrase?
    /// There while things from here are being moved to the Trash or erased from it.
    var meter: EraseMeter?
    var isErasing: Bool { phase == .done && meter != nil }
    /// While what was cleaned is on its way back.
    var isReturning = false
    /// Apps whose leftovers are shown, and copied files shown with all their places.
    private(set) var unfolded: Set<String> = []
    func unfold(_ id: String, _ on: Bool) {
        withAnimation(.snappy(duration: 0.28)) { if on { unfolded.insert(id) } else { unfolded.remove(id) } }
    }
    /// The folder somebody came for from the map or the history.
    private(set) var spot: URL?
    func look(at folder: URL?) {
        guard spot != folder else { return }
        spot = folder
        layOut()
    }
    private func isAtSpot(_ item: CleanItem) -> Bool {
        guard let spot = spot?.path else { return false }
        return item.url.path == spot || item.url.path.hasPrefix(spot + "/") || spot.hasPrefix(item.url.path + "/")
    }
    /// Its name, when nothing in the list is from there.
    var missed: String? { spot.flatMap { s in items.contains(where: isAtSpot) ? nil : s.lastPathComponent } }
    /// Told after every tick a person sets or takes back.
    @ObservationIgnored var ticked: ((SectionModel) -> Void)?
    /// Takes over the ticks of the things both lists have.
    func follow(_ other: SectionModel) {
        let shared = Set(items.map(\.id)).intersection(other.items.map(\.id)), on = shared.intersection(other.selection), added = on.subtracting(selection)
        var next = selection.subtracting(shared).union(on)
        // Here too either the whole worktree goes or only its caches.
        for item in items where added.contains(item.id) {
            if let parent = item.parentID { next.remove(parent) } else { next.subtract(items.lazy.filter { $0.parentID == item.id }.map(\.id)) }
        }
        if next != selection { selection = next }
    }
    /// The row the arrow keys are at.
    func press(_ id: String) {
        if let app = apps.first(where: { $0.id == id }) { toggle(app) } else if let item = items.first(where: { $0.id == id }) { toggle(item) }
    }
    @ObservationIgnored var task: Task<Void, Never>?

    init(_ section: Section) {
        self.section = section
        order = UserDefaults.standard.string(forKey: "order." + section.rawValue).flatMap(ListOrder.init).flatMap { ListOrder.of(section).contains($0) ? $0 : nil } ?? .size
    }

    /// `keeping` replaces the usual preselection: in search a tick is the one of the section the thing is from.
    func show(_ items: [CleanItem], apps: [InstalledApp] = [], keeping: Set<String>? = nil, isFresh: Bool = true) {
        if isFresh { piles = [] }
        if section == .copies { arrange(items); return }
        self.items = items
        self.apps = apps
        found = Self.total(items)
        safeSize = Self.total(items.filter(\.preselected))
        layOut()
        selection = keeping.map { $0.intersection(items.map(\.id)) } ?? Set(items.lazy.filter(\.preselected).map(\.id))
    }

    /// Shares everything out among its reasons, in the order the rows stand in.
    private func sort() {
        guard ![.search, .assistant, .home].contains(section) else { return }
        var piles = piles.map { Pile(id: $0.id, whole: $0.whole) }, rest = Rest(), known = Dictionary(uniqueKeysWithValues: piles.enumerated().map { ($1.id, $0) })
        let isFresh = piles.isEmpty
        func add(_ r: Reason?, _ items: [CleanItem], app: InstalledApp? = nil, size: Int64) {
            guard let r else {
                rest.items += items
                if let app { rest.apps.append(app) }
                rest.size += size
                return
            }
            let i = known[r] ?? piles.count
            if i == piles.count { piles.append(Pile(id: r)); known[r] = i }
            piles[i].items += items
            if let app { piles[i].apps.append(app) }
            piles[i].size += size
        }
        switch section {
        case .apps: for a in apps { add(Reason.of(a), [a.app] + a.leftovers, app: a, size: a.total) }
        case .copies:
            let extras = groups.flatMap(\.sets).flatMap(\.extras)
            if !extras.isEmpty || known[.copies] != nil { add(.copies, extras, size: found) }
        default:
            // What goes with its worktree is not told of twice, and a cache of one that stays is taken off its size.
            let gone = Set(items.lazy.filter { Reason.of($0) == .finished }.map(\.id)), ids = Set(items.map(\.id))
            var taken: Int64 = 0
            for item in order.sorted(items) where !elsewhere.contains(item.id) {
                if let parent = item.parentID, ids.contains(parent) {
                    guard !gone.contains(parent) else { continue }
                    taken += item.size
                }
                add(Reason.of(item), [item], size: item.size)
            }
            rest.size = max(0, rest.size - taken)
        }
        // The largest is the nearest to the eye. After that nothing changes its place.
        if isFresh { piles.sort { $0.size > $1.size } }
        for i in piles.indices where piles[i].whole == 0 { piles[i].whole = piles[i].size }
        self.piles = piles
        self.rest = rest
        stamp += 1
        count()
    }
    private func count() {
        var piles = piles
        for i in piles.indices {
            (piles[i].ticked, piles[i].tickedSize) = (0, 0)
            for item in piles[i].items where selection.contains(item.id) { piles[i].ticked += 1; piles[i].tickedSize += item.size }
        }
        if piles != self.piles { self.piles = piles }
    }
    /// Everything of one reason, or none of it when all of it is ticked already.
    func toggle(_ pile: Pile) { toggle(pile.items.map(\.id)) }
    func toggle(_ ids: [String]) { tick(ids, !ids.allSatisfy(selection.contains)) }
    func tick(_ ids: [String], _ on: Bool) {
        if !on { selection.subtract(ids) } else {
            // Either the whole worktree goes or only its caches, never both.
            let own = Set(ids)
            selection = selection.union(ids).subtracting(items.compactMap { own.contains($0.id) ? $0.parentID : nil }).subtracting(items.lazy.filter { $0.parentID.map(own.contains) == true }.map(\.id))
        }
        ticked?(self)
    }

    /// Puts the rows in order. Ticks are not touched.
    private func layOut() {
        defer { sort() }
        if section == .copies {
            groups = groups.map { g in
                var g = g
                g.sets = order == .size ? g.sets.sorted { $0.size > $1.size } : g.sets.sorted { order.comes($0.kept, $1.kept) }
                return g
            }
            return
        }
        apps = order == .size ? apps.sorted { $0.total > $1.total } : apps.sorted { order.comes($0.app, $1.app) }
        let found = items.filter(isAtSpot)
        // When everything is from there, the usual groups say more.
        let first = found.count < items.count ? Set(found.map(\.id)) : []
        if !first.isEmpty {
            let wanted = { (a: InstalledApp) in first.contains(a.id) || a.leftovers.contains { first.contains($0.id) } }
            apps = apps.filter(wanted) + apps.filter { !wanted($0) }
        }
        groups = Dictionary(grouping: items.filter { !first.contains($0.id) }, by: { section == .large ? FileSort.of($0.url).title : $0.group })
            .map { RowGroup(title: $0, items: order.sorted($1), size: Self.total($1)) }
            .sorted { $0.size > $1.size }
        // Much here is the person's own choice, so what is already ticked comes first.
        if section == .developer || section == .agents { groups = groups.filter { $0.items.contains(where: \.preselected) } + groups.filter { !$0.items.contains(where: \.preselected) } }
        if !first.isEmpty, let spot { groups.insert(RowGroup(title: "Siz körgan papka: \(spot.lastPathComponent)", items: order.sorted(found), size: Self.total(found)), at: 0) }
    }

    /// The list was read anew. What was ticked or unticked by hand stays so.
    func renew(_ fresh: [CleanItem], apps: [InstalledApp] = []) {
        let old = selection, (ticked, lost) = Ticks.carry(old, from: items, to: fresh)
        show(fresh, apps: apps)
        if section != .copies { selection = ticked }
        let gone = section == .copies ? old.subtracting(selection).count : lost
        notice = gone > 0 ? "Belgilaganlaringizdan \(gone) tasi öçgan yoki özgargan" : nil
    }

    /// Which copy the person chose to keep, by set.
    @ObservationIgnored private var kept: [String: String] = [:]

    /// Nothing is ever ticked by itself here.
    private func arrange(_ items: [CleanItem]) {
        let sets = CopySet.make(items, keeping: kept), valid = Set(sets.map(\.id))
        self.items = items.filter { if case .copy(let t) = $0.kind { valid.contains(t.set) } else { false } }
        found = sets.reduce(0) { $0 + $1.size }
        groups = CopyScanner.order.compactMap { title in
            let own = sets.filter { $0.kept.group == title }
            return own.isEmpty ? nil : RowGroup(title: title, items: own.flatMap { [$0.kept] + $0.extras }, size: own.reduce(0) { $0 + $1.size }, sets: own)
        }
        layOut()
        selection = selection.intersection(sets.flatMap { $0.extras.map(\.id) })
        arranged?(self)
    }

    /// Another copy stays instead. If all the rest were to go, the one kept so far goes with them.
    func keep(_ item: CleanItem, in set: CopySet) {
        guard set.canSwap else { return }
        let all = set.extras.allSatisfy { selection.contains($0.id) }
        kept[set.id] = item.id
        var next = selection
        next.remove(item.id)
        arrange(items)
        if all { next.insert(set.kept.id) }
        selection = next
    }

    /// A cache is already part of its worktree's size when both are listed.
    static func total(_ items: [CleanItem]) -> Int64 {
        let ids = Set(items.map(\.id))
        return items.reduce(0) { $1.parentID.map(ids.contains) == true ? $0 : $0 + $1.size }
    }

    var selected: [CleanItem] { items.filter { selection.contains($0.id) } }

    func toggle(_ item: CleanItem) {
        guard item.verdict != .blocked else { return }
        if section == .copies, !groups.contains(where: { $0.sets.contains { $0.extras.contains { $0.id == item.id } } }) { return }
        var next = selection
        if next.remove(item.id) == nil {
            next.insert(item.id)
            // Either the whole worktree goes or only its caches, never both.
            if let parent = item.parentID { next.remove(parent) } else {
                next.subtract(items.lazy.filter { $0.parentID == item.id }.map(\.id))
            }
        }
        selection = next
        ticked?(self)
    }
    func toggle(_ app: InstalledApp) {
        guard app.app.verdict != .blocked else { return }
        let ids = [app.app.id] + app.leftovers.map(\.id)
        if selection.contains(app.app.id) { selection.subtract(ids) } else { selection.formUnion(ids) }
        ticked?(self)
    }
    /// The group tick never touches a row that needs a look of its own.
    func toggleQuick(in group: RowGroup) {
        let ids = group.quick.map(\.id)
        if ids.allSatisfy(selection.contains) { selection.subtract(ids) } else {
            selection = selection.union(ids).subtracting(group.items.compactMap(\.parentID))
        }
        ticked?(self)
    }
    func drop(_ ids: Set<String>) {
        let rest = selection.subtracting(ids)
        // A worktree that stays is smaller without its caches.
        var less: [String: Int64] = [:]
        for i in items where ids.contains(i.id) { if let parent = i.parentID { less[parent, default: 0] += i.size } }
        var left = items.filter { !ids.contains($0.id) && !($0.parentID.map(ids.contains) ?? false) }
        if !less.isEmpty { for n in left.indices { if let gone = less[left[n].id] { left[n].size = max(0, left[n].size - gone) } } }
        show(left, apps: apps.compactMap { app in
            guard !ids.contains(app.app.id) else { return nil }
            var app = app
            app.leftovers.removeAll { ids.contains($0.id) }
            return app
        }, isFresh: false)
        selection = section == .copies ? selection.intersection(rest) : rest
    }
    /// A list as it stood before a clean-up.
    struct Copy { let items: [CleanItem], apps: [InstalledApp], selection: Set<String> }
    var copy: Copy { .init(items: items, apps: apps, selection: selection) }
    /// With the ticks as they were. What did not come back stays away.
    func takeBack(_ old: Copy, without lost: Set<String>) {
        show(old.items, apps: old.apps, isFresh: false)
        selection = old.selection
        if !lost.isEmpty { drop(lost) }
    }
    private func recount() {
        selectedSize = items.reduce(0) { selection.contains($1.id) ? $0 + $1.size : $0 }
        if !piles.isEmpty { count() }
    }
}

@MainActor @Observable
final class AppModel {
    let workspace: Workspace
    @ObservationIgnored let git = Git.locate()
    let sections: [Section: SectionModel]
    var current: Section = .home {
        didSet {
            if oldValue != current { inside.enter(current, forFolder: self[current].spot != nil) }
            // The folder somebody came for is on top only until they leave.
            if oldValue != current { self[oldValue].look(at: nil) }
            // A notification, an address or a menu leads somewhere: the greeting gives way.
            if isWelcome { leaveWelcome() }
        }
    }
    /// The page for a new person covers everything until it is answered.
    private(set) var isWelcome = UserDefaults.standard.bool(forKey: WelcomeView.due)
    func showWelcome() { current = .home; isPlateOpen = false; withAnimation(.easeInOut(duration: 0.4)) { isWelcome = true } }
    func leaveWelcome(looking: Bool = false) {
        UserDefaults.standard.removeObject(forKey: WelcomeView.due)
        withAnimation(.easeInOut(duration: 0.5)) { isWelcome = false }
        if looking, [.intro, .results].contains(self[.home].phase) { scan(.home) }
    }
    var disk: DiskSpace? { didSet { map.free = disk?.free } }
    private(set) var fullAccess = true
    /// macOS refuses. Not the same as not having it: where nothing can be known, nobody is asked for anything.
    private(set) var asksForAccess = false
    var gleam = 0
    /// The big button of the list on screen.
    var cleaning: CleanCommand?
    /// The plate of this Mac.
    let own = OwnPlate.shared
    /// "Umumiy" shows the plate itself instead of the list, and which part of it the pointer is at.
    var isPlateOpen = false
    var plateRing: PlateRing?
    var isSharingPlate = false
    /// "Umumiy" is the cube, except while a new person is greeted or the plate of this Mac is looked at.
    var isAtCube: Bool { current == .home && !isPlateOpen && !isWelcome }
    /// One of its pieces is open.
    var isInside: Bool { !isWelcome && current != .history && CubePart(current) != nil }
    let inside = InsideModel()
    let search = SearchModel()
    let map = MapModel()
    let history = HistoryModel()
    let assistant = AssistantModel()
    let freezer = FreezerModel()
    let feedback = FeedbackModel()
    /// Parts read at least once since the app opened.
    private(set) var read: Set<Section> = []
    /// Clean-ups, erasures and freezings under way. The app must not quit or restart for an update until this is zero.
    private(set) var working = 0
    @ObservationIgnored private var activity: NSObjectProtocol?
    /// Called once, when nothing is under way any more.
    @ObservationIgnored var whenFree: (() -> Void)?
    func beginWork() {
        // Neither sleep nor a quick log-out in the middle of it.
        if working == 0 { activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .suddenTerminationDisabled], reason: "Working on files") }
        working += 1
    }
    func endWork() {
        working -= 1
        guard working == 0 else { return }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        let next = whenFree
        whenFree = nil
        next?()
    }
    /// What is under way is finished, the rest stays where it is.
    func stopWork() {
        for m in sections.values { m.meter?.stop() }
        freezer.stop()
    }

    init() {
        #if DEBUG
        // A pretend Mac for trying the app without touching real files.
        if let path = ProcessInfo.processInfo.environment["CHINNI_SANDBOX"] {
            var pretend = Workspace.sandbox(URL(filePath: path))
            // Pretend files, but the Trash of macOS itself: `CHINNI_REAL_TRASH=1`.
            if ProcessInfo.processInfo.environment["CHINNI_REAL_TRASH"] != nil { pretend.trashOverride = nil }
            workspace = pretend
        } else { workspace = .live }
        #else
        workspace = .live
        #endif
        sections = Dictionary(uniqueKeysWithValues: Section.allCases.map { ($0, SectionModel($0)) })
        self[.search].phase = .intro
        search.workspace = workspace
        for s in Self.sharing + [.search] { self[s].ticked = { [weak self] in self?.share($0) } }
        // A file saved more than once is told of there, and not a second time among the large ones.
        self[.copies].arranged = { [weak self] copies in
            guard let ticks = self?[.large].leaveOut(Set(copies.groups.flatMap(\.sets).flatMap(\.extras).map(\.id))), !ticks.isEmpty else { return }
            copies.selection.formUnion(ticks)
        }
        search.elsewhere = { [weak self] in
            guard let self else { return ([], []) }
            return (Set(Self.sharing.flatMap { self[$0].items.map(\.id) }), Self.sharing.reduce(into: []) { $0.formUnion(self[$1].selection) })
        }
        assistant.app = self
        ledger = TrashLedger.load(TrashLedger.file(in: workspace, id: BarControl.mainID))
        refresh()
        Task { await openHistory() }
        Task { await openLooks() }
    }

    subscript(_ s: Section) -> SectionModel { sections[s]! }

    // MARK: Language

    private(set) var language = Language.current
    func speak(_ language: Language) {
        guard language != self.language else { return }
        LanguageChoice.choose(language)
        self.language = language
        MenuWords.shared.soon()
        // The labels under the sentence were worded when it was read.
        ask(search.text)
    }
    private(set) var look = LookChoice.current
    /// Every window of the app follows at once, and the panel in the menu bar, which is another program, is told.
    func wear(_ look: LookChoice) {
        guard look != self.look else { return }
        self.look = look
        LookChoice.current = look
        NSApp.appearance = look.appearance
        BarControl.tellChanged()
    }
    /// For menus, which are redrawn only when something they read from the model changes.
    func say(_ p: Phrase) -> String { p.text(in: language) }

    /// Sections for people who code are shown where there is a sign of it, or where the person asked for them.
    private(set) var showsDeveloper = true
    static let developerKey = "developer.shown"
    func showDeveloper(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.developerKey)
        lookForDeveloper()
        if !on, current.isForDevelopers { current = .home }
    }
    private func lookForDeveloper() {
        let now = UserDefaults.standard.object(forKey: Self.developerKey) as? Bool ?? DeveloperScanner.isUsed(in: workspace)
        if showsDeveloper != now { showsDeveloper = now }
    }
    /// Something may still lead into a hidden section, such as a notification; then its row is there too.
    var rows: [Section] { Section.everyday + (showsDeveloper || current.isForDevelopers ? Section.forDevelopers : []) }

    /// What "Umumiy" and search read. Slow sections stay out of it.
    var parts: [Section] { [.junk, .large, .apps] + (showsDeveloper ? [.agents, .developer] : []) }
    /// Parts that preselect safe things, so "Umumiy" can clean them in one go.
    var safeParts: [Section] { [.junk] + (showsDeveloper ? [.agents, .developer] : []) }

    /// A click in the sidebar.
    func open(row: Section) {
        // A second click on "Umumiy" leads back from the plate.
        if row == .home { isPlateOpen = false }
        current = row
        self[current].look(at: nil)
    }
    /// From the map or the history: the section comes up with that very folder on top, read first if nobody has yet.
    func open(_ section: Section, at path: String) {
        let model = self[section]
        // Before the page appears: a list that changes its order while sliding in keeps the old one.
        model.look(at: URL(filePath: path))
        withAnimation(.spring(duration: 0.4, bounce: 0.12)) { if current == section { inside.enter(section, forFolder: true) } else { current = section } }
        if model.phase == .done, !model.isErasing, !model.isReturning { finish(section) }
        if model.phase == .intro, !isLooking(section) { scan(section) }
    }

    /// Free room changes by itself while the window stays open. One figure for every page, and nothing is drawn again while it reads the same.
    func lookAtRoom() {
        guard let now = DiskSpace.current(at: workspace.home), now.total != disk?.total || Format.size(now.free) != disk.map({ Format.size($0.free) }) else { return }
        disk = now
    }

    func refresh() {
        disk = DiskSpace.current(at: workspace.home)
        lookForDeveloper()
        if let disk { own.look(at: disk); history.look(at: BarStore().history, total: disk.total) }
        lookIntoFreezer()
        lookAtAccess()
        lookIntoTrash()
    }

    /// The Trash may have been emptied in Finder while a finish screen waits, and then nothing is left to erase or to complain about.
    private func lookIntoTrash() {
        for (section, model) in sections where section != .freezer && model.phase == .done && !model.isErasing {
            let left = model.outcome.trashed, gone = left.filter(\.isGone)
            guard !gone.isEmpty else { continue }
            model.outcome.gone.formUnion(gone.map(\.item.id))
            model.notice = nil
            if gone.count == left.count { model.outcome.erased = true }
        }
        keepLedger()
    }

    // MARK: What waits in the Trash

    /// Moved there by earlier clean-ups, and its page is closed.
    @ObservationIgnored private var ledger: [Removed] = []
    /// Those of them surely still there: they take up room until erased, and "Umumiy" says so.
    private(set) var waiting: [Removed] = []
    var asksWaiting = false
    var waitingSize: Int64 { waiting.reduce(0) { $0 + $1.item.size } }

    /// Written down at once: the app may be closed with a result page open.
    private func keepLedger() {
        ledger = TrashLedger.merged(ledger.filter { !$0.isGone })
        let there = ledger.filter(\.isThere)
        if waiting != there { withAnimation(.easeInOut(duration: 0.3)) { waiting = there } }
        let open = sections.values.filter { $0.section != .freezer && $0.phase == .done }.flatMap(\.outcome.trashed)
        TrashLedger.save(ledger + open, to: TrashLedger.file(in: workspace, id: BarControl.mainID))
    }

    /// Its own page on "Umumiy", with the progress and the result every erasing has.
    func eraseWaiting() {
        let model = self[.home], removed = waiting
        guard [.intro, .results].contains(model.phase), !removed.isEmpty else { return }
        let ids = Set(removed.map(\.item.id))
        ledger.removeAll { ids.contains($0.item.id) }
        waiting = []
        model.outcome = Outcome(removed: removed, isOld: true)
        model.notice = nil
        model.sweep = 1
        model.phase = .done
        eraseTrashed(.home)
    }

    /// Also asked every few seconds while somebody is giving the access, so that the note goes by itself.
    func lookAtAccess() {
        let now = Self.access()
        if fullAccess != (now == .given) { fullAccess = now == .given }
        if asksForAccess != (now == .missing) { asksForAccess = now == .missing }
        guard fullAccess else { return }
        // Should it ever be taken away again, the note starts from the beginning.
        for key in [AccessNote.asked, AccessNote.hidden] where UserDefaults.standard.object(forKey: key) != nil { UserDefaults.standard.removeObject(forKey: key) }
    }

    nonisolated static func access() -> FullAccess {
        #if DEBUG
        // `CHINNI_ACCESS=/path`: given as soon as that file is there. Only with a sandbox, or the walk could raise real questions.
        if ProcessInfo.processInfo.environment["CHINNI_SANDBOX"] != nil, let sign = ProcessInfo.processInfo.environment["CHINNI_ACCESS"] {
            return FileManager.default.fileExists(atPath: sign) ? .given : .missing
        }
        #endif
        return .look()
    }
    nonisolated static func hasFullAccess() -> Bool { access() == .given }

    nonisolated static func runningApps() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    // MARK: Scanning

    /// Which sections are being read now, and for whom: "Umumiy", search and the assistant read others too.
    private(set) var filling: [Section: Filling] = [:]
    struct Filling: Equatable { let by: Section; fileprivate let turn = UUID() }
    /// Its list is being read, from its own page or from another.
    func isLooking(_ section: Section) -> Bool { self[section].phase == .scanning || filling[section] != nil }
    /// There is a list to show, even if an empty one.
    func hasLooked(_ section: Section) -> Bool { section == .home ? parts.contains { self[$0].readAt != nil } : self[section].readAt != nil }
    func lookedAt(_ section: Section) -> Date? { section == .home ? parts.compactMap { self[$0].readAt }.min() : self[section].readAt }

    func scan(_ section: Section) {
        let model = self[section]
        // Somebody is reading it already, and the list comes up here as well.
        if let now = filling[section], now.by != section { return }
        model.task?.cancel()
        if section == .home { isPlateOpen = false }
        model.notice = nil
        letGo(of: model)
        model.sweep = 0
        model.progress = ScanProgress()
        model.phase = .scanning
        model.task = Task {
            let began = ContinuousClock.now
            do {
                if section == .home {
                    try await withThrowingTaskGroup(of: Void.self) { group in
                        for part in parts { group.addTask { try await self.fill(part, reportingTo: model) } }
                        try await group.waitForAll()
                    }
                } else {
                    try await fill(section, reportingTo: model)
                }
                // Long enough for the eye to follow the plate even when there is little to read.
                try await Task.sleep(until: began + .seconds(1.6))
                model.phase = .results
            } catch is CancellationError {
                // Whoever cancelled already chose the next phase.
            } catch {
                model.notice = .plain(error.localizedDescription)
                model.phase = hasLooked(section) ? .results : .intro
            }
        }
    }

    private func fill(_ section: Section, reportingTo model: SectionModel) async throws {
        let target = self[section], workspace = workspace, running = Self.runningApps()
        func counter() -> ProgressHandler {
            let share = Share()
            return { p in
                Task { @MainActor in
                    guard model.phase == .scanning else { return }
                    let step = share.advance(to: p)
                    model.progress = ScanProgress(path: p.path, bytesFound: model.progress.bytesFound + step.0, itemsFound: model.progress.itemsFound + step.1)
                }
            }
        }
        let report = counter()
        // Being read on its own page at this moment: that is waited for, not done twice.
        if model.section != section, target.phase == .scanning {
            await target.task?.value
            try Task.checkCancellation()
            return
        }
        // Search or the assistant is at it: their list will do, unless they were stopped.
        let asked = Date.now
        while let now = filling[section], now.by != model.section { try await Task.sleep(for: .milliseconds(50)) }
        if let at = target.readAt, at > asked { return }
        let mine = Filling(by: model.section)
        filling[section] = mine
        defer { if filling[section] == mine { filling[section] = nil } }
        switch section {
        case .home, .search, .assistant: return
        case .map, .history:
            try await readDisk(for: section, progress: report)
            return
        case .agents:
            async let traces = AgentScanner(workspace, runningApps: running).scan(progress: counter())
            var worktrees: [CleanItem] = []
            if let git {
                let scanner = WorktreeScanner(workspace, git: git)
                let repositories = try await scanner.repositories(progress: report)
                Watch.remember(repositories)
                worktrees = try await scanner.scan(repositories, progress: report)
            }
            target.renew(worktrees + (try await traces))
            if git == nil { target.notice = "Bu Macʼda git örnatilmagan, şuning uçun loyiha nusxalari (worktree) tekşirilmadi." }
        case .developer: target.renew(try await DeveloperScanner(workspace, runningApps: running).scan(progress: report))
        case .junk: target.renew(try await JunkScanner(workspace, runningApps: running).scan(progress: report))
        case .large: target.renew(try await LargeFileScanner(workspace).scan(progress: report))
        case .copies: target.renew(try await CopyScanner(workspace).scan(progress: report))
        case .freezer:
            let workspace = workspace
            freezer.show(try await ProjectScanner(workspace).scan(progress: report))
            await Task.detached { Freezer(workspace).tidy() }.value
            freezer.reload(workspace)
            return
        case .apps:
            let apps = try await AppScanner(workspace, runningApps: running, ownBundleID: Bundle.main.bundleIdentifier).scan(progress: report)
            target.renew(apps.flatMap { [$0.app] + $0.leftovers }, apps: apps)
        }
        read.insert(section)
        target.readAt = .now
        // Each part is there as soon as it is read, without waiting for the slowest.
        if target !== model, target.phase == .intro { target.phase = .results }
        keepLook(section)
        refreshSearch()
    }

    // MARK: The last look

    private static let looks = DispatchQueue(label: "looks", qos: .utility)
    private static var version: String { Updates.current }
    private var looksFolder: URL { LastLook.folder(in: workspace, id: BarControl.mainID) }

    /// Written down after every reading and every clean-up, so that it is there again after the app was closed.
    private func keepLook(_ section: Section) {
        let list = self[section]
        guard section == .copies || parts.contains(section) || section.isForDevelopers && section != .freezer, let at = list.readAt else { return }
        let look = LastLook(at: at, items: list.items, apps: list.apps), folder = looksFolder, version = Self.version
        Self.looks.async { look.save(section.rawValue, version: version, in: folder) }
    }
    /// "Umumiy" still opens on the plate and only offers the way to them.
    private func openLooks() async {
        let folder = looksFolder, version = Self.version
        for section in [Section.junk, .large, .copies, .apps, .agents, .developer] {
            guard let look = await Task.detached(priority: .userInitiated, operation: { LastLook.load(section.rawValue, version: version, in: folder) }).value else { continue }
            let list = self[section]
            guard list.readAt == nil, list.phase == .intro, filling[section] == nil else { continue }
            list.show(look.items, apps: look.apps)
            list.readAt = look.at
            list.phase = .results
        }
    }
    func showLastLook() { if self[.home].phase == .intro, hasLooked(.home) { self[.home].phase = .results } }

    /// One walk over the disk serves both the map and the history.
    private func readDisk(for section: Section, isQuiet: Bool = false, progress: @escaping ProgressHandler) async throws {
        let scanner = DiskMapScanner(workspace, fullAccess: Self.hasFullAccess())
        guard let disk = DiskSpace.current(at: workspace.home) else {
            if section == .map { map.show(try await scanner.scan(disk: nil, progress: progress)) }
            return
        }
        let workspace = workspace, since = history.diary.since()
        let found = try await Task.detached(priority: isQuiet ? .utility : .userInitiated) { try await scanner.read(since: since, disk: disk, isQuiet: isQuiet, progress: progress) }.value
        if section == .map { map.show(found.map) }
        lookAtRoom()
        let kept = try await DiaryWork.write((found.reading, found.arrivals), in: workspace)
        // A look that ran behind the finished picture changes its figures, not its place.
        history.show(kept.diary, levels: kept.levels, total: disk.total, anew: !isQuiet)
        if self[.history].phase == .intro { self[.history].phase = .results }
    }

    private func openHistory() async {
        await history.open(in: workspace, id: BarControl.mainID)
        if !history.isEmpty, self[.history].phase == .intro { self[.history].phase = .results }
    }

    /// Looks again without taking the known days off the screen: when asked, or when the last look is some hours old.
    func refreshHistory(always: Bool = false) {
        guard self[.history].phase == .results, !history.isRefreshing else { return }
        guard always || -(history.diary.lastRead ?? .distantPast).timeIntervalSinceNow > 4 * 3600 else { return }
        history.refresh { [self] in try? await readDisk(for: .history, isQuiet: !always) { _ in } }
    }

    /// Turns one scanner's running totals into steps, so several can add up in one counter.
    @MainActor private final class Share {
        private var bytes: Int64 = 0, items = 0
        nonisolated init() {}
        func advance(to p: ScanProgress) -> (Int64, Int) {
            guard p.itemsFound >= items, p.bytesFound >= bytes else { return (0, 0) }
            defer { bytes = p.bytesFound; items = p.itemsFound }
            return (p.bytesFound - bytes, p.itemsFound - items)
        }
    }

    // MARK: Search

    var unread: [Section] { parts.filter { !read.contains($0) } }
    /// Without any list, even an old one.
    var unlooked: [Section] { parts.filter { self[$0].readAt == nil } }
    var isReading: Bool { ([.home, .search, .assistant] + parts).contains { self[$0].phase == .scanning } }

    func ask(_ sentence: String) {
        search.text = sentence
        let model = self[.search]
        if model.phase == .intro || model.phase == .results { model.phase = search.isBlank ? .intro : .results }
        search.look(showingIn: model)
        // With full access reading asks nothing, so nobody has to press a button first. Without it macOS would.
        if fullAccess, !hasReadBySearch, !search.isBlank, !unread.isEmpty {
            hasReadBySearch = true
            readForSearch()
        }
    }
    @ObservationIgnored private var hasReadBySearch = false

    /// What these find search shows too, and a tick set in one place is set in the other.
    private static let sharing: [Section] = [.agents, .developer, .junk, .large, .apps]
    private func share(_ m: SectionModel) {
        if m.section == .search { for s in Self.sharing { self[s].follow(m) } } else { self[.search].follow(m) }
    }

    /// Hands search the newest lists, keeping the sentence and whatever is still ticked.
    private func refreshSearch() {
        let items = [Section.agents, .developer, .junk, .large].flatMap { self[$0].items }
        search.prepare(items: items, apps: self[.apps].apps, home: workspace.home, showingIn: self[.search])
    }

    /// Reads whatever has not been read yet. Results appear part by part.
    func readForSearch() {
        let model = self[.search]
        guard !unread.isEmpty, !isReading, model.phase == .intro || model.phase == .results else { return }
        model.phase = .scanning
        model.task = Task {
            await readUnread(reportingTo: model)
            model.phase = search.isBlank ? .intro : .results
        }
    }

    /// The same for the assistant, which waits for it. If another section is reading already, its lists are worth waiting for.
    func readRest(for section: Section) async {
        while isReading, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
        guard !unread.isEmpty, !Task.isCancelled else { return }
        self[section].phase = .scanning
        await readUnread(reportingTo: self[section])
    }

    private func readUnread(reportingTo model: SectionModel) async {
        let parts = unread
        model.notice = nil
        model.progress = ScanProgress()
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                for part in parts { group.addTask { try await self.fill(part, reportingTo: model) } }
                try await group.waitForAll()
            }
        } catch is CancellationError {
        } catch { model.notice = .plain(error.localizedDescription) }
        if unread.isEmpty, self[.home].phase == .intro { self[.home].phase = .results }
    }

    /// Where the notification leads: a fresh look, unless something is under way there.
    func showWorktrees() {
        current = .agents
        if [.intro, .results].contains(self[.agents].phase) { scan(.agents) }
    }

    /// `chinni://check`, sent by the menu bar. Anyone can send such an address, so it only ever looks and never removes.
    func follow(_ url: URL) {
        guard url.scheme == BarControl.scheme else { return }
        if url.host() == "plate" { showPlate(); return }
        if url.host() == "history" { showHistory(); return }
        if url.host() == "trash" { showWaiting(); return }
        let section: Section? = switch url.host() { case "check": .home; case "map": .map; default: nil }
        guard let section else { return }
        current = section
        guard [.intro, .results].contains(self[section].phase) else { return }
        // A list of today is what was asked for. It says itself when it was read.
        if section == .home, unlooked.isEmpty, let at = lookedAt(.home), -at.timeIntervalSinceNow < 24 * 3600 {
            isPlateOpen = false
            showLastLook()
        } else if section == .map, self[.map].phase == .results, !map.isEmpty, !map.isStale { return } else { scan(section) }
    }

    func showFeedback() { feedback.open(at: current, access: Self.access()) }

    /// The known days come up at once; only an empty diary has to be begun.
    func showHistory() {
        current = .history
        if history.isEmpty, self[.history].phase == .intro { scan(.history) } else { refreshHistory() }
    }

    /// From the menu bar: the question about what lies in the Trash, on the page that has it.
    func showWaiting() {
        current = .home
        isPlateOpen = false
        asksWaiting = !waiting.isEmpty && [.intro, .results].contains(self[.home].phase)
    }

    /// Only when nothing is under way in "Umumiy".
    func showPlate() {
        guard [.intro, .results, .done].contains(self[.home].phase) else { current = .home; return }
        if self[.home].phase == .done { finish(.home) }
        current = .home
        isPlateOpen = true
    }

    /// ⌘R.
    var canRescan: Bool { !isWelcome && ![.search, .assistant].contains(current) && filling[current] == nil && [.intro, .results].contains(self[current].phase) }
    func rescan() {
        guard canRescan else { return }
        if current == .history, self[.history].phase == .results { refreshHistory(always: true) } else { scan(current) }
    }

    func cancel(_ section: Section) {
        let model = self[section]
        model.task?.cancel()
        if section == .search { return }
        // What was found before stays, and of "Umumiy" the parts that were read by now.
        model.phase = (section == .map ? map.isEmpty : section == .history ? history.isEmpty : section == .freezer ? freezer.isEmpty : !hasLooked(section)) ? .intro : .results
    }

    // MARK: Cleaning

    /// Already in the Trash while the rest of a clean-up goes on, so the cube can let go of it piece by piece. The lists change only at its end.
    private(set) var leaving: Set<String> = []
    private(set) var leavingSize: Int64 = 0
    @ObservationIgnored private var befores: [Section: Before] = [:]

    /// Home cleans whatever is ticked in its rows: the safe things by themselves, the rest where the person ticked it.
    func pending(_ section: Section) -> [CleanItem] {
        section == .home ? parts.flatMap { self[$0].selected } : self[section].selected
    }

    /// Those that stayed where they were, once more. The result page then speaks of both tries.
    func retry(_ section: Section) {
        let model = self[section]
        guard model.phase == .done, !model.isErasing, !model.isReturning else { return }
        clean(section, model.outcome.failures.filter(\.canRetry).map(\.item), again: true)
    }

    func clean(_ section: Section) {
        guard self[section].phase == .results else { return }
        clean(section, pending(section), again: false)
    }

    /// Only these, whatever else is ticked there. Copies are cleaned from the page of large files, even when those have not been read.
    func clean(_ section: Section, only items: [CleanItem]) {
        guard [.results, .intro].contains(self[section].phase) else { return }
        clean(section, items, again: false)
    }

    private func clean(_ section: Section, _ items: [CleanItem], again: Bool) {
        let model = self[section]
        guard !items.isEmpty else { return }
        let remover = Remover(workspace, git: git, runningApps: { Self.runningApps() })
        model.sweep = 0.02
        let meter = EraseMeter(items, at: Self.uptime)
        model.meter = meter
        model.phase = .cleaning
        beginWork()
        model.task = Task {
            defer { endWork() }
            var outcome = again ? model.outcome : Outcome(), gone: Set<String> = []
            outcome.failures.removeAll(where: \.canRetry)
            let known = outcome.failures.count
            let began = Date()
            // Told to the screen a few times a second at most: there may be thousands of small things.
            var untold: (ids: Set<String>, size: Int64) = ([], 0), told = Date()
            for (i, item) in items.enumerated() where !meter.wasStopped {
                meter.begin(item)
                defer { meter.end() }
                do {
                    let r = try await Task.detached(priority: .userInitiated) { try await remover.moveToTrash(item) }.value
                    outcome.removed.append(r)
                    gone.insert(item.id)
                    untold.ids.insert(item.id)
                    untold.size += item.size
                } catch SafetyError.missing {
                    gone.insert(item.id)
                    continue
                } catch {
                    outcome.failures.append(RemovalFailure(item: item, error))
                }
                if -told.timeIntervalSinceNow > 0.12, !untold.ids.isEmpty {
                    leaving.formUnion(untold.ids)
                    leavingSize += untold.size
                    untold = ([], 0)
                    told = Date()
                }
                // The broom never outruns the work, and never jumps ahead of the eye.
                model.sweep = min(Double(i + 1) / Double(items.count), max(0.02, Date().timeIntervalSince(began) / 2.8))
            }
            leaving.formUnion(untold.ids)
            leavingSize += untold.size
            // After a stop the plate stays swept as far as the work came.
            while model.sweep < 1, meter.progress.isOver {
                try? await Task.sleep(for: .milliseconds(16))
                model.sweep = min(1, Date().timeIntervalSince(began) / 2.8)
            }
            try? await Task.sleep(for: .milliseconds(650))
            // The same file can be listed in several sections.
            var before = (again ? befores[section] : nil) ?? Before(gone: [], plate: own.life, search: search.remembered, ticks: self[.search].selection)
            before.gone.formUnion(gone)
            for (section, list) in sections where section != .search && !list.items.isEmpty {
                let was = list.copy
                list.drop(gone)
                if list.items.count != was.items.count { before.lists[section] = (before.lists[section]?.was ?? was, Set(list.items.map(\.id))); keepLook(section) }
            }
            // Two clean-ups may go on at once, each with its own things.
            leavingSize = max(0, leavingSize - outcome.removed.reduce(0) { leaving.contains($1.item.id) ? $0 + $1.item.size : $0 })
            leaving.subtract(gone)
            self[.search].selection.subtract(gone)
            search.forget(gone)
            refreshSearch()
            if !outcome.removed.isEmpty {
                map.isStale = true
                if let disk = DiskSpace.current(at: workspace.home) { own.wipe(disk) }
                before.plateAfter = own.life
            }
            befores[section] = before
            outcome.left += items.count - gone.count - (outcome.failures.count - known)
            model.outcome = outcome
            model.notice = outcome.left > 0 ? "Qolgan \(outcome.left) ta narsa joyida turibdi" : nil
            model.meter = nil
            model.phase = .done
            gleam += 1
            refresh()
        }
    }

    /// How things stood before the clean-up whose result is on the screen.
    private struct Before {
        /// And what the clean-up left, to tell a list that was read anew meanwhile.
        var lists: [Section: (was: SectionModel.Copy, left: Set<String>)] = [:]
        var gone: Set<String>
        let plate: PlateLife
        var plateAfter: PlateLife?
        let search: SearchModel.Remembered?, ticks: Set<String>
    }

    /// "Qaytariş": everything of this clean-up that is still in the Trash goes back to where it was, and the lists look as before it.
    func putBack(_ section: Section) {
        let model = self[section], removed = model.outcome.trashed
        guard model.phase == .done, !model.isErasing, !model.isReturning, !removed.isEmpty else { return }
        let remover = Remover(workspace, git: git, runningApps: { Self.runningApps() })
        beginWork()
        model.isReturning = true
        Task {
            // The last one first: a folder made anew for one of them must not stand in the way of another.
            let failed = await Task.detached(priority: .userInitiated) { () -> [(id: String, reason: SafetyError)] in
                removed.reversed().compactMap { r in
                    do { try remover.putBack(r); return nil } catch { return (r.item.id, error as? SafetyError ?? .noPermission) }
                }
            }.value
            endWork()
            model.isReturning = false
            let back = Set(removed.map(\.item.id)).subtracting(failed.map(\.id))
            guard !back.isEmpty else {
                model.notice = Self.whyLost(failed)
                return
            }
            if let before = befores[section] {
                let lost = before.gone.subtracting(back)
                for (section, list) in before.lists {
                    let now = self[section]
                    // Read anew meanwhile, or somebody is cleaning there: what came back shows at the next look.
                    if Set(now.items.map(\.id)) == list.left, [.intro, .results, .done].contains(now.phase) { now.takeBack(list.was, without: lost); keepLook(section) }
                }
                if let was = before.search { search.remember(was, without: lost) }
                self[.search].selection = before.ticks.subtracting(lost)
                // The plate was wiped for nothing.
                if own.life == before.plateAfter { own.takeBack(before.plate) }
            }
            refreshSearch()
            map.isStale = true
            letGo(of: model, keeping: back)
            model.sweep = 0
            model.phase = .results
            let said: Phrase = failed.isEmpty ? "\(back.count) ta narsa joyiga qaytdi" : Self.whyLost(failed)
            model.notice = said
            refresh()
            try? await Task.sleep(for: .seconds(failed.isEmpty ? 6 : 20))
            if model.notice == said, model.phase == .results { model.notice = nil }
        }
    }
    private static func whyLost(_ failed: [(id: String, reason: SafetyError)]) -> Phrase {
        failed.allSatisfy { $0.reason == .placeTaken }
            ? "\(failed.count) tasi Savatda qoldi: örnida yangisi paydo bölgan"
            : "\(failed.count) tasini qaytarib bölmadi, ular Savatda turibdi"
    }

    /// The result page is left, and with it the way back.
    private func letGo(of model: SectionModel, keeping back: Set<String> = []) {
        // What stays in the Trash is not forgotten with the page.
        ledger += model.outcome.trashed.filter { !back.contains($0.item.id) && TrashLedger.holds($0) }
        let removed = model.outcome.removed.filter { !back.contains($0.item.id) && $0.needsSettling }
        model.outcome = Outcome()
        befores[model.section] = nil
        keepLedger()
        guard !removed.isEmpty else { return }
        let remover = Remover(workspace, git: git, runningApps: { [] })
        beginWork()
        Task {
            await Task.detached { for r in removed { remover.settle(r) } }.value
            endWork()
        }
    }
    /// The app is going with a result page still open.
    func settleAll() {
        let remover = Remover(workspace, git: git, runningApps: { [] })
        for m in sections.values { for r in m.outcome.removed where r.needsSettling { remover.settle(r) } }
        // What is still being written down.
        Self.looks.sync {}
    }

    static var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Erases from the Trash only what this app just put there.
    func eraseTrashed(_ section: Section) {
        let model = self[section], removed = model.outcome.trashed, all = model.outcome.removed
        guard !model.isErasing, !model.isReturning, !removed.isEmpty else { return }
        let remover = Remover(workspace, git: git, runningApps: { Self.runningApps() })
        beginWork()
        let meter = EraseMeter(removed, at: Self.uptime)
        model.meter = meter
        model.notice = nil
        let home = workspace.home, before = model.outcome.room?.before ?? DiskSpace.current(at: home)?.free
        Task {
            defer { endWork() }
            let (gone, failed) = await Task.detached(priority: .userInitiated) { () -> (Set<String>, [Removed]) in
                var gone: Set<String> = [], failed: [Removed] = []
                for r in removed where !meter.wasStopped {
                    meter.begin(r.item)
                    do { try remover.erase(r, meter); gone.insert(r.item.id) } catch { failed.append(r) }
                    meter.end()
                }
                // macOS gives the space back a moment later.
                try? await Task.sleep(for: .milliseconds(700))
                return (gone, failed)
            }.value
            model.meter = nil
            defer { refresh() }
            guard model.phase == .done, model.outcome.removed == all else { return }
            model.outcome.gone.formUnion(gone)
            if let before, let after = DiskSpace.current(at: home)?.free { model.outcome.room = .init(before: before, after: after) }
            if failed.isEmpty, gone.count < removed.count {
                model.notice = "Töxtatildi. Qolgan \(removed.count - gone.count) ta narsa Savatda turibdi"
            } else if failed.isEmpty {
                model.outcome.erased = true
                gleam += 1
            } else {
                model.notice = Self.access() == .missing
                    ? "\(failed.count) tasini Savatdan öçirib bölmadi. Savatni Finderʼda böşating yoki Çinniga töliq disk ruxsatini bering."
                    : "\(failed.count) tasini Savatdan öçirib bölmadi. Birozdan keyin qayta urinib köring yoki Savatni Finderʼda böşating."
            }
        }
    }

    /// Read, and nothing is there.
    func isBare(_ section: Section) -> Bool {
        switch section {
        case .home: parts.allSatisfy { self[$0].items.isEmpty } && unlooked.isEmpty
        case .junk, .large, .copies, .apps, .agents, .developer: self[section].items.isEmpty
        case .search, .assistant, .freezer, .map, .history: false
        }
    }

    func finish(_ section: Section) {
        let model = self[section]
        letGo(of: model)
        model.notice = nil
        model.sweep = 0
        if section == .search {
            model.phase = search.isBlank ? .intro : .results
            return
        }
        if section == .freezer {
            model.phase = freezer.isEmpty ? .intro : .results
            return
        }
        // Back to the plan: what is done is marked there, the rest still waits.
        if section == .assistant {
            model.phase = .results
            return
        }
        model.phase = hasLooked(section) ? .results : .intro
    }

    // MARK: The plate

    func plate(for size: CGSize) -> PlateTarget {
        let m = self[current]
        // Search keeps its plate where the sentence put it, reading or not.
        let isOpen = current == .home && isPlateOpen
        // Good news is said under the plate, as after a clean-up.
        let isBare = m.phase == .results && isBare(current)
        let place: Phase = isOpen ? .intro : isBare ? .done : m.phase != .scanning ? m.phase : current == .search ? (search.isBlank ? .intro : .results) : current == .assistant ? .intro : .scanning
        var t = PlateTarget()
        t.style = current.style
        t.gleam = gleam
        t.sweep = m.phase == .cleaning || m.phase == .done ? m.sweep : 0
        t.scanning = m.phase == .scanning
        t.spinning = m.phase == .scanning || m.phase == .cleaning
        t.dust = place == .intro ? 0.20 : 0.28
        // Lighter here, or the inscription could not be read.
        if current == .search { t.dust = place == .intro ? 0.18 : 0.26 }
        if current == .home {
            // The plate of this Mac tells the truth: its dust is the disk's. What a scan finds shows on it too.
            // The thickest still lets the ornament through.
            let found = safeParts.reduce(0) { $0 + self[$1].selectedSize }
            t.dust = own.life.dust * 0.5
            if place == .scanning { t.dust = max(t.dust, 0.30) }
            if [.results, .cleaning, .done].contains(place), found > 0 || place != .results { t.dust = max(t.dust, 0.26 + 0.20 * min(1, Double(found) / 10e9)) }
            t.bloom = own.life.bloom
            if isOpen { t.focus = own.life.isWiped ? plateRing?.span : nil }
        }
        // So small, more dust than this is only dirt.
        if place == .results { t.dust = min(t.dust, 0.14) }
        if isBare, m.notice == nil { t.dust = 0 }
        if current == .assistant { aimAssistant(&t, m) }
        if current == .freezer { aimFreezer(&t, m) }
        if current == .map {
            t.scene = .ornament
            if place == .results { t.dust = 0 }
        }
        let side = Metrics.sidebar, w = max(1, size.width), h = max(1, size.height)
        let space = w - side
        func at(_ x: CGFloat, _ y: CGFloat) { t.center = CGPoint(x: x / w, y: y / h) }
        if isWelcome {
            t.radius = min(h * 0.42, w * 0.235)
            at(w * 0.745, h * 0.5)
            return t
        }
        switch place {
        case .intro where isOpen:
            t.radius = min(h * 0.40, space * 0.275)
            at(side + space * 0.695, h * 0.5)
        case .intro:
            t.radius = min(h * 0.36, space * 0.255)
            at(side + space * 0.70, h * 0.5)
        case .scanning, .cleaning:
            t.radius = min(h * 0.265, space * 0.24)
            at(side + space * 0.5, h * 0.36)
        case .done:
            t.radius = min(h * 0.25, space * 0.21)
            at(side + space * 0.5, h * 0.35)
        case .results:
            // Small and whole beside the number, clear of the panel.
            t.radius = 42
            at(w - 28 - 46, 90)
        }
        return t
    }
}

extension AppModel {
    /// While a plan is on screen, the plate shows how far it is: every ticked row wipes a little more of it.
    private func aimAssistant(_ t: inout PlateTarget, _ m: SectionModel) {
        t.scanning = [.gather, .waiting].contains(assistant.stage) && [.intro, .scanning].contains(m.phase)
        t.spinning = t.scanning || m.phase == .cleaning
        t.dust = m.phase == .intro || m.phase == .scanning ? 0.20 : 0.28
        guard assistant.stage == .plan, m.phase != .intro else { return }
        let share = planShare
        t.isResting = m.phase == .results
        t.sweep = m.phase == .results ? share : m.phase == .done ? m.sweep : share + (1 - share) * m.sweep
    }

    /// Room there is and room the ticked rows would give, out of what was asked for. Without a goal: ticked out of proposed.
    /// A plan about what is running gets cleaner with every step that is done.
    var planShare: Double {
        let m = self[.assistant]
        if m.found == 0, let plan = assistant.plan {
            let all = plan.steps.reduce(0) { n, s in switch s.kind { case .quit(let p): n + p.count; case .stop(let l): n + l.count; default: n } }
            return all == 0 ? 1 : 0.3 + 0.7 * Double(assistant.acts.values.count { $0 == .done }) / Double(all)
        }
        if let goal = assistant.plan?.goal, goal > 0 { return min(1, Double((disk?.free ?? 0) + m.selectedSize) / Double(goal)) }
        return m.found > 0 ? Double(m.selectedSize) / Double(m.found) : 0
    }
}

enum Metrics {
    static let sidebar: CGFloat = 244
    static let gutter: CGFloat = 44
}
