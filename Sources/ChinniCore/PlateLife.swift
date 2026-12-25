import Foundation

/// How this Mac's plate is doing. A cleaning wipes it, a disk that stays as free as it was lets the ornament grow,
/// and a disk that fills up again brings the dust back.
public struct PlateLife: Codable, Equatable, Sendable {
    /// Chinni cleaned here at least once. Until then the plate waits under its dust.
    public private(set) var isWiped = false
    /// Clean days gathered, 0...30. They are lost twice as fast as they were won, never at a stroke.
    public private(set) var days = 0.0
    /// The most free space seen since the last cleaning.
    public private(set) var best: Int64 = 0
    /// 0 is spotless, 1 is under a thick layer.
    public private(set) var dust = Self.first
    public private(set) var seen: Date?

    public init() {}

    /// The dust before the first cleaning.
    static let first = 0.62
    /// More dust than this and the flowers close.
    static let limit = 0.25
    static let full = 30.0

    public var isFresh: Bool { isWiped && dust < Self.limit }

    public mutating func look(at disk: DiskSpace, now: Date = .now) {
        best = max(best, disk.free)
        let was = isFresh
        dust = Self.dust(disk, best: best, isWiped: isWiped)
        defer { seen = now }
        guard isWiped, let seen, now > seen else { return }
        let gone = now.timeIntervalSince(seen) / 86_400
        // Only time that began clean and ended clean counts as clean.
        days = isFresh && was ? min(Self.full, days + gone) : isFresh ? days : max(0, days - 2 * gone)
    }

    public mutating func wipe(_ disk: DiskSpace, now: Date = .now) {
        look(at: disk, now: now)
        isWiped = true
        best = disk.free
        dust = Self.dust(disk, best: best, isWiped: true)
        seen = now
    }

    static func dust(_ disk: DiskSpace, best: Int64, isWiped: Bool) -> Double {
        let total = Double(max(1, disk.total)), used = Double(disk.used) / total
        let byFullness = min(1, max(0, (used - 0.45) / 0.5))
        guard isWiped else { return max(first, byFullness) }
        // A twentieth of the disk filled since the cleaning brings all of the dust back.
        let filled = min(1, max(0, Double(best - disk.free) / (total * 0.05)))
        // A disk with almost no room is never spotless, however lately it was cleaned.
        let tight = min(1, max(0, (used - 0.95) / 0.04)) * 0.6
        return max(tight, filled * max(0.35, byFullness))
    }

    /// How far the ornament has grown, 0...1. It shows something right after the first cleaning and is whole after thirty days.
    public var bloom: Double {
        guard isWiped else { return 0 }
        let steps = [(0.0, 0.16), (1, 0.30), (3, 0.48), (7, 0.70), (14, 0.86), (30, 1.0)]
        let i = steps.lastIndex { $0.0 <= days } ?? 0
        let grown = i + 1 < steps.count ? steps[i].1 + (steps[i + 1].1 - steps[i].1) * (days - steps[i].0) / (steps[i + 1].0 - steps[i].0) : 1
        // Flowers close under dust.
        return grown * (1 - min(1, max(0, (dust - Self.limit) / 0.4)))
    }

    public enum Stage: Int, CaseIterable, Sendable {
        case bud, leaf, opening, flower, gold
        /// Clean days it takes.
        public var day: Int { [0, 1, 3, 7, 30][rawValue] }
        public var name: Phrase {
            switch self {
            case .bud: "Kurtak"
            case .leaf: "Barg"
            case .opening: "Ğunça"
            case .flower: "Gul"
            case .gold: "Zarhal"
            }
        }
    }
    /// nil before the first cleaning. Many short looks add up to a hair less than one long one, hence the tolerance.
    public var stage: Stage? { isWiped ? Stage.allCases.last { Double($0.day) <= days + 0.001 } : nil }
    /// What comes next, and in how many days.
    public var next: (stage: Stage, days: Int)? {
        guard let stage, let n = Stage(rawValue: stage.rawValue + 1) else { return nil }
        return (n, max(1, Int((Double(n.day) - days - 0.001).rounded(.up))))
    }
}
