import Foundation

/// What each day brought to the disk and took from it.
///
/// Two readings tell *how much* every owner grew. The dates of the files tell *on which day*.
/// Before the first reading only the files that are still here can be dated, so those days are marked as traced:
/// what came and went in the meantime left no trace.
public struct DiskDiary: Codable, Sendable, Equatable {
    public struct Change: Codable, Sendable, Equatable {
        public var owner: DiskOwner
        public var bytes: Int64
        public var place: String?
        public init(_ owner: DiskOwner, _ bytes: Int64, place: String? = nil) { self.owner = owner; self.bytes = bytes; self.place = place }
    }
    public struct Page: Codable, Sendable, Equatable {
        public var day: Int
        /// Biggest first; what went comes last.
        public var changes: [Change]
        public var isTraced: Bool
        public init(day: Int, changes: [Change], isTraced: Bool = false) { self.day = day; self.changes = changes; self.isTraced = isTraced }
        public var added: Int64 { changes.reduce(0) { $0 + max(0, $1.bytes) } }
        public var removed: Int64 { changes.reduce(0) { $0 - min(0, $1.bytes) } }
    }

    /// The day of the first reading.
    public private(set) var started: Int?
    /// Closed for good: a later reading has taken over from the one that ended them.
    private var settled: [Page] = []
    /// Since `base`. Worked out anew by each reading of the same day.
    private var open: [Page] = []
    private var base: DiskReading?
    private var latest: DiskReading?

    static let memory = 90, traces = 30
    /// Smaller changes are kept as one.
    static let least: Int64 = 20_000_000

    public init() {}
    public var isEmpty: Bool { latest == nil }
    public var lastRead: Date? { latest?.at }

    /// Every day that had something, oldest first.
    public var pages: [Page] {
        var out: [Int: Page] = [:]
        for page in settled + open {
            guard let have = out[page.day] else { out[page.day] = page; continue }
            out[page.day] = Page(day: page.day, changes: Self.merged(have.changes + page.changes), isTraced: have.isTraced && page.isTraced)
        }
        return out.values.sorted { $0.day < $1.day }
    }

    /// The reading a new one is measured against: the last one of an earlier day.
    private func base(for now: Date) -> DiskReading? {
        guard let latest else { return nil }
        return DiskHistory.day(latest.at) < DiskHistory.day(now) ? latest : base
    }
    /// How far back the files have to be dated.
    public func since(_ now: Date = .now) -> Date { base(for: now)?.at ?? Calendar.current.startOfDay(for: now.addingTimeInterval(-Double(Self.traces - 1) * 86_400)) }

    /// `levels` is the free space at the end of each day. It helps to date what left no file behind, such as a clean-up.
    public mutating func note(_ reading: DiskReading, arrivals: [Arrival], levels: DiskHistory = DiskHistory()) {
        // Two readings can run side by side: a slow one that began earlier and ends later has nothing to add.
        if let latest, latest.at > reading.at, latest.at.timeIntervalSince(reading.at) < 86_400 { return }
        let today = DiskHistory.day(reading.at), before = base(for: reading.at)
        // A clock set back would otherwise leave pages from the future.
        if let latest, latest.at > reading.at { self = DiskDiary() }
        else if before == latest { settled = pages }
        base = isEmpty ? nil : before
        latest = reading
        started = started ?? today
        open = base.map { Self.compare($0, reading, arrivals, levels) } ?? Self.trace(arrivals)
        settled.removeAll { $0.day <= today - Self.memory }
    }

    private static func trace(_ arrivals: [Arrival]) -> [Page] {
        Dictionary(grouping: arrivals, by: \.day).map { day, all in Page(day: day, changes: merged(all.map { Change($0.owner, $0.bytes, place: $0.place) }), isTraced: true) }
    }

    private static func compare(_ a: DiskReading, _ b: DiskReading, _ arrivals: [Arrival], _ levels: DiskHistory) -> [Page] {
        let first = DiskHistory.day(a.at), last = DiskHistory.day(b.at)
        let old = a.sizes(comparedWith: b), new = b.sizes(comparedWith: a)
        var pages: [Int: [Change]] = [:]
        var undated: [Change] = []
        for owner in Set(old.keys).union(new.keys) {
            let grown = (new[owner] ?? 0) - (old[owner] ?? 0)
            guard grown > 0 else { if grown < 0 { undated.append(Change(owner, grown)) }; continue }
            let came = arrivals.filter { $0.owner == owner && (first...last).contains($0.day) }, all = came.reduce(0) { $0 + $1.bytes }
            // Some of what came replaced something older. Only the growth counts.
            let share = min(1, Double(grown) / Double(max(1, all)))
            var left = grown
            for c in came {
                let part = min(left, Int64(Double(c.bytes) * share))
                left -= part
                if part > 0 { pages[c.day, default: []].append(Change(owner, part, place: c.place)) }
            }
            // The rest grew inside files that were already here, as the disk of a virtual machine does.
            if left > 0 { undated.append(Change(owner, left)) }
        }

        // What is still open on each day, judged by the free space, takes the undated ones, biggest first.
        var open: [Int: Int64] = [:]
        if last > first {
            var free = a.free
            for day in first...last {
                guard let end = day == last ? b.free : levels.days.first(where: { $0.day == day })?.free else { continue }
                open[day] = free - end - (pages[day] ?? []).reduce(0) { $0 + $1.bytes }
                free = end
            }
        }
        for c in undated.sorted(by: { abs($0.bytes) > abs($1.bytes) }) {
            let best = open.max { ($0.value * c.bytes.signum(), $0.key) < ($1.value * c.bytes.signum(), $1.key) }
            let day = best.flatMap { $0.value.signum() == c.bytes.signum() ? $0.key : nil } ?? last
            open[day, default: 0] -= c.bytes
            pages[day, default: []].append(c)
        }
        return pages.map { Page(day: $0, changes: merged($1)) }
    }

