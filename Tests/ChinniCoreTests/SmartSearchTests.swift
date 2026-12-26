import Foundation
import Testing
@testable import ChinniCore

@Suite struct SmartSearchTests {
    private static let gb: Int64 = 1_000_000_000, mb: Int64 = 1_000_000

    private static let index: SearchIndex = {
        let home = URL(filePath: "/Users/x")
        func ago(_ days: Double) -> Date { .now.addingTimeInterval(-days * 86_400) }
        func large(_ path: String, _ size: Int64, _ days: Double) -> CleanItem {
            let url = home.appending(path: path)
            return CleanItem(url: url, kind: .largeFile, name: url.lastPathComponent, group: days > 180 ? "Yarim yildan beri oçilmagan" : "Yaqinda işlatilgan",
                             note: .plain("~/" + url.deletingLastPathComponent().lastPathComponent), size: size, lastUsed: ago(days), verdict: .review)
        }
        func tree(_ name: String, _ size: Int64, _ days: Double, _ verdict: Verdict) -> CleanItem {
            CleanItem(url: home.appending(path: "Projects/dokon/.claude/worktrees/\(name)"), kind: .worktree(repository: home.appending(path: "Projects/dokon")),
                      name: name, group: "dokon", note: "Hammasi yuborilgan", size: size, lastUsed: ago(days), verdict: verdict)
        }
        func junk(_ path: String, _ group: Phrase, _ size: Int64) -> CleanItem {
            let url = home.appending(path: path)
            return CleanItem(url: url, kind: .junk, name: url.lastPathComponent, group: group, note: "Ilova uni özi qayta yaratadi", size: size, lastUsed: ago(3), verdict: .safe)
        }
        func app(_ name: String, _ id: String, _ size: Int64, _ days: Double) -> InstalledApp {
            InstalledApp(app: CleanItem(url: URL(filePath: "/Applications/\(name).app"), kind: .application(bundleID: id), name: name, group: "Ilovalar", note: .plain(id), size: size, lastUsed: ago(days), verdict: .review),
                         leftovers: [CleanItem(url: home.appending(path: "Library/Caches/\(id)"), kind: .leftover(bundleID: id), name: id, group: "Qoldiqlar", note: "Caches", size: 5 * mb, verdict: .review)], bundleID: id)
        }
        return SearchIndex(items: [
            large("Movies/sayohat-2024.mov", 3 * gb, 400), large("Movies/toʻy.mp4", 2 * gb, 20), large("Downloads/dars.mkv", 300 * mb, 300),
            large("Downloads/Xcode_18.xip", 4 * gb, 90), large("Downloads/eski-loyiha.zip", 700 * mb, 500), large("Desktop/hisobot.pdf", 120 * mb, 2),
            tree("savat-sahifasi", 900 * mb, 45, .safe), tree("tolov-xatosi", 400 * mb, 5, .review),
            junk("Library/Caches/com.spotify.client", "Ilovalarning vaqtinça fayllari", 1200 * mb), junk("Library/Caches/Homebrew", "Ilovalarning vaqtinça fayllari", 300 * mb), junk("Library/Logs/OldApp", "Eski iş yozuvlari", 6 * mb),
        ], apps: [app("Telegram", "ru.keepcoder.Telegram", 250 * mb, 1), app("Eskiz", "uz.sinov.eskiz", 1500 * mb, 220)], home: home)
    }()

    private func find(_ s: String) -> [String] {
        Self.index.search(Self.index.query(s)).map(\.item.name)
    }

