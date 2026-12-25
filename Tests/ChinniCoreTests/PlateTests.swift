import Foundation
import Testing
@testable import ChinniCore

@Suite struct PlateTests {
    /// People know their plate. If this fails, their plates would change with the update.
    @Test func platesNeverChange() {
        func say(_ s: String) -> String {
            let n = Naqsh(seed: Data(s.utf8))
            return "\(n.name.text(in: .uz)) \(n.isSecondMix) \(n.wall) \(n.well) \(n.heart) \(n.ground) \(n.edge) \(n.between) \(n.fold) \(n.lobes)"
        }
        #expect(say("0") == "Rişton bodomi true marjon yulduz tulip none scallops dots 10 32")
        #expect(say("A1B2") == "Ğijduvon qöçqoragi false islimi gulbarg swirl wall beads drop 8 32")
        #expect(say("no identifier") == "Rişton paxtasi false zanjira yulduz tulip well scallops star 10 40")
    }

    @Test func sameMacSamePlate() {
        #expect(Naqsh(seed: Data("mac".utf8)) == Naqsh(seed: Data("mac".utf8)))
        let many = Set((0..<3000).map { var n = Naqsh(seed: Data("\($0)".utf8)); n.hand = 0; return n })
        #expect(many.count > 2990)
        // Every choice is really used.
        #expect(Set(many.map(\.rim)).count == Naqsh.Rim.allCases.count && Set(many.map(\.well)).count == Naqsh.Well.allCases.count)
    }

    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func day(_ n: Double) -> Date { start.addingTimeInterval(n * 86_400) }
    private func disk(_ free: Int64) -> DiskSpace { DiskSpace(total: 1_000, free: free) }

    @Test func waitsUnderDustUntilTheFirstCleaning() {
        var p = PlateLife()
        for d in 0..<40 { p.look(at: disk(900), now: day(Double(d))) }
        #expect(p.dust >= 0.62 && p.bloom == 0 && p.stage == nil && p.days == 0)
        p.wipe(disk(900), now: day(40))
        #expect(p.dust == 0 && p.stage == .bud && p.bloom > 0.1 && p.isFresh)
    }

    @Test func growsWhileTheMacStaysClean() {
        var p = PlateLife()
        p.wipe(disk(300), now: day(0))
        var last = p.bloom
        for d in 1...30 {
            p.look(at: disk(300 - Int64(d % 5)), now: day(Double(d)))
            #expect(p.bloom >= last)
            last = p.bloom
        }
        #expect(p.stage == .gold && p.bloom > 0.99 && p.next == nil)
        // Looking twice a minute gives the same as looking once a day.
        var q = PlateLife()
        q.wipe(disk(300), now: day(0))
        for m in 1...(24 * 60) { q.look(at: disk(300), now: start.addingTimeInterval(Double(m) * 60)) }
        #expect(abs(q.days - 1) < 0.001 && q.stage == .leaf && q.next?.stage == .opening && q.next?.days == 2)
    }

    @Test func dustComesBackAsTheDiskFills() {
        var p = PlateLife()
        p.wipe(disk(200), now: day(0))
        for d in 1...10 { p.look(at: disk(200), now: day(Double(d))) }
        let grown = p.days
        p.look(at: disk(180), now: day(11))
        #expect(p.dust > 0.1 && p.dust < 0.6)
        p.look(at: disk(140), now: day(12))
        #expect(p.dust >= 0.8 && !p.isFresh && p.bloom == 0)
        p.look(at: disk(140), now: day(13))
        #expect(p.days < grown && p.days > 0)
        // Emptying the Trash or deleting by hand is as good as a cleaning.
        p.look(at: disk(230), now: day(14))
        #expect(p.dust == 0 && p.isFresh && p.bloom > 0.4)
    }

    @Test func aFullDiskIsNeverSpotless() {
        var p = PlateLife()
        p.wipe(disk(5), now: day(0))
        #expect(p.dust > 0.5)
        // Seven percent free, right after a cleaning, is fine.
        p.wipe(disk(70), now: day(1))
        #expect(p.dust == 0)
    }

    @Test func aClockSetBackDoesNoHarm() {
        var p = PlateLife()
        p.wipe(disk(300), now: day(0))
        p.look(at: disk(300), now: day(5))
        p.look(at: disk(300), now: day(-400))
        #expect(p.days == 5)
        p.look(at: disk(300), now: day(-399))
        #expect(p.days == 6)
    }

    @Test func survivesBeingStored() throws {
        var p = PlateLife()
        p.wipe(disk(300), now: day(0))
        p.look(at: disk(290), now: day(2))
        #expect(try JSONDecoder().decode(PlateLife.self, from: JSONEncoder().encode(p)) == p)
    }
}
