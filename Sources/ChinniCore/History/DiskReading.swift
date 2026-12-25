import Foundation

/// How much each owner held at one moment. Two of these tell who took the space in between.
public struct DiskReading: Codable, Sendable, Equatable {
    public struct Root: Codable, Sendable, Equatable {
        public var owner: DiskOwner
        public var size: Int64
        public init(owner: DiskOwner, size: Int64) { self.owner = owner; self.size = size }
    }
    public var at: Date
    public var total: Int64
    public var free: Int64
    /// Where each owner's parts begin, "~" standing for the home folder.
    public var roots: [String: Root]
    /// Folders macOS did not let us open. What lies in them counts as the system's.
    public var closed: Set<String>
    public init(at: Date, total: Int64, free: Int64, roots: [String: Root], closed: Set<String> = []) {
        self.at = at; self.total = total; self.free = free; self.roots = roots; self.closed = closed
    }

    /// Something that could be read only once would look like growth, or like a clean-up. It is left with the system on both sides.
    func sizes(comparedWith other: DiskReading) -> [DiskOwner: Int64] {
        let hidden = closed.symmetricDifference(other.closed)
        func isHidden(_ path: String) -> Bool { !hidden.isEmpty && hidden.contains { path == $0 || path.hasPrefix($0 + "/") } }
        var out: [DiskOwner: Int64] = [:], read: Int64 = 0
        for (path, root) in roots where !isHidden(path) {
            out[root.owner, default: 0] += root.size
            read += root.size
        }
        out[.system, default: 0] += max(0, total - free) - read
        return out
    }
}

/// Files that appeared on one day and are still here.
public struct Arrival: Sendable, Equatable {
    public var owner: DiskOwner
    public var day: Int
    public var bytes: Int64
    /// The folder that holds most of them.
    public var place: String?
    public init(owner: DiskOwner, day: Int, bytes: Int64, place: String? = nil) { self.owner = owner; self.day = day; self.bytes = bytes; self.place = place }
}

/// Finds the day a moment belongs to without asking the calendar for every file.
struct DayFinder: Sendable {
    /// Ascending, with the number of the day that begins there.
    private let starts: [(at: Int, day: Int)]
    /// Nothing before this counts.
    let since: Int

    init(since: Date, now: Date = .now, calendar: Calendar = .current) {
        self.since = Int(since.timeIntervalSince1970.rounded(.up))
        var out: [(Int, Int)] = [], at = calendar.startOfDay(for: since)
        while at <= now, out.count < 400 {
            out.append((Int(at.timeIntervalSince1970), DiskHistory.day(at, calendar)))
            at = calendar.startOfDay(for: calendar.date(byAdding: .hour, value: 36, to: at)!)
        }
        starts = out
    }
    /// A file from the future, after the clock was wrong, belongs to no day.
    func day(_ moment: Int, until end: Int) -> Int? {
        guard moment >= since, moment <= end else { return nil }
        return starts.last { $0.at <= moment }?.day
    }
}
