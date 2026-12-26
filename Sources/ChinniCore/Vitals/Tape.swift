import Foundation

/// The whole Mac during one second that has passed.
public struct Second: Sendable, Equatable, Identifiable {
    public var id: Date { at }
    /// When it ended.
    public var at = Date.now
    /// How long it really was. Longer than a second when the Mac was too busy even to be watched.
    public var span = 1.0
    /// Share of all cores, 0 to 1.
    public var load = 0.0
    /// Bytes in use.
    public var memory: Int64 = 0
    /// Bytes a second.
    public var read = 0.0, written = 0.0, down = 0.0, up = 0.0
    /// Memory carried to the disk and back, bytes a second. Nothing makes a Mac feel stuck like this does.
    public var swapped = 0.0
    public var watts: Double?
    /// What the developer's tools took of all cores, 0 to 1.
    public var tools = 0.0
    /// Nothing answered for a while.
    public var isFrozen = false
    public var disk: Double { read + written }
    public var network: Double { down + up }
    public init() {}

    /// The same time in `count` equal columns for a chart, the last one being now. Each column holds its highest second, so that no peak gets lost,
    /// or its freeze. A second that lasted longer fills every column it covers; where the Mac slept a column stays empty.
    /// Columns stand still in time: as the chart moves on, a peak keeps its shape.
    public static func columns(_ all: [Second], width: Double, count: Int, now: Date = .now, by value: (Second) -> Double) -> [Second?] {
        var out = [Second?](repeating: nil, count: count)
        let end = Int((now.timeIntervalSinceReferenceDate / width).rounded(.down))
        for s in all {
            // An ordinary second belongs to one column, though it may touch two.
            let isLong = s.span > 1.5, ended = s.at.timeIntervalSinceReferenceDate, to = isLong ? ended : ended - s.span / 2, from = isLong ? ended - s.span : to
            let a = max(0, Int((from / width).rounded(.down)) - end + count - 1), b = min(count - 1, Int((to / width).rounded(.down)) - end + count - 1)
            guard a <= b else { continue }
            for i in a...b {
                guard let old = out[i] else { out[i] = s; continue }
                if s.isFrozen != old.isFrozen ? s.isFrozen : value(s) > value(old) { out[i] = s }
            }
        }
        return out
    }
}

extension [Second?] {
    /// Where a press at column `i` leads. Nobody hits a peak two points wide, so a freeze or a clear peak close by is what was meant.
    public func meant(at i: Int, within reach: Int, by value: (Second) -> Double) -> Int? {
        guard !isEmpty else { return nil }
        let i = Swift.min(count - 1, Swift.max(0, i)), near = indices.filter { abs($0 - i) <= reach && self[$0] != nil }
        let closest = near.min { abs($0 - i) < abs($1 - i) }
        if let frozen = near.filter({ self[$0]!.isFrozen }).min(by: { abs($0 - i) < abs($1 - i) }) { return frozen }
        guard let closest, let top = near.max(by: { (value(self[$0]!), -abs($0 - i)) < (value(self[$1]!), -abs($1 - i)) }) else {
            // Nothing was written down there: the nearest time that was.
            return indices.filter { self[$0] != nil }.min { abs($0 - i) < abs($1 - i) }
        }
        return value(self[top]!) > value(self[closest]!) * 1.25 ? top : closest
    }
}

/// One such second together with who was at work in it.
public struct Moment: Sendable, Equatable {
    public enum Strain: Sendable, Equatable { case none, processor, memory, disk }
    public var second: Second
    /// What the Mac was short of.
    public var strain: Strain
    /// Everyone worth naming, in no order.
    public var programs: [Program]
    public init(second: Second, strain: Strain = .none, programs: [Program]) { self.second = second; self.strain = strain; self.programs = programs }

    public func busiest(by weight: (Program) -> Double) -> [Program] { programs.filter { weight($0) > 0 }.sorted { weight($0) > weight($1) } }
    /// Who is to blame, if anybody.
    public var culprit: Program? {
        switch strain {
        case .none: nil
        case .processor: busiest { $0.cpu }.first
        // Whoever has just grown pushed the others out. One that has long been big did not.
        case .memory: busiest { $0.grown > 500_000_000 ? Double($0.grown) : 0 }.first ?? busiest { Double($0.memory) }.first
        case .disk: busiest { $0.disk }.first
        }
    }
}

/// The Mac did not answer for this long.
public struct Freeze: Sendable, Equatable, Identifiable {
    public var id: Date { began }
    public var began: Date
    public var length: Double
    public var moment: Moment
    public init(began: Date, length: Double, moment: Moment) { self.began = began; self.length = length; self.moment = moment }
}

/// The last hour, second by second. Plain figures only; `Recorder` fills it.
struct Tape {
    /// An app or a service as a person knows it. Kept after it has ended, so that the past can still be named.
    struct Who: Hashable {
        var key: String, name: String, bundle: String, head: Running.ID, isSystem: Bool, tool: Tool?, isOfXcode = false
        var isTool: Bool { tool != nil || key == "simulator" || Program.runsContainers(name, bundle) }
    }
    /// What one of them did, per second.
    struct Share: Equatable { var who: Int32, cpu: Float = 0, disk: Float = 0, network: Float = 0, memory: Float = 0, inside: [String] = [] }

    struct Frame {
        /// Seconds since the Mac started, sleep included.
        var at: Double
        var span: Float
        var load: Float, memory: Float, read: Float, written: Float, down: Float, up: Float, swapped: Float
        /// Below zero when the Mac does not say.
        var watts: Float
        var isFrozen = false
        /// macOS itself said that memory had run out.
        var isShort = false
        /// Who did it since the last frame that has this. nil while everything was calm and nobody was asked.
        var shares: [Share]?
    }

