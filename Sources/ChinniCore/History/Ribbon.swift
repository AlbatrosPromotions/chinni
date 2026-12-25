import Foundation

/// The last thirty days laid out as a woven ribbon: what came stands up from the lower edge, what went hangs from the upper one.
/// Heights are shares of the cloth and all follow one scale, so any two can be compared by eye.
public struct Ribbon: Equatable, Sendable {
    public struct Stitch: Equatable, Sendable {
        public var owner: DiskOwner
        public var bytes: Int64
        public var from: Double, to: Double
    }
    public struct Column: Equatable, Sendable, Identifiable {
        public var id: Int { day }
        public var day: Int
        /// From the edge inwards, biggest first.
        public var came: [Stitch]
        public var went: [Stitch]
        public var added: Int64
        public var removed: Int64
        public var isTraced: Bool
    }

    public static let days = 30
    /// Farther away than this the full day is only told in words: a forecast for next month is no promise.
    public static let sight = 14
    /// The most parts one day is drawn with.
    public static let most = 6
    /// The busiest day leaves some bare cloth between what came and what went.
    static let room = 0.90
    /// A quiet month stays low instead of being blown up to look like a stormy one.
    static let least: Int64 = 3_000_000_000

    public private(set) var columns: [Column] = []
    /// Who gets a colour of its own, biggest first.
    public private(set) var owners: [DiskOwner] = []
    /// What the whole height of the cloth stands for.
    public private(set) var height: Int64 = least
    /// Days left until the disk is full, if that is near.
    public private(set) var ahead: Int?

    public init(_ diary: DiskDiary, forecast: DiskHistory.Forecast = .steady, today: Int = DiskHistory.day()) {
        let pages = Dictionary(diary.pages(last: Self.days, today: today).map { ($0.day, $0) }, uniquingKeysWith: { $1 })
        let started = diary.started ?? today
        owners = DiskDiary.sums(Array(pages.values)).filter { !$0.owner.isVague && $0.added > 0 }.map(\.owner)
        let busiest = pages.values.map { $0.added + $0.removed }.max() ?? 0
        height = max(Self.least, Int64(Double(busiest) / Self.room))
        columns = (today - Self.days + 1...today).map { day in
            let page = pages[day], all = page?.changes ?? []
            return Column(day: day, came: stitches(all.filter { $0.bytes > 0 }), went: stitches(all.filter { $0.bytes < 0 }),
                          added: page?.added ?? 0, removed: page?.removed ?? 0, isTraced: page?.isTraced ?? (day < started))
        }
        if case .fills(let days, _) = forecast, days <= Self.sight { ahead = max(1, days) }
    }

    private func stitches(_ changes: [DiskDiary.Change]) -> [Stitch] {
        var parts = changes.map { DiskDiary.Change($0.owner, abs($0.bytes)) }.sorted { ($0.bytes, $1.owner.word) > ($1.bytes, $0.owner.word) }
        if parts.count > Self.most {
            let rest = parts[(Self.most - 1)...].reduce(0) { $0 + $1.bytes }
            parts = parts[..<(Self.most - 1)] + [DiskDiary.Change(.small, rest)]
        }
        var at = 0.0
        return parts.map { p in
            let from = at
            at += Double(p.bytes) / Double(height)
            return Stitch(owner: p.owner, bytes: p.bytes, from: from, to: at)
        }
    }

    public subscript(day: Int) -> Column? { columns.first { $0.day == day } }
    /// The day that brought most.
    public var peak: Column? { columns.max { ($0.added, $0.day) < ($1.added, $1.day) }.flatMap { $0.added > 0 ? $0 : nil } }
    /// The first day that was measured and not traced, if both kinds are on the cloth.
    public var seam: Int? {
        guard let i = columns.firstIndex(where: { !$0.isTraced }), i > 0 else { return nil }
        return columns[i].day
    }
}

extension DiskOwner {
    /// Speaks of no program and no folder in particular, so it never gets a colour of its own.
    public var isVague: Bool { [.small, .system, .shared].contains(self) }
}