    @Test(arguments: [
        // Size
        ("1 GB dan katta eski videolar", ["sayohat-2024.mov"]),
        ("1gbdan katta video", ["sayohat-2024.mov", "toʻy.mp4"]),
        ("500 mb dan kichik fayllar", ["dars.mkv", "hisobot.pdf"]),
        ("1-3 GB fayllar", ["sayohat-2024.mov", "toʻy.mp4"]),
        ("1 gb dan 3 gb gacha videolar", ["sayohat-2024.mov", "toʻy.mp4"]),
        ("bir yarim gb dan katta videolar", ["sayohat-2024.mov", "toʻy.mp4"]),
        ("больше 1 гб видео", ["sayohat-2024.mov", "toʻy.mp4"]),
        ("videos larger than 1 gb", ["sayohat-2024.mov", "toʻy.mp4"]),
        // Time
        ("bir oydan beri ochilmagan worktree'lar", ["savat-sahifasi"]),
        ("Bir oydan beri oçilmagan worktreeʼlar", ["savat-sahifasi"]),
        ("бир ойдан бери очилмаган worktree", ["savat-sahifasi"]),
        ("bir oydan beri oçilmagan loyiha nusxalari", ["savat-sahifasi"]),
        ("копии проектов", ["savat-sahifasi", "tolov-xatosi"]),
        ("копии проектов, не открытые месяц", ["savat-sahifasi"]),
        ("project copies not opened for a month", ["savat-sahifasi"]),
        ("vaqtinça fayllar", ["com.spotify.client", "Homebrew", "uz.sinov.eskiz", "ru.keepcoder.Telegram"]),
        ("eski iş yozuvlari", ["OldApp"]),
        ("oxirgi 7 kunda ochilgan worktree", ["tolov-xatosi"]),
        ("yarim yildan beri ishlatilmagan ilovalar", ["Eskiz"]),
        ("1 yildan eski fayllar", ["sayohat-2024.mov", "eski-loyiha.zip"]),
        // Kind and place
        ("yuklab olinganlardagi arxivlar", ["eski-loyiha.zip"]),
        ("ish stolidagi fayllar", ["hisobot.pdf"]),
        ("jurnallar", ["OldApp"]),
        ("ilovalar keshi", ["com.spotify.client", "Homebrew", "ru.keepcoder.Telegram", "uz.sinov.eskiz"]),
        ("o'rnatuvchilar", ["Xcode_18.xip"]),
        ("bexatar worktree", ["savat-sahifasi"]),
        (".zip", ["eski-loyiha.zip"]),
        // Names, typos and endings
        ("telegram", ["Telegram"]),
        ("telegrm", ["Telegram"]),
        ("spotify keshi", ["com.spotify.client"]),
        ("to'y", ["toʻy.mp4"]),
        ("vidyolar 1gb dan ktta", ["sayohat-2024.mov", "toʻy.mp4"]),
        ("wroktree", ["savat-sahifasi", "tolov-xatosi"]),
        // Order
        ("eng katta 2 ta fayl", ["Xcode_18.xip", "sayohat-2024.mov"]),
        ("eskiz", ["Eskiz"]),
        ("yoʻq narsa qwertyuiop", []),
    ] as [(String, [String])])
    func understands(_ sentence: String, _ expected: [String]) {
        #expect(Set(find(sentence)) == Set(expected), "\(sentence): \(Self.index.query(sentence).parts.map(\.label))")
    }

    @Test(arguments: [
        // The examples offered in the window, word for word.
        ("старые видео больше 1 ГБ", ["sayohat-2024.mov"]),
        ("worktree, не открытые месяц", ["savat-sahifasi"]),
        ("worktree, которые не открывали месяц", ["savat-sahifasi"]),
        ("10 самых больших файлов", ["Xcode_18.xip", "sayohat-2024.mov", "toʻy.mp4", "eski-loyiha.zip", "dars.mkv", "hisobot.pdf"]),
        ("приложения, не открытые полгода", ["Eskiz"]),
        ("приложения, которыми не пользовались полгода", ["Eskiz"]),
        ("old videos over 1 GB", ["sayohat-2024.mov"]),
        ("worktrees not opened for a month", ["savat-sahifasi"]),
        ("10 largest files", ["Xcode_18.xip", "sayohat-2024.mov", "toʻy.mp4", "eski-loyiha.zip", "dars.mkv", "hisobot.pdf"]),
        ("apps not used for half a year", ["Eskiz"]),
        // Russian
        ("покажи все архивы в загрузках", ["eski-loyiha.zip"]),
        ("файлы на рабочем столе", ["hisobot.pdf"]),
        ("файлы меньше 500 мб", ["dars.mkv", "hisobot.pdf"]),
        ("от 1 до 3 гб", ["sayohat-2024.mov", "toʻy.mp4", "Eskiz", "com.spotify.client"]),
        ("журналы", ["OldApp"]),
        ("кэш спотифай spotify", ["com.spotify.client"]),
        ("файлы старше года", ["sayohat-2024.mov", "eski-loyiha.zip"]),
        ("worktree за последние 7 дней", ["tolov-xatosi"]),
        ("безопасные worktree", ["savat-sahifasi"]),
        ("ненужные приложения", ["Eskiz"]),
        ("самое большое видео", ["sayohat-2024.mov", "toʻy.mp4", "dars.mkv"]),
        ("установщики", ["Xcode_18.xip"]),
        // English
        ("show me archives in downloads", ["eski-loyiha.zip"]),
        ("files on the desktop", ["hisobot.pdf"]),
        ("files under 500 MB", ["dars.mkv", "hisobot.pdf"]),
        ("videos between 1 and 3 GB", ["sayohat-2024.mov", "toʻy.mp4"]),
        ("logs", ["OldApp"]),
        ("spotify cache", ["com.spotify.client"]),
        ("files older than a year", ["sayohat-2024.mov", "eski-loyiha.zip"]),
        ("worktrees opened in the last 7 days", ["tolov-xatosi"]),
        ("apps I haven't opened in 6 months", ["Eskiz"]),
        ("safe worktrees", ["savat-sahifasi"]),
        ("installers", ["Xcode_18.xip"]),
    ] as [(String, [String])])
    func understandsRussianAndEnglish(_ sentence: String, _ expected: [String]) {
        #expect(Set(find(sentence)) == Set(expected), "\(sentence): \(Self.index.query(sentence).parts.map(\.label))")
    }