    /// One line for each owner, the tiny ones together.
    private static func merged(_ changes: [Change]) -> [Change] {
        var sums: [DiskOwner: Change] = [:], tiny: Int64 = 0
        for c in changes {
            guard var have = sums[c.owner] else { sums[c.owner] = c; continue }
            // The place of the bigger part speaks for both.
            if c.place != nil, have.place == nil || c.bytes > have.bytes { have.place = c.place }
            have.bytes += c.bytes
            sums[c.owner] = have
        }
        var out = sums.values.filter { c in
            guard abs(c.bytes) < least || c.owner == .small else { return true }
            tiny += c.bytes
            return false
        }
        if tiny != 0 { out.append(Change(.small, tiny)) }
        return out.sorted { ($0.bytes, $1.owner.word) > ($1.bytes, $0.owner.word) }
    }
}

// MARK: The answer

/// Why the disk filled up, in one sentence.
public enum DiskAnswer: Equatable, Sendable {
    /// One day stands out.
    case day(Int, DiskOwner, Int64)
    /// Nobody took much at once, but one owner took it little by little.
    case slowly(DiskOwner, Int64, days: Int)
    /// Nothing worth a word.
    case quiet
}

public struct DiskSum: Equatable, Sendable, Identifiable {
    public var id: DiskOwner { owner }
    public var owner: DiskOwner
    public var added: Int64
    public var removed: Int64
    /// The day it grew most, and where.
    public var peak: Int
    public var place: String?
    public var net: Int64 { added - removed }
    public init(owner: DiskOwner, added: Int64, removed: Int64, peak: Int, place: String?) {
        self.owner = owner; self.added = added; self.removed = removed; self.peak = peak; self.place = place
    }
}

extension DiskDiary {
    /// Less than this is not an answer to "why is my disk full".
    static let notable: Int64 = 1_000_000_000

    /// Everyone who changed something in these days, whoever brought most first.
    public static func sums(_ pages: [Page]) -> [DiskSum] {
        var out: [DiskOwner: (sum: DiskSum, best: Int64)] = [:]
        for page in pages {
            for c in page.changes {
                var o = out[c.owner] ?? (DiskSum(owner: c.owner, added: 0, removed: 0, peak: page.day, place: c.place), 0)
                if c.bytes > 0 { o.sum.added += c.bytes } else { o.sum.removed -= c.bytes }
                if c.bytes > o.best { o.best = c.bytes; o.sum.peak = page.day; o.sum.place = c.place }
                out[c.owner] = o
            }
        }
        return out.values.map(\.sum).sorted { ($0.added, $0.net, $1.owner.word) > ($1.added, $1.net, $0.owner.word) }
    }

    public func pages(last days: Int, today: Int = DiskHistory.day()) -> [Page] { pages.filter { $0.day > today - days && $0.day <= today } }

    /// The last week first. Only when it was quiet, the whole month.
    public func answer(today: Int = DiskHistory.day()) -> DiskAnswer {
        for days in [7, Self.traces] {
            let pages = pages(last: days, today: today)
            let jumps = pages.flatMap { page in page.changes.filter { $0.bytes >= Self.notable && $0.owner != .small && stays($0, since: page.day, in: pages) }.map { (day: page.day, change: $0) } }
            // Of two that weigh about the same, the one with a name helps more.
            func weight(_ c: Change) -> Int64 { [.system, .shared, .swap].contains(c.owner) ? c.bytes / 2 : c.bytes }
            let top = jumps.max { (weight($0.change), $0.day) < (weight($1.change), $1.day) }
            let slow = Self.sums(pages).filter { $0.net >= Self.notable && $0.owner != .small }.max { weight(Change($0.owner, $0.net)) < weight(Change($1.owner, $1.net)) }
            if let top, slow.map({ $0.owner == top.change.owner ? $0.net < top.change.bytes * 2 : $0.net < top.change.bytes * 3 }) ?? true { return .day(top.day, top.change.owner, top.change.bytes) }
            if let slow { return .slowly(slow.owner, slow.net, days: days) }
        }
        return .quiet
    }

    /// What has been cleaned away since explains nothing.
    private func stays(_ c: Change, since day: Int, in pages: [Page]) -> Bool {
        let gone = pages.filter { $0.day >= day }.flatMap(\.changes).reduce(0) { $1.owner == c.owner && $1.bytes < 0 ? $0 - $1.bytes : $0 }
        return gone * 2 < c.bytes
    }
}

// MARK: On the disk

extension DiskDiary {
    /// Kept next to the app's own files, on this Mac only.
    public static func file(in w: Workspace, id: String) -> URL { w.library.appending(path: "Application Support/\(id)/diary") }

    public static func load(_ file: URL) -> DiskDiary {
        guard let packed = try? Data(contentsOf: file) as NSData, let data = try? packed.decompressed(using: .lzfse) as Data,
              let diary = try? PropertyListDecoder().decode(DiskDiary.self, from: data) else { return DiskDiary() }
        return diary
    }
    public func save(_ file: URL) throws {
        let coder = PropertyListEncoder()
        coder.outputFormat = .binary
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (coder.encode(self) as NSData).compressed(using: .lzfse).write(to: file, options: .atomic)
    }

    /// The app, the menu bar and the daily look may all want to write. Whoever comes second leaves it to the first.
    public static func alone<T>(_ file: URL, _ work: () async throws -> T) async rethrows -> T? {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let fd = Darwin.open(file.path + ".lock", O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { return nil }
        return try await work()
    }
}
