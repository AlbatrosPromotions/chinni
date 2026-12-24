import Foundation

/// Decides when worktrees filling the disk are worth a word. It only looks; nothing is ever removed from here.
public struct PileWatch: Sendable {
    public struct Pile: Sendable, Equatable {
        /// Worktrees the person could remove, whether at once or after a look.
        public var bytes: Int64
        /// The part known to be safe: pushed worktrees, and caches of those that stay.
        public var safe: Int64
        public init(bytes: Int64, safe: Int64) { self.bytes = bytes; self.safe = safe }

        public init(_ items: [CleanItem]) {
            let ids = Set(items.filter { $0.verdict != .blocked }.map(\.id))
            self.init(bytes: items.reduce(0) { $1.verdict != .blocked && $1.parentID.map(ids.contains) != true ? $0 + $1.size : $0 },
                      safe: items.reduce(0) { $1.verdict == .safe ? $0 + $1.size : $0 })
        }
    }

    /// The last notice, so that the same news is not repeated.
    public struct Told: Sendable, Equatable {
        public var date: Date
        public var bytes: Int64
        public init(date: Date, bytes: Int64) { self.date = date; self.bytes = bytes }
    }

    private static let day: TimeInterval = 86_400

    /// Below a fifth free the disk has begun to fill. Above that worktrees are not even looked at.
    public static func isFilling(_ disk: DiskSpace) -> Bool { disk.total > 0 && disk.free < disk.total / 5 }

    /// The less room is left, the smaller the pile that matters: 10 GB with plenty left, 2 GB when almost none is.
    public static func enough(_ disk: DiskSpace) -> Int64 { max(2_000_000_000, min(10_000_000_000, disk.free / 8)) }

    /// Never more than once a week, and after that only if the pile grew by a quarter or a month went by.
    public static func mayTell(_ pile: Pile, told: Told?, now: Date = .now) -> Bool {
        guard let told else { return true }
        let quiet = now.timeIntervalSince(told.date)
        // A clock set back must not silence it for good.
        if quiet < 0 { return true }
        return quiet >= 7 * day && (quiet >= 30 * day || pile.bytes >= told.bytes + told.bytes / 4)
    }

    public static func shouldTell(_ pile: Pile, disk: DiskSpace, told: Told?, now: Date = .now) -> Bool {
        isFilling(disk) && pile.bytes >= enough(disk) && mayTell(pile, told: told, now: now)
    }
}
