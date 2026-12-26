import ChinniCore
import SwiftUI

/// What a line of time is about, and by what the programs behind it are put in order.
enum Measure {
    case processor, memory, disk, network, power

    /// What the Mac was short of then.
    init(_ m: Moment) { self = switch m.strain { case .memory: .memory; case .disk: .disk; default: .processor } }
    init?(_ p: BarModel.Page) {
        switch p {
        case .processor: self = .processor
        case .memory: self = .memory
        case .disk: self = .disk
        case .network: self = .network
        case .battery: self = .power
        case .projects, .settings: return nil
        }
    }
    var page: BarModel.Page { switch self { case .processor: .processor; case .memory: .memory; case .disk: .disk; case .network: .network; case .power: .battery } }

    func value(_ s: Second) -> Double {
        switch self {
        case .processor: s.load
        case .memory: Double(s.memory)
        case .disk: s.disk
        case .network: s.network
        case .power: s.watts ?? 0
        }
    }
    /// Power follows the processor, and macOS counts it for this person's own programs only.
    func weight(_ p: Program) -> Double {
        switch self {
        case .processor, .power: p.cpu
        case .memory: Double(p.memory)
        case .disk: p.disk
        case .network: p.network
        }
    }
    @MainActor func text(_ value: Double) -> String {
        switch self {
        case .processor: BarText.percent(value)
        case .memory: Format.memory(Int64(value))
        case .disk, .network: BarText.speed(value)
        case .power: BarText.watts(value)
        }
    }
    @MainActor func text(_ p: Program) -> String {
        switch self {
        case .processor, .power: BarText.percent(p.cpu / Self.cores)
        default: text(weight(p))
        }
    }
    static let cores = Double(max(1, ProcessInfo.processInfo.activeProcessorCount)), room = Double(ProcessInfo.processInfo.physicalMemory)

    /// Height on the line. Disk and network range from nothing to thousands of megabytes, so their small values are lifted.
    func height(_ v: Double) -> Double { self == .disk || self == .network ? v.squareRoot() : v }
    /// The line reaches at least this high, so that a quiet hour looks quiet.
    var ceiling: Double { switch self { case .processor: 1; case .memory: Self.room; case .disk: 50e6; case .network: 5e6; case .power: 25 } }
    /// From here on it is a peak, and somebody made it.
    var high: Double { switch self { case .processor: 0.45; case .memory: Self.room * 0.8; case .disk: 60e6; case .network: 5e6; case .power: 20 } }
    /// The longest bar stands for at least this much, or a quiet moment would look like a busy one.
    var scale: Double { switch self { case .processor, .power: Self.cores * 0.4; case .memory: Self.room * 0.3; case .disk: 20e6; case .network: 2e6 } }
}

/// The last while in equal columns, ready to be drawn and pressed.
struct Strip {
    let columns: [Second?], measure: Measure
    private let width: Double, now: Date

    init(_ all: [Second], _ measure: Measure, over time: Double, now: Date, count: Int = 150) {
        self.measure = measure
        width = time / Double(count)
        // It ends with the last second written down, or its right end would flicker while the next one is awaited.
        self.now = all.last.map { now.timeIntervalSince($0.at) < 3 ? min($0.at, now) : now } ?? now
        columns = Second.columns(all, width: width, count: count, now: self.now, by: measure.value)
    }

    /// The column a second stands in. It wanders to the left as time goes on.
    func place(of s: Second?) -> Int? {
        guard let s else { return nil }
        let end = (now.timeIntervalSinceReferenceDate / width).rounded(.down), i = Int(((s.at.timeIntervalSinceReferenceDate - min(s.span, 1) / 2) / width).rounded(.down) - end) + columns.count - 1
        return columns.indices.contains(i) ? i : nil
    }
    func near(_ i: Int) -> Second? { columns.isEmpty ? nil : columns[min(columns.count - 1, max(0, i))] }
    /// Where a press at this column leads: a peak or a freeze within ten seconds is what was meant.
    func meant(_ i: Int) -> Int? { columns.meant(at: i, within: max(4, Int((10 / width).rounded())), by: measure.value) }
    /// Columns next to each other that are alike in something.
    func runs(_ isIn: (Int) -> Bool) -> [Range<Int>] {
        var out: [Range<Int>] = []
        for i in columns.indices where isIn(i) {
            if let last = out.last, last.upperBound == i { out[out.count - 1] = last.lowerBound..<i + 1 } else { out.append(i..<i + 1) }
        }
        return out
    }
    /// The highest column of every hill. Hills that nearly touch are one.
    var peaks: [Int] {
        var hills: [Range<Int>] = []
        for r in runs({ columns[$0].map { $0.isFrozen || measure.value($0) > measure.high } ?? false }) {
            if let last = hills.last, r.lowerBound - last.upperBound < columns.count / 40, columns[r.lowerBound]?.isFrozen != true { hills[hills.count - 1] = last.lowerBound..<r.upperBound } else { hills.append(r) }
        }
        return hills.compactMap { h in h.first { columns[$0]?.isFrozen == true } ?? h.max { measure.value(columns[$0]!) < measure.value(columns[$1]!) } }
    }
}