    let room: Double
    /// What the clock on the wall says when the other one says nothing. Kept, so that the same second has the same time whenever it is asked about.
    var zero = Date.now.timeIntervalSince1970 - Clock.now
    private(set) var frames: [Frame] = []
    private(set) var people: [Who] = []
    private var numbers: [String: Int32] = [:]

    init(room: Double = 3600) { self.room = room }

    mutating func number(of who: Who) -> Int32 {
        if let n = numbers[who.key] {
            // The same app opened again is another process.
            if people[Int(n)] != who { people[Int(n)] = who }
            return n
        }
        people.append(who)
        numbers[who.key] = Int32(people.count - 1)
        return Int32(people.count - 1)
    }

    mutating func add(_ f: Frame) {
        frames.append(f)
        // In portions, or every second would move the whole hour.
        if let first = frames.first, f.at - first.at > room * 1.1 { frames.removeFirst(index(at: f.at - room)) }
    }

    /// The first frame that ended at this time or later.
    func index(at t: Double) -> Int {
        var low = 0, high = frames.count
        while low < high {
            let mid = (low + high) / 2
            if frames[mid].at < t { low = mid + 1 } else { high = mid }
        }
        return low
    }

    /// The frame that covers this time, or the nearest one when the Mac slept then.
    func nearest(to t: Double) -> Int? {
        guard !frames.isEmpty else { return nil }
        let i = min(index(at: t), frames.count - 1)
        return i > 0 && frames[i].at - Double(frames[i].span) > t && frames[i].at - t > t - frames[i - 1].at ? i - 1 : i
    }

    /// Frames of the last so many seconds.
    func tail(_ seconds: Double, now: Double) -> ArraySlice<Frame> { frames[index(at: now - seconds)...] }

    /// Who was at work in this frame, in cores of that very second.
    func shares(at i: Int) -> [Share] {
        // Asked later, about all the time since the last asking. If nobody has been asked since, the last answer is the best there is.
        guard let j = frames[i...].firstIndex(where: { $0.shares != nil }) else { return frames[..<i].last { $0.shares != nil }?.shares ?? [] }
        let from = frames[..<j].lastIndex { $0.shares != nil }.map { $0 + 1 } ?? 0
        guard from < j, let all = frames[j].shares else { return frames[j].shares ?? [] }
        // Whoever worked in that time worked when the Mac was busy, not evenly.
        func mean(_ value: (Frame) -> Float) -> Float {
            let spans = frames[from...j].reduce(0) { $0 + $1.span }
            return spans > 0 ? frames[from...j].reduce(0) { $0 + value($1) * $1.span } / spans : 0
        }
        let load = mean(\.load), disk = mean { $0.read + $0.written }
        let byLoad = load > 0 ? frames[i].load / load : 1, byDisk = disk > 0 ? (frames[i].read + frames[i].written) / disk : 1
        return all.map { var s = $0; s.cpu *= byLoad; s.disk *= byDisk; return s }
    }

    /// What the developer's tools took in each frame from `start` on, in cores. An app that runs them, such as a terminal, counts while they are at work in it.
    func tools(from start: Int) -> [Double] {
        let known = people.map(\.isTool)
        func sum(_ all: [Share]) -> Double { all.reduce(0) { known[Int($1.who)] || !$1.inside.isEmpty ? $0 + Double($1.cpu) : $0 } }
        var out: [Double] = [], from = frames[..<start].lastIndex { $0.shares != nil }.map { $0 + 1 } ?? 0, last = from > 0 ? sum(frames[from - 1].shares ?? []) : 0
        for j in start..<max(start, frames.count) {
            guard let all = frames[j].shares else { continue }
            // An answer covers all the time since the one before it, and they worked when the Mac was busy, as in `shares(at:)`.
            let time = frames[from...j].reduce(0) { $0 + Double($1.span) }, mean = time > 0 ? frames[from...j].reduce(0) { $0 + Double($1.load * $1.span) } / time : 0
            last = sum(all)
            for k in max(from, start)...j { out.append(mean > 0 ? last * Double(frames[k].load) / mean : last) }
            from = j + 1
        }
        return out + [Double](repeating: last, count: frames.count - start - out.count)
    }

    func programs(at i: Int) -> [Program] {
        let before = nearest(to: frames[i].at - 60).map { frames[$0].at < frames[i].at - 30 ? shares(at: $0) : [] } ?? []
        let old = Dictionary(before.map { ($0.who, $0.memory) }, uniquingKeysWith: { a, _ in a })
        return shares(at: i).map { s in
            let w = people[Int(s.who)]
            var p = Program(id: w.head, name: w.name, bundle: w.bundle, cpu: Double(s.cpu), memory: Int64(s.memory), isSystem: w.isSystem, tool: w.tool)
            p.isOfXcode = w.isOfXcode
            p.disk = Double(s.disk); p.network = Double(s.network); p.inside = s.inside
            // One that was too small to be written down a minute ago has grown by nearly all it holds, but that is a guess, so nothing is said.
            p.grown = old[s.who].map { Int64(s.memory - $0) } ?? 0
            return p
        }
    }

    static func strain(_ f: Frame) -> Moment.Strain {
        if f.swapped > 150_000_000 || f.isShort { return .memory }
        if f.load > 0.85 { return .processor }
        // A freeze has a reason even when no figure is at its limit: the nearest one is named.
        guard f.isFrozen else { return .none }
        if f.swapped > 30_000_000 { return .memory }
        if f.load > 0.5 { return .processor }
        return f.read + f.written > 200_000_000 ? .disk : .none
    }
}
