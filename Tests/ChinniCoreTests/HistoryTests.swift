import Foundation
import Testing
@testable import ChinniCore

private let gb: Int64 = 1_000_000_000

@Suite struct HistoryTests {
    // MARK: Whose it is

    private let owners = DiskOwners(home: "/Users/a", installed: ["com.spotify.client": "Spotify", "ru.keepcoder.telegram": "Telegram", "com.foo.app": "Foo", "com.foo.app.helper": "Foo Helper"])

    /// Walks down a path the way the scanner does.
    private func owner(_ path: String, repositories: Set<String> = []) -> DiskOwner {
        let top = ["/Users/a", "/Applications", "/Library", "/opt", DiskMapScanner.assets].first { path == $0 || path.hasPrefix($0 + "/") }!
        var part = owners.top(top), at = top
        for name in path.dropFirst(top.count).split(separator: "/").map(String.init) {
            at += "/" + name
            part = owners.part(name, at: at, in: part, isRepository: repositories.contains(at)) ?? part
        }
        return part.owner
    }

    @Test func knowsPrograms() {
        for path in ["/Users/a/Library/Developer/Xcode/DerivedData/x", "/Applications/Xcode-beta.app/Contents", "/Library/Developer/CoreSimulator", "/Users/a/Library/Caches/com.apple.dt.Xcode",
                     DiskMapScanner.assets + "/com_apple_MobileAsset_iOSSimulatorRuntime/x"] { #expect(owner(path) == .program("Xcode"), "\(path)") }
        for path in ["/Users/a/Library/Caches/com.spotify.client/data", "/Users/a/Library/Application Support/Spotify", "/Applications/Spotify.app"] { #expect(owner(path) == .program("Spotify"), "\(path)") }
        #expect(owner("/Users/a/Library/Group Containers/6N38VWS5BX.ru.keepcoder.Telegram/x") == .program("Telegram"))
        #expect(owner("/Users/a/Library/Containers/com.docker.docker/Data/vms") == .program("Docker"))
        #expect(owner("/Users/a/Library/Caches/com.foo.app.helper.x") == .program("Foo Helper"))
        #expect(owner("/Users/a/Library/Caches/com.foo.application") == .program("com.foo.application"))
        #expect(owner("/Users/a/.claude/projects") == .program("Claude"))
        #expect(owner("/Users/a/Library/CloudStorage/GoogleDrive-someone@example.com/x") == .program("Google Drive"))
        #expect(owner("/Users/a/Library/Application Support/Google/Chrome/Default") == .program("Google Chrome"))
        #expect(owner("/opt/homebrew/Cellar") == .program("Homebrew"))
    }

    @Test func knowsFoldersAndProjects() {
        let repositories: Set<String> = ["/Users/a/Projects/dokon", "/Users/a/Projects/dokon/vendor/lib", "/Users/a/bozor"]
        func whose(_ p: String) -> DiskOwner { owner(p, repositories: repositories) }
        #expect(whose("/Users/a/Downloads/x/y") == .place("~/Downloads"))
        #expect(whose("/Users/a/Projects/boshqa") == .place("~/Projects"))
        #expect(whose("/Users/a/Projects/dokon/src") == .place("~/Projects/dokon"))
        #expect(whose("/Users/a/Projects/dokon/vendor/lib/x") == .place("~/Projects/dokon"))
        #expect(whose("/Users/a/Projects/dokon/.claude/worktrees/yangi/node_modules") == .worktrees)
        #expect(whose("/Users/a/Projects/dokon/.claude/settings") == .place("~/Projects/dokon"))
        #expect(whose("/Users/a/bozor/.codex/worktrees/x") == .worktrees)
        #expect(whose("/Users/a/Pictures/Photos Library.photoslibrary/originals") == .photos)
        #expect(whose("/Users/a/.Trash/x") == .trash)
        #expect(whose("/Users/a/Library/Application Support/MobileSync/Backup") == .backups)
        #expect(whose("/Users/a/Library/Caches/com.apple.bird") == .system)
        #expect(whose("/Library/Application Support/Apple") == .program("Apple"))
    }

    @Test func ownersSurviveSaving() throws {
        for o: DiskOwner in [.program("Xcode"), .place("~/a:b"), .worktrees, .system, .small] { #expect(DiskOwner(word: o.word) == o) }
    }

    // MARK: Reading a disk

    private func read(_ s: Sandbox, since: Date = .init(timeIntervalSinceNow: -86_400), used: Int64 = 500_000_000) async throws -> (map: DiskMap, reading: DiskReading, arrivals: [Arrival]) {
        try await DiskMapScanner(s.workspace, fullAccess: true).read(since: since, disk: DiskSpace(total: 1000 * gb, free: 1000 * gb - used), isQuiet: true) { _ in }
    }

    @Test func readsWhoseAndWhen() async throws {
        let s = try Sandbox()
        try s.file("Library/Developer/Xcode/DerivedData/a/b.bin", bytes: 130_000_000)
        try s.file("Downloads/film.mov", bytes: 5_000_000)
        try s.file("Downloads/kichik.txt", bytes: 5_000)
        let r = try await read(s), today = DiskHistory.day()
        #expect(r.reading.roots["~/Library/Developer"]?.owner == .program("Xcode"))
        let xcode = try #require(r.arrivals.first { $0.owner == .program("Xcode") })
        #expect(xcode.day == today && xcode.bytes >= 130_000_000)
        #expect(xcode.place == "~/Library/Developer/Xcode/DerivedData/a")
        // Every owner together with the system makes up exactly what the disk says is used.
        #expect(r.reading.sizes(comparedWith: r.reading).values.reduce(0, +) == 500_000_000)
        // The map made on the same walk is the ordinary one.
        let map = try await DiskMapScanner(s.workspace, fullAccess: true).scan(disk: nil) { _ in }
        #expect(map.root.children.first?.size == r.map.root.children.first?.size)
    }

    /// Copying and unpacking set the other dates back; this one tells when a file came here.
    @Test func datesFilesByTheirArrival() async throws {
        let s = try Sandbox()
        let f = try s.file("Movies/eski.mov", bytes: 3_000_000)
        try s.fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000_000), .creationDate: Date(timeIntervalSince1970: 1_000_000_000)], ofItemAtPath: f.path)
        let r = try await read(s)
        #expect(r.arrivals.first { $0.owner == .place("~/Movies") }?.day == DiskHistory.day())
        #expect(try await read(s, since: .init(timeIntervalSinceNow: 5)).arrivals.isEmpty)
    }

