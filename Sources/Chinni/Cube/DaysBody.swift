import ChinniCore
import Foundation
import simd

/// The last month of the disk as the room of the cube shows it: a tile for every day, what came standing on it and what went hanging under it.
struct DaysFacts: Equatable {
    struct Block: Equatable {
        /// Whose it is, as a place in `HistoryModel.inks`.
        var ink: Int
        var from: Float, to: Float
    }
    struct Day: Equatable { var came: [Block], went: [Block] }

    var days: [Day]
    /// So many days are left until the disk is full, if that is near.
    var ahead: Int?
    /// The day somebody asked for, and the one under the pointer.
    var picked: Int?
    var hover: Int?
    /// The day the words above are about.
    var told: Int?
    /// Whose row is under the pointer.
    var lit: Int?
    /// A new number lets all of them grow anew.
    var turn = 0

    var up: Float { days.compactMap { $0.came.last?.to }.max() ?? 0 }
    var down: Float { days.compactMap { $0.went.last?.to }.max() ?? 0 }
}

/// Where every day stands in the window. The towers, the words and the pointer all ask here, so they always agree.
struct DaysFrame: Equatable {
    static let side: CGFloat = 34
    let size: CGSize
    /// From the top of the highest tower to the foot of the deepest one.
    let room: ClosedRange<CGFloat>
    let count: Int, ahead: Int?
    let pitch: CGFloat, left: CGFloat
    /// Where the days stand, and how high something that takes the whole scale is.
    let ground: CGFloat, scale: CGFloat

    init(_ facts: DaysFacts, size: CGSize) {
        self.size = size
        let at = CubeLayout(size), top = at.title + (at.isSmall ? 70 : 78)
        room = top...top + max(120, (size.height * 0.30).rounded())
        count = facts.days.count
        ahead = facts.ahead
        // The day it gets full stands as far away as it is.
        let all = CGFloat(count + (ahead ?? 0))
        pitch = min(42, (size.width - 2 * Self.side) / all)
        left = (size.width - pitch * all) / 2
        // What hangs under a tile begins below it.
        let foot = facts.down > 0 ? DaysBody.sill : 6
        scale = (room.upperBound - room.lowerBound - foot) / CGFloat(max(0.9, facts.up + facts.down))
        ground = room.upperBound - foot - scale * CGFloat(facts.down)
    }
    func x(_ day: Int) -> CGFloat { left + pitch * (CGFloat(day) + 0.5) }
    func day(at x: CGFloat) -> Int? {
        let i = Int(((x - left) / pitch).rounded(.down))
        return (0..<count).contains(i) ? i : nil
    }
    /// The top of what came that day.
    func top(_ share: Float) -> CGFloat { ground - scale * CGFloat(share) }
}

/// How the days stand at this moment. They are seen from the side the cube is seen from, but without a vanishing point, so that all of them can be measured by eye.
@MainActor final class DaysBody {
    struct Tower {
        /// Of a full grown one.
        var grown: Float = 0
        /// Off its tile, with light under it.
        var lift: Float = 0
        /// How much of its colour it has given up for another one.
        var hush: Float = 0
        var heat: Float = 0
    }

    /// nil lets them go.
    var facts: DaysFacts? { didSet { if facts != oldValue { take(oldValue) } } }
    /// Still there while they go.
    private(set) var shown: DaysFacts?
    private(set) var towers: [Tower] = []
    /// 0 when nothing is there, 1 when every tile lies in its place.
    private(set) var out: Float = 0
    private(set) var lit: Float = 0
    private var since: Float = 0

    /// Points to one unit of the room, the same in every window.
    nonisolated static let unit: Float = 107
    /// From the middle of a tile down to where something can hang under it.
    nonisolated static let sill: CGFloat = 15
    private static let raised: Float = 0.05
    /// Between one day and the next, and how long each takes.
    private static let beat: Float = 0.034, time: Float = 0.6

    private func take(_ old: DaysFacts?) {
        guard let facts else { return }
        if shown == nil || facts.turn != shown?.turn || facts.days.count != towers.count {
            towers = facts.days.map { _ in Tower() }
            since = 0
        }
        shown = facts
    }

    func step(_ dt: Float, snap: Bool = false) {
        guard let shown else { return }
        func ease(_ rate: Float) -> Float { snap ? 1 : 1 - exp(-dt * rate) }
        out = snap ? (facts == nil ? 0 : 1) : min(1, max(0, out + (facts == nil ? -dt / 0.22 : dt / 0.5)))
        since = snap ? 99 : since + (facts == nil ? 0 : dt)
        lit += ((shown.lit == nil ? 0 : 1) - lit) * ease(11)
        for i in towers.indices {
            let t = min(1, max(0, (since - 0.15 - Float(i) * Self.beat) / Self.time)) - 1
            // A little too high at first.
            towers[i].grown = 1 + 2.1 * t * t * t + 1.1 * t * t
            let isUp = shown.hover == i || shown.picked == i
            towers[i].lift += ((isUp ? Self.raised : 0) - towers[i].lift) * ease(13)
            towers[i].heat += ((isUp ? 1 : shown.told == i && shown.picked == nil ? 0.55 : 0) - towers[i].heat) * ease(11)
            towers[i].hush += ((shown.picked != nil && !isUp ? 1 : 0) - towers[i].hush) * ease(9)
        }
        if facts == nil, out == 0 { self.shown = nil; towers = [] }
    }

    var isShown: Bool { shown != nil }
    var isResting: Bool {
        guard let shown else { return facts == nil }
        guard facts != nil, out == 1, since > 0.2 + Float(towers.count) * Self.beat + Self.time, abs(lit - (shown.lit == nil ? 0 : 1)) < 0.004 else { return false }
        return towers.enumerated().allSatisfy { i, t in
            let isUp = shown.hover == i || shown.picked == i
            return abs(t.lift - (isUp ? Self.raised : 0)) < 0.0004 && abs(t.hush - (shown.picked != nil && !isUp ? 1 : 0)) < 0.004 && abs(t.heat - (isUp ? 1 : shown.told == i && shown.picked == nil ? 0.55 : 0)) < 0.004
        }
    }

    // MARK: From which side

    nonisolated static let sight = simd_normalize(SIMD3<Float>(1, 0.8, 1)), right = simd_normalize(SIMD3<Float>(1, 0, -1)), up = simd_cross(sight, right)
    /// Something so many units high is so much lower in the picture.
    nonisolated static let tall = up.y
    static let eye = sight * 16

    /// World to clip.
    static func view(_ size: CGSize) -> float4x4 {
        let w = Float(max(1, size.width)) / 2 / unit, h = Float(max(1, size.height)) / 2 / unit
        return float4x4(rows: [SIMD4(right / w, 0), SIMD4(up / h, 0), SIMD4(-sight / 24, 0.5), [0, 0, 0, 1]])
    }
    /// The place that is seen at a point of the window.
    static func place(_ p: CGPoint, in size: CGSize) -> SIMD3<Float> { right * Float(p.x - size.width / 2) / unit + up * Float(size.height / 2 - p.y) / unit }
}
