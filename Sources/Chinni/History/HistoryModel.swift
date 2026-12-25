import ChinniCore
import Foundation
import Observation

/// What the disk's diary says, laid out for the screen.
@MainActor @Observable
final class HistoryModel {
    private(set) var diary = DiskDiary()
    private(set) var ribbon = Ribbon(DiskDiary())
    private(set) var forecast = DiskHistory.Forecast.learning(days: 5)
    private(set) var answer = DiskAnswer.quiet
    /// A quiet look is under way while the last known days stay on the screen.
    private(set) var isRefreshing = false
    /// Grows whenever the ribbon should be woven anew.
    private(set) var weaving = 0
    /// The day under the pointer, and the one that was clicked.
    var hovered: Int?
    var picked: Int?
    /// The owner whose row is under the pointer.
    var lit: DiskOwner?

    @ObservationIgnored private(set) var keeper: DiaryKeeper?
    @ObservationIgnored private var total: Int64 = 0
    @ObservationIgnored private var refreshing: Task<Void, Never>?

    var isEmpty: Bool { diary.isEmpty }
    var today: Int { ribbon.columns.last?.day ?? DiskHistory.day() }

    func open(in w: Workspace, id: String) async {
        let keeper = DiaryKeeper(DiskDiary.file(in: w, id: id))
        self.keeper = keeper
        let found = await Task.detached(priority: .utility) { keeper.load() }.value
        if !found.isEmpty, diary.isEmpty { show(found, levels: BarStore().history) }
    }

    /// `anew` weaves it from the first day, otherwise only the figures change.
    func show(_ diary: DiskDiary, levels: DiskHistory, total: Int64? = nil, anew: Bool = true) {
        self.diary = diary
        if let total { self.total = total }
        look(at: levels)
        answer = diary.answer()
        if let picked, ribbon[picked] == nil { self.picked = nil }
        if anew { weaving += 1 }
    }

    /// The free space is noted more often than the disk is read.
    func look(at levels: DiskHistory, total: Int64? = nil) {
        if let total { self.total = total }
        guard self.total > 0 else { return }
        let next = levels.forecast(total: self.total)
        if next != forecast { forecast = next }
        let laid = Ribbon(diary, forecast: next)
        if laid != ribbon { ribbon = laid }
    }

    /// Reads the disk with one quiet thread while the known days stay in place.
    func refresh(_ work: @escaping @MainActor () async -> Void) {
        guard !isRefreshing else { return }
        isRefreshing = true
        refreshing = Task {
            await work()
            isRefreshing = false
        }
    }

    // MARK: What the list shows

    var rows: [DiskSum] {
        let pages = picked.map { day in diary.pages.filter { $0.day == day } } ?? diary.pages(last: Ribbon.days, today: today)
        // What only moved back and forth by crumbs is not worth a line.
        return DiskDiary.sums(pages).filter { $0.added + $0.removed >= 1_000_000 }.sorted { ($0.owner.isVague ? 1 : 0, -$0.added, -$0.removed) < ($1.owner.isVague ? 1 : 0, -$1.added, -$1.removed) }
    }

    func step(_ by: Int) {
        let days = ribbon.columns.map(\.day)
        guard let first = days.first, let last = days.last else { return }
        let from = picked ?? hovered ?? (by < 0 ? last + 1 : first - 1)
        picked = min(last, max(first, from + by))
        hovered = nil
    }

    // MARK: Colours

    /// Where the colour of an owner lies in `inks`. The biggest six have a blue each, everyone else is grey.
    func ink(of owner: DiskOwner) -> Int { Self.ink(of: owner, in: ribbon) }
    static func ink(of owner: DiskOwner, in ribbon: Ribbon) -> Int {
        if owner.isVague { return inks.count - 1 }
        guard let i = ribbon.owners.firstIndex(of: owner) else { return inks.count - 2 }
        return i < MapScene.glazes.count ? i : MapScene.glazes.count + (i - MapScene.glazes.count) % 3
    }
    static let inks: [SIMD3<Float>] = MapScene.glazes + [[0.430, 0.465, 0.520], [0.590, 0.615, 0.655], [0.340, 0.375, 0.430], [0.520, 0.545, 0.585], [0.690, 0.705, 0.730]]
}
