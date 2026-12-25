@testable import ChinniCore
import Foundation
import Testing

@Suite struct ListOrderTests {
    private func item(_ name: String, _ size: Int64, days: Double? = nil, under: CleanItem? = nil) -> CleanItem {
        CleanItem(url: URL(filePath: "/x/\(name)"), kind: under.map { .buildCache(worktree: $0.url) } ?? .largeFile, name: name, group: "Boşqa fayllar", note: "", size: size,
                  lastUsed: days.map { Date(timeIntervalSince1970: 1_800_000_000 - $0 * 86_400) }, verdict: .review)
    }

    @Test func putsTheOldestFirstAndTheUndatedLast() {
        let all = [item("a", 9), item("b", 5, days: 1), item("c", 3, days: 400), item("d", 7, days: 400)]
        #expect(ListOrder.date.sorted(all).map(\.name) == ["d", "c", "b", "a"])
        #expect(ListOrder.size.sorted(all).map(\.name) == ["a", "b", "c", "d"], "as the scanner gave them")
    }

    @Test func numbersInNamesCountAsNumbers() {
        #expect(ListOrder.name.sorted([item("film 10", 1), item("Film 2", 1), item("arxiv", 1)]).map(\.name) == ["arxiv", "Film 2", "film 10"])
    }

    @Test func aCacheStaysUnderItsWorktree() {
        let b = item("b", 5, days: 9), a = item("a", 9, days: 1)
        #expect(ListOrder.name.sorted([b, item("0", 2, under: b), a, item("z", 1, under: a)]).map(\.name) == ["a", "z", "b", "0"])
    }

    @Test func tellsKindsByTheEnding() {
        let kinds: [(String, FileSort)] = [("a.MOV", .video), ("a.mkv", .video), ("a.mp3", .sound), ("a.heic", .picture), ("a.zip", .archive), ("a.rar", .archive),
                                           ("a.dmg", .image), ("a.iso", .image), ("a.pdf", .document), ("a.utm", .app), ("a", .other), ("a.qwertyu", .other)]
        for (name, sort) in kinds { #expect(FileSort.of(URL(filePath: "/x/" + name)) == sort, "\(name)") }
    }

    @Test func leftoversSpeakPlainly() {
        #expect(AppScanner.what("Preferences") == "Ilova sozlamalari" && AppScanner.what("Containers") == "Ilovada saqlangan maʼlumotlar" && AppScanner.what("Caches") == "Vaqtinça fayllar")
    }
}
