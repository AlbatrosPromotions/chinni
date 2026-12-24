import Foundation
import Testing
@testable import ChinniCore

@Suite struct PileWatchTests {
    private let gb: Int64 = 1_000_000_000
    private func disk(free: Int64, of total: Int64 = 1000) -> DiskSpace { DiskSpace(total: total * gb, free: free * gb) }
    private func pile(_ size: Int64) -> PileWatch.Pile { .init(bytes: size * gb, safe: 0) }

    @Test func speaksOnlyWhenTheDiskFillsAndThePileMatters() {
        #expect(!PileWatch.shouldTell(pile(300), disk: disk(free: 400), told: nil))
        #expect(!PileWatch.shouldTell(pile(6), disk: disk(free: 90), told: nil))
        #expect(PileWatch.shouldTell(pile(12), disk: disk(free: 90), told: nil))
        // The same few gigabytes matter once little is left.
        #expect(PileWatch.shouldTell(pile(3), disk: disk(free: 9), told: nil))
        #expect(PileWatch.shouldTell(pile(6), disk: disk(free: 40, of: 256), told: nil))
        #expect(!PileWatch.shouldTell(pile(1), disk: disk(free: 2), told: nil))
        #expect(!PileWatch.isFilling(DiskSpace(total: 0, free: 0)))
    }

    @Test func staysRare() {
        let now = Date(), day: TimeInterval = 86_400
        func told(_ days: Double, _ size: Int64) -> PileWatch.Told { .init(date: now.addingTimeInterval(-days * day), bytes: size * gb) }
        #expect(!PileWatch.mayTell(pile(90), told: told(3, 12), now: now))
        #expect(!PileWatch.mayTell(pile(13), told: told(8, 12), now: now))
        #expect(PileWatch.mayTell(pile(16), told: told(8, 12), now: now))
        #expect(PileWatch.mayTell(pile(12), told: told(31, 12), now: now))
        #expect(PileWatch.mayTell(pile(12), told: told(-5, 12), now: now))
    }

    @Test func countsAWorktreeAndItsCacheOnce() {
        let tree = URL(filePath: "/x/.claude/worktrees/a")
        func row(_ url: URL, _ kind: CleanItem.Kind, _ size: Int64, _ v: Verdict) -> CleanItem { CleanItem(url: url, kind: kind, name: "", group: "", size: size, verdict: v) }
        let p = PileWatch.Pile([
            row(tree, .worktree(repository: URL(filePath: "/x")), 100, .review),
            row(tree.appending(path: "node_modules"), .buildCache(worktree: tree), 60, .safe),
            row(URL(filePath: "/x/.claude/worktrees/b"), .worktree(repository: URL(filePath: "/x")), 40, .safe),
            row(URL(filePath: "/x/.claude/worktrees/c"), .worktree(repository: URL(filePath: "/x")), 500, .blocked),
        ])
        #expect(p == .init(bytes: 140, safe: 100))
    }
}
