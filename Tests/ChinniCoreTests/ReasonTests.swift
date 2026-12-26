import Foundation
import Testing
@testable import ChinniCore

@Suite struct ReasonTests {
    private func item(_ kind: CleanItem.Kind, _ group: Phrase, _ verdict: Verdict, note: Phrase = "") -> CleanItem {
        CleanItem(url: URL(filePath: "/x"), kind: kind, name: "x", group: group, note: note, size: 1, verdict: verdict)
    }

    @Test func whatMayBeTickedByItselfIsNeverAPersonsOwnFile() {
        let own: [Reason] = [.untouched, .recordings, .copies, .installers, .halfYear, .month, .oldProjects, .idleProjects, .chats, .deadSimulators]
        #expect(Reason.of(item(.junk, JunkScanner.appCaches, .safe)) == .caches)
        #expect(Reason.of(item(.junk, JunkScanner.logs, .safe)) == .logs)
        #expect(Reason.of(item(.junk, JunkScanner.logs, .review)) == nil)
        for (group, reason) in [(LargeFileScanner.old, Reason.untouched), (LargeFileScanner.recordings, .recordings), (LargeFileScanner.installers, .installers)] {
            #expect(Reason.of(item(.largeFile, group, .review)) == reason && own.contains(reason))
        }
        #expect(Reason.of(item(.largeFile, LargeFileScanner.recent, .review)) == nil)
        #expect(Reason.of(item(.worktree(repository: URL(filePath: "/r")), "r", .safe)) == .finished)
        #expect(Reason.of(item(.worktree(repository: URL(filePath: "/r")), "r", .review)) == nil)
        #expect(Reason.of(item(.buildCache(worktree: URL(filePath: "/r")), "r", .safe)) == .scratch)
        #expect(Reason.of(item(.agent, AgentScanner.caches, .safe, note: AgentScanner.replaced)) == .versions)
        #expect(Reason.of(item(.agent, AgentScanner.caches, .safe)) == .scratch)
        #expect(Reason.of(item(.agent, AgentScanner.caches, .review)) == nil)
        #expect(Reason.of(item(.agent, AgentScanner.models, .review)) == nil)
        #expect(Reason.of(item(.agent, AgentScanner.chats, .review)) == .chats)
        #expect(Reason.of(item(.developer, DeveloperScanner.xcode, .safe)) == .builds)
        #expect(Reason.of(item(.developer, DeveloperScanner.xcode, .review)) == nil)
        #expect(Reason.of(item(.developer, DeveloperScanner.packages, .safe)) == .packages)
        #expect(Reason.of(item(.simulator(id: "1"), DeveloperScanner.deadSimulators, .review)) == .deadSimulators)
        #expect(Reason.of(item(.simulator(id: "1"), DeveloperScanner.simulators, .review)) == nil)
        for g in [DeveloperScanner.docker, DeveloperScanner.deadSimulators, LargeFileScanner.old, AgentScanner.chats] { #expect(Reason.of(item(.developer, g, .blocked)) == nil) }
    }

    @Test func appsAreJudgedByTheDayTheyWereOpened() {
        func app(_ days: Double?, _ verdict: Verdict = .review) -> InstalledApp {
            InstalledApp(app: item(.application(bundleID: "a.b"), "Ilovalar", verdict), leftovers: [], bundleID: "a.b", opened: days.map { Date.now.addingTimeInterval(-$0 * 86_400) })
        }
        #expect(Reason.of(app(200)) == .halfYear && Reason.of(app(40)) == .month && Reason.of(app(3)) == nil)
        // Nobody knows, or it is open now.
        #expect(Reason.of(app(nil)) == nil && Reason.of(app(200, .blocked)) == nil)
    }

    @Test func onlyFilmsThatSayTheyAreRecordings() {
        let home = URL(filePath: "/Users/x")
        for name in ["Desktop/Screen Recording 2026-09-01 at 10.00.00.mov", "Desktop/Запись экрана 2026-09-01 в 10.00.00.mov", "Desktop/Simulator Screen Recording - iPhone 17 - 2026-09-01 at 10.00.00.mp4",
                     "Downloads/ScreenRecording_09-01-2026 10-00-00_1.MP4", "Downloads/RPReplay_Final1693561234.MP4", "Downloads/GMT20260901-050000_Recording_1920x1080.mp4",
                     "Documents/Zoom/2026-09-01 10.00.00 Dars/video1234567890.mp4", "Documents/Zoom/2026-09-01 10.00.00 Dars/zoom_0.mp4", "Documents/Zoom/2026-09-01 10.00.00 Dars/audio1234.m4a"] {
            #expect(Recording.isOne(home.appending(path: name), home: home), "\(name)")
        }
        for name in ["Movies/toy 2024.mov", "Movies/recording.mov", "Movies/Screen Recording tahrirlangan.mov", "Documents/Zoom/oilaviy film.mp4", "Documents/Zoom/dars.pdf", "Movies/Zoom/video1.mp4", "Movies/2026-09-01 10-00-00.mkv",
                     "Desktop/Screen Recording 2026-09-01 at 10.00.00.zip"] {
            #expect(!Recording.isOne(home.appending(path: name), home: home), "\(name)")
        }
    }

    @Test func oneNameForAnAppAndItsInstaller() {
        for (file, app) in [("Figma-116.2 (1)", "Figma"), ("Install Spotify", "Spotify"), ("googlechrome", "Google Chrome"), ("zoomusInstallerFull", "zoom.us"), ("Docker", "Docker"), ("affinity-photo-2.5.5", "Affinity Photo 2"),
                            ("Telegram Desktop", "Telegram"), ("Xcode_26.2_Apple_silicon", "Xcode"), ("1Password-8.10-aarch64", "1Password")] {
            #expect(Installers.plain(file) == Installers.plain(app), "\(file)")
        }
        #expect(Installers.plain("oilaviy arxiv 2019") != Installers.plain("Arxiv"))
        #expect(Installers.plain("macOS-arm64").isEmpty)
    }

    @Test func anInstallerIsSpentOnlyWhenItsAppCameAfterIt() throws {
        let s = try Sandbox()
        func app(_ name: String) throws {
            let app = s.workspace.applicationFolders[0].appending(path: "\(name).app")
            try s.file("Contents/x", in: app)
            try (["CFBundleIdentifier": "com.foo.\(name.lowercased())"] as NSDictionary).write(to: app.appending(path: "Contents/Info.plist"))
        }
        func fetch(_ name: String, isMarked: Bool = true) throws -> URL {
            let url = try s.file("Downloads/\(name)")
            if isMarked { "0081;0;Safari;".withCString { _ = setxattr(url.path, "com.apple.quarantine", $0, 14, 0, 0) } }
            return url
        }
        let old = try fetch("Foo-1.2.dmg"), own = try fetch("Foo.dmg", isMarked: false), other = try fetch("Boshqa.dmg"), film = try fetch("Foo.mov")
        usleep(20_000)
        try app("Foo")
        usleep(20_000)
        let next = try fetch("Foo-1.3.dmg"), spent = Installers(s.workspace)
        #expect(spent.isSpent(old))
        // Made here, of an app that is not here, not an installer at all, and one that has not been put in yet.
        for url in [own, other, film, next] { #expect(!spent.isSpent(url), "\(url.lastPathComponent)") }
    }

    @Test func largeFilesComeWithTheirReasonAndWithoutATick() async throws {
        let s = try Sandbox(), big = Int(LargeFileScanner.minimum) + 1
        func file(_ path: String, days: Double) throws {
            let url = try s.file(path, bytes: big), day = Date.now.addingTimeInterval(-days * 86_400).timeIntervalSince1970
            var times = [timeval(tv_sec: Int(day), tv_usec: 0), timeval(tv_sec: Int(day), tv_usec: 0)]
            #expect(utimes(url.path, &times) == 0)
        }
        try file("Movies/toy.mov", days: 400)
        try file("Desktop/Screen Recording 2026-08-01 at 10.00.00.mov", days: 100)
        try file("Desktop/Screen Recording 2026-12-01 at 10.00.00.mov", days: 10)
        try file("Documents/arxiv.dmg", days: 200)
        let items = try await LargeFileScanner(s.workspace).scan { _ in }
        let reasons = Dictionary(uniqueKeysWithValues: items.map { ($0.name, Reason.of($0)) })
        #expect(reasons == ["toy.mov": .untouched, "Screen Recording 2026-08-01 at 10.00.00.mov": .recordings, "Screen Recording 2026-12-01 at 10.00.00.mov": nil, "arxiv.dmg": nil])
        #expect(items.allSatisfy { $0.verdict == .review && !$0.preselected })
    }

    @Test func everyReasonIsSaidInThreeLanguages() {
        for r in Reason.allCases { for p in [r.title, r.why] { #expect(Translations.table[p.key] != nil, "\(p.text)") } }
    }
}