    private static let everyday = SearchIndex(items: SearchPhrases.items, apps: SearchPhrases.apps, home: SearchPhrases.home)

    @Test(arguments: SearchPhrases.rows + SearchPhrases.fresh)
    func findsWhatPeopleAskFor(_ row: SearchPhrases.Row) {
        let q = Self.everyday.query(row.sentence), found = Self.everyday.search(q).map(\.item.name)
        #expect(SearchPhrases.passes(row, found), "\(row.sentence): \(q.parts.map(\.label)) → \(found.prefix(8))")
    }

    @Test func explainsAnEmptyAnswer() throws {
        let index = Self.everyday
        let small = index.query("1 GB dan katta shartnoma")
        #expect(index.search(small).isEmpty)
        let way = try #require(index.obstacles(small).first { $0.part.label == "1 GB dan katta" })
        #expect(way.count == 2)
        #expect(index.nearest(index.query("shartxoxa")).contains { $0.lowercased().contains("shartnoma") })
        // A word nobody knows does not empty the list, and is named.
        let odd = index.query("blabla videolar")
        #expect(index.ignored(odd).map(\.label) == ["“blabla”"])
        #expect(index.search(odd).count == 4)
    }

    /// Spotlight is asked for more than needed, never for less: the pattern must cover every spelling the search accepts.
    @Test(arguments: [("shartnoma", "Şartnoma"), ("shartnomani", "ШАРТНОМА eski"), ("to'y", "toʻy.mp4"), ("toy", "to'y"), ("чек", "chek.pdf"), ("çek", "chek.pdf"), ("hisobot", "Ҳисобот 2025"), ("резюме", "rezyume"), ("diplomimni", "Diplom ishi"), ("oʻgʻil", "ўғил.jpg")])
    func spotlightPatternCovers(_ typed: String, _ name: String) {
        let patterns = EverydayFiles.patterns(typed)
        #expect(patterns.contains { NSPredicate(format: "SELF LIKE[cd] %@", $0).evaluate(with: name) }, "\(patterns)")
    }

    @Test func everydayFilesStayOutOfPrivatePlaces() {
        let home = URL(filePath: "/Users/x")
        func shown(_ p: String) -> Bool { EverydayFiles.isOrdinary("/Users/x/" + p, home: home) }
        #expect(shown("Documents/a.pdf") && shown("Desktop/b.png"))
        #expect(!shown("Library/Mail/a.pdf") && !shown(".ssh/id") && !shown("p/node_modules/a.js") && !shown("Pictures/P.photoslibrary/originals/1.heic") && !shown("X.app/Contents/a.png"))
        #expect(!EverydayFiles.isOrdinary("/etc/hosts", home: home))
    }

    @Test func removingAPartRemovesItsWords() throws {
        let q = Self.index.query("1 GB dan katta eski videolar")
        #expect(q.parts.map(\.label) == ["1 GB dan katta", "Video", "6 oydan beri tegilmagan"])
        #expect(q.text(without: try #require(q.parts.first)) == "eski videolar")
        #expect(q.text(without: try #require(q.parts.last)) == "1 GB dan katta videolar")
    }

    @Test func orderIsKept() {
        #expect(find("eng katta 2 ta fayl") == ["Xcode_18.xip", "sayohat-2024.mov"])
        #expect(find("eng eski 1 ta") == ["eski-loyiha.zip"])
        #expect(Self.index.query("eng katta 2 ta fayl").parts.map(\.label) == ["Kattasidan boşlab", "2 ta", "Fayllar"])
    }

    @Test(arguments: ["99999999999 gb dan katta", "10000000 tb", "20261226123456789 mb atrofida", "1-99999999999999999999999 gb", String(repeating: "9", count: 400) + " kb gacha", String(repeating: "9", count: 400) + " kundan beri ochilmagan"])
    func aNumberTooLargeForAnyDiskIsStillOnlyANumber(_ sentence: String) { #expect(!SmartQuery(sentence).isEmpty) }

    @Test func emptyOrMeaninglessFindsNothing() {
        #expect(find("").isEmpty)
        #expect(find("menga topib ber").isEmpty)
    }

    @Test func staysQuickOnManyItems() {
        let items = (0..<20_000).map { CleanItem(url: URL(filePath: "/Users/x/Movies/papka-\($0 % 90)/fayl-nomi-\($0).mov"), kind: .largeFile, name: "fayl-nomi-\($0).mov", group: "", size: Int64($0), verdict: .review) }
        let index = SearchIndex(items: items, home: URL(filePath: "/Users/x"))
        let start = ContinuousClock.now
        _ = index.search(index.query("telegrm eski videolar"))
        #expect(ContinuousClock.now - start < .seconds(3))
    }
}
