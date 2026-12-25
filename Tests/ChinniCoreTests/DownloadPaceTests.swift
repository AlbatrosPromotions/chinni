import Foundation
import Testing
@testable import ChinniCore

@Suite struct DownloadPaceTests {
    @Test func steadyDownload() {
        var p = DownloadPace(total: 10_000_000, at: 100)
        #expect(p.done == 0 && p.speed(at: 100) == nil && p.secondsLeft(at: 100) == nil)
        for i in 1...40 { p.add(100_000, at: 100 + Double(i) * 0.1) }
        #expect(p.received == 4_000_000 && p.done == 0.4)
        #expect(abs((p.speed(at: 104) ?? 0) - 1_000_000) < 50_000)
        #expect([6, 7].contains(p.secondsLeft(at: 104) ?? 0))
    }

    @Test func followsAChangeOfSpeed() {
        var p = DownloadPace(total: 100_000_000, at: 0)
        for i in 1...50 { p.add(500_000, at: Double(i) * 0.1) }
        for i in 1...50 { p.add(50_000, at: 5 + Double(i) * 0.1) }
        #expect(abs((p.speed(at: 10) ?? 0) - 500_000) < 50_000)
    }

    @Test func silenceIsNotASpeed() {
        var p = DownloadPace(total: 1000, at: 0)
        #expect(!p.isSilent(at: 2) && p.isSilent(at: 5))
        p.add(500, at: 5)
        #expect(!p.isSilent(at: 6) && p.speed(at: 6) != nil)
        #expect(p.isSilent(at: 10) && p.speed(at: 10) == nil && p.secondsLeft(at: 10) == nil)
        // At every moment there is something to say.
        for t in stride(from: 6.0, to: 12, by: 0.1) { #expect(p.isSilent(at: t) || p.speed(at: t) != nil) }
        p.add(500, at: 11)
        // Everything is here: nothing is awaited any more.
        #expect(p.done == 1 && p.secondsLeft(at: 11) == nil && !p.isSilent(at: 60))
    }

    @Test func unknownOrWrongSize() {
        var p = DownloadPace(total: 0, at: 0)
        p.add(400, at: 1)
        #expect(p.total == nil && p.done == nil && p.speed(at: 1) != nil && p.secondsLeft(at: 1) == nil)
        p.expect(300)
        #expect(p.done == nil && p.secondsLeft(at: 1) == nil)
        p.expect(800)
        #expect(p.done == 0.5)
    }
}
