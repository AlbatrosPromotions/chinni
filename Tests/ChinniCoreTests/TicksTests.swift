import Foundation
import Testing
@testable import ChinniCore

@Suite struct TicksTests {
    private func item(_ name: String, _ verdict: Verdict = .review, note: Phrase = "", on: Bool = false, in worktree: String? = nil) -> CleanItem {
        let url = URL(filePath: "/x/\(name)")
        return CleanItem(url: url, kind: worktree.map { .buildCache(worktree: URL(filePath: "/x/\($0)")) } ?? .junk, name: name, group: "", size: 1, note: note, verdict: verdict, preselected: on)
    }
    private func id(_ names: String...) -> Set<String> { Set(names.map { item($0).id }) }

    @Test func handMadeTicksStay() {
        let list = [item("safe", .safe, on: true), item("off", .safe, on: true), item("large"), item("other")]
        // "off" was unticked and "large" ticked by hand; "new" was not there before.
        let (ticked, lost) = Ticks.carry(id("safe", "large"), from: list, to: list + [item("new", .safe, on: true)])
        #expect(ticked == id("safe", "large", "new") && lost == 0)
    }

    @Test func firstLookTicksAsUsual() {
        let (ticked, lost) = Ticks.carry([], from: [], to: [item("safe", .safe, on: true), item("large")])
        #expect(ticked == id("safe") && lost == 0)
    }

    @Test func whatChangedNeedsAnotherLook() {
        let old = [item("gone"), item("worse"), item("more", note: "1 ta fayl"), item("better", note: "1 ta fayl"), item("same", note: "1 ta fayl")]
        let new = [item("worse", .blocked), item("more", note: "2 ta fayl"), item("better", .safe), item("same", note: "1 ta fayl")]
        let (ticked, lost) = Ticks.carry(id("gone", "worse", "more", "better", "same"), from: old, to: new)
        #expect(ticked == id("better", "same") && lost == 3)
    }

    /// Something the scan ticked by itself and that is gone now is nothing to report.
    @Test func ownTicksGoQuietly() {
        let (ticked, lost) = Ticks.carry(id("safe"), from: [item("safe", .safe, on: true)], to: [])
        #expect(ticked.isEmpty && lost == 0)
    }

    @Test func neverTheWorktreeAndItsCache() {
        let (ticked, _) = Ticks.carry(id("copy"), from: [item("copy")], to: [item("copy"), item("cache", .safe, on: true, in: "copy")])
        #expect(ticked == id("copy"))
    }
}