    // MARK: Comparing two readings

    private let calendar = Calendar.current
    private func noon(_ day: Int, hour: Int = 12) -> Date { calendar.date(bySettingHour: hour, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: day - DiskHistory.day(), to: .now)!)! }
    private func reading(_ at: Date, used: Int64, _ parts: [String: (DiskOwner, Int64)], closed: Set<String> = []) -> DiskReading {
        DiskReading(at: at, total: 1000 * gb, free: 1000 * gb - used, roots: parts.mapValues { .init(owner: $0.0, size: $0.1) }, closed: closed)
    }
    private let xcode = DiskOwner.program("Xcode"), docker = DiskOwner.program("Docker")

    @Test func firstReadingTracesTheMonth() {
        var d = DiskDiary()
        #expect(d.isEmpty && calendar.isDate(d.since(noon(1000)), inSameDayAs: noon(971)))
        d.note(reading(noon(1000), used: 100 * gb, ["x": (xcode, 50 * gb)]), arrivals: [.init(owner: xcode, day: 995, bytes: 14 * gb), .init(owner: docker, day: 999, bytes: 2 * gb)])
        #expect(d.pages.map(\.day) == [995, 999] && d.pages.allSatisfy(\.isTraced))
        #expect(d.started == 1000)
        #expect(d.answer(today: 1000) == .day(995, xcode, 14 * gb))
        // Later the same day the month is traced again, not added twice.
        d.note(reading(noon(1000, hour: 18), used: 100 * gb, ["x": (xcode, 50 * gb)]), arrivals: [.init(owner: xcode, day: 995, bytes: 14 * gb)])
        #expect(d.pages.map(\.added) == [14 * gb])
    }

    @Test func growthIsDatedByFilesAndNeverExceedsTheDifference() throws {
        var d = DiskDiary()
        d.note(reading(noon(1000), used: 100 * gb, ["x": (xcode, 50 * gb), "d": (docker, 20 * gb)]), arrivals: [])
        #expect(d.since(noon(1003)) == noon(1000))
        // Xcode wrote 20 GB on the 1002nd day, half of it over older files. Docker's one file grew by 6 GB.
        d.note(reading(noon(1003), used: 116 * gb, ["x": (xcode, 60 * gb), "d": (docker, 26 * gb)]),
               arrivals: [.init(owner: xcode, day: 1002, bytes: 20 * gb, place: "~/x")],
               levels: DiskHistory([.init(day: 1000, free: 900 * gb), .init(day: 1001, free: 894 * gb), .init(day: 1002, free: 884 * gb)]))
        #expect(d.pages == [.init(day: 1001, changes: [.init(docker, 6 * gb)]), .init(day: 1002, changes: [.init(xcode, 10 * gb, place: "~/x")])])
        #expect(d.answer(today: 1003) == .day(1002, xcode, 10 * gb))
    }

    @Test func aCleanUpLandsOnTheDayTheSpaceCameBack() {
        var d = DiskDiary()
        d.note(reading(noon(1000), used: 100 * gb, ["x": (xcode, 50 * gb)]), arrivals: [])
        // Cleaned in the evening of the first day, read again on the next.
        d.note(reading(noon(1001), used: 70 * gb, ["x": (xcode, 20 * gb)]), arrivals: [], levels: DiskHistory([.init(day: 1000, free: 930 * gb)]))
        #expect(d.pages == [.init(day: 1000, changes: [.init(xcode, -30 * gb)])])
    }

    @Test func sameDayIsWorkedOutAnewAndTheNextDaySettlesIt() {
        var d = DiskDiary()
        d.note(reading(noon(1000), used: 100 * gb, ["x": (xcode, 50 * gb)]), arrivals: [])
        for grown in [2, 5] as [Int64] {
            d.note(reading(noon(1001, hour: 10 + Int(grown)), used: (100 + grown) * gb, ["x": (xcode, (50 + grown) * gb)]), arrivals: [.init(owner: xcode, day: 1001, bytes: grown * gb)])
        }
        #expect(d.pages.map(\.added) == [5 * gb])
        d.note(reading(noon(1002), used: 108 * gb, ["x": (xcode, 58 * gb)]), arrivals: [.init(owner: xcode, day: 1001, bytes: gb), .init(owner: xcode, day: 1002, bytes: 2 * gb)])
        #expect(d.pages.map(\.day) == [1001, 1002] && d.pages.map(\.added) == [6 * gb, 2 * gb])
    }

    /// Permission given or taken away is not growth.
    @Test func whatCouldBeReadOnlyOnceIsNotGrowth() {
        var d = DiskDiary()
        d.note(reading(noon(1000), used: 100 * gb, ["~/Library/Containers": (.place("~/Library"), 0), "x": (xcode, 10 * gb)], closed: ["~/Library/Containers"]), arrivals: [])
        d.note(reading(noon(1001), used: 103 * gb, ["~/Library/Containers/com.docker.docker": (docker, 40 * gb), "x": (xcode, 13 * gb)]), arrivals: [])
        #expect(d.pages == [.init(day: 1001, changes: [.init(xcode, 3 * gb)])])
        d.note(reading(noon(1002), used: 105 * gb, ["~/Library/Containers/com.docker.docker": (docker, 42 * gb), "x": (xcode, 13 * gb)]), arrivals: [])
        #expect(d.pages.last == .init(day: 1002, changes: [.init(docker, 2 * gb)]))
    }

    @Test func changesAddUpToTheDisk() {
        var d = DiskDiary()
        d.note(reading(noon(1000), used: 100 * gb, ["x": (xcode, 50 * gb), "a": (.photos, 5 * gb)]), arrivals: [])
        d.note(reading(noon(1002), used: 109 * gb, ["x": (xcode, 57 * gb), "a": (.photos, 5 * gb + 3), "t": (.trash, 4 * gb)]),
               arrivals: [.init(owner: xcode, day: 1001, bytes: 5 * gb), .init(owner: .trash, day: 1002, bytes: 9 * gb)])
        #expect(d.pages.flatMap(\.changes).reduce(0) { $0 + $1.bytes } == 9 * gb)
    }

    @Test func forgetsAfterThreeMonthsAndSurvivesTheClock() throws {
        var d = DiskDiary()
        d.note(reading(noon(1000), used: 100 * gb, ["x": (xcode, 50 * gb)]), arrivals: [.init(owner: xcode, day: 990, bytes: gb)])
        d.note(reading(noon(1081), used: 100 * gb, ["x": (xcode, 50 * gb)]), arrivals: [])
        #expect(d.pages.isEmpty)
        d.note(reading(noon(900), used: 100 * gb, ["x": (xcode, 50 * gb)]), arrivals: [])
        #expect(d.started == 900)
        let s = try Sandbox(), file = DiskDiary.file(in: s.workspace, id: "x")
        #expect(DiskDiary.load(file).isEmpty)
        try d.save(file)
        #expect(DiskDiary.load(file) == d)
    }

    @Test func onlyOneReadsAtATime() async throws {
        let s = try Sandbox(), file = DiskDiary.file(in: s.workspace, id: "x")
        let inner = await DiskDiary.alone(file) { await DiskDiary.alone(file) { 1 } }
        #expect(inner == .some(nil))
        #expect(await DiskDiary.alone(file) { 1 } == 1)
    }

    // MARK: The answer

    private func diary(_ days: [(Int, [(DiskOwner, Int64)])]) -> DiskDiary {
        var d = DiskDiary()
        d.note(reading(noon(1000), used: 100 * gb, [:]), arrivals: days.flatMap { day, all in all.map { Arrival(owner: $0.0, day: day, bytes: $0.1) } })
        return d
    }

    @Test func answersInTheRightWay() {
        #expect(diary([]).answer(today: 1000) == .quiet)
        #expect(diary([(999, [(xcode, gb / 2)])]).answer(today: 1000) == .quiet)
        // This week matters more than a bigger day three weeks ago.
        #expect(diary([(980, [(docker, 30 * gb)]), (998, [(xcode, 4 * gb)])]).answer(today: 1000) == .day(998, xcode, 4 * gb))
        #expect(diary([(980, [(docker, 30 * gb)])]).answer(today: 1000) == .day(980, docker, 30 * gb))
        // Little by little adds up to more than any single day.
        #expect(diary((994...1000).map { ($0, [(docker, 2 * gb)]) } + [(997, [(xcode, 3 * gb)])]).answer(today: 1000) == .slowly(docker, 14 * gb, days: 7))
        // A name helps more than "macOS".
        #expect(diary([(998, [(.system, 6 * gb), (xcode, 5 * gb)])]).answer(today: 1000) == .day(998, xcode, 5 * gb))
    }

    @Test func whatWasCleanedExplainsNothing() {
        var d = diary([(998, [(xcode, 14 * gb), (docker, 3 * gb)])])
        d.note(reading(noon(1000, hour: 13), used: 100 * gb, ["x": (xcode, 20 * gb)]), arrivals: [.init(owner: xcode, day: 998, bytes: 14 * gb), .init(owner: docker, day: 998, bytes: 3 * gb)])
        d.note(reading(noon(1001), used: 86 * gb, ["x": (xcode, 6 * gb)]), arrivals: [])
        #expect(d.answer(today: 1001) == .day(998, docker, 3 * gb))
    }

    // MARK: The forecast

    @Test func oneBigInstallIsNotAPace() {
        func fill(_ days: [Int64]) -> DiskHistory {
            var free = 200 * gb, h = DiskHistory()
            for (i, d) in days.enumerated() { free -= d * gb; h.note(free, on: 100 + i) }
            return h
        }
        #expect(fill([0, 1, 1, 15, 1, 1, 1, 1]).forecast(total: 1000 * gb) == .fills(inDays: 179, perDay: gb))
        #expect(fill([0, 1, 15, 1, 1, 15, 1, 1]).forecast(total: 1000 * gb) == .fills(inDays: 33, perDay: 5 * gb))
        #expect(fill([0, 0, 0, 14, 0, 0, 0]).forecast(total: 1000 * gb) == .steady)
    }
}
