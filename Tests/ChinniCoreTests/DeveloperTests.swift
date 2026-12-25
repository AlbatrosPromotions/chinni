import Foundation
import Testing
@testable import ChinniCore

/// Pretend `simctl` and `docker`: they answer from files and write down what they were asked to do.
private extension Sandbox {
    var bin: URL { root.appending(path: "bin") }

    func tools(devices: String = #"{"devices":{}}"#, runtimes: String = "{}", docker: String = "{}") throws {
        try fm.createDirectory(at: bin, withIntermediateDirectories: true)
        for (name, text) in [("devices", devices), ("runtimes", runtimes), ("docker-df", docker)] {
            try text.write(to: bin.appending(path: name), atomically: true, encoding: .utf8)
        }
        let script = """
        #!/bin/sh
        d="$(dirname "$0")"
        case "$*" in
          "list -j devices") cat "$d/devices" ;;
          "runtime list -j") cat "$d/runtimes" ;;
          "system df -v --format json") cat "$d/docker-df" ;;
          *) echo "$(basename "$0") $*" >> "$d/asked" ;;
        esac
        """
        for name in ["simctl", "docker"] {
            let url = bin.appending(path: name)
            try script.write(to: url, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
    }
    var asked: [String] { (try? String(contentsOf: bin.appending(path: "asked"), encoding: .utf8))?.split(separator: "\n").map(String.init) ?? [] }
    func scanDeveloper(running: Set<String> = []) async throws -> [CleanItem] {
        try await DeveloperScanner(workspace, runningApps: running).scan { _ in }
    }
}

@Suite struct DeveloperTests {
    private let old = "11111111-1111-4111-8111-111111111111", mine = "22222222-2222-4222-8222-222222222222", open = "33333333-3333-4333-8333-333333333333"
    private func devices(openState: String = "Booted", mineState: String = "Shutdown") -> String {
        """
        {"devices":{
          "com.apple.CoreSimulator.SimRuntime.iOS-26-5":[{"udid":"\(old)","name":"iPhone 17","state":"Shutdown","isAvailable":false}],
          "com.apple.CoreSimulator.SimRuntime.iOS-27-2":[
            {"udid":"\(mine)","name":"iPhone 18","state":"\(mineState)","isAvailable":true,"lastBootedAt":"2026-12-01T10:00:00Z"},
            {"udid":"\(open)","name":"iPad","state":"\(openState)","isAvailable":true}]}}
        """
    }
    private func fill(_ s: Sandbox) throws {
        for (id, size) in [(old, 2_000_000), (mine, 60_000_000), (open, 60_000_000)] {
            try s.file("Library/Developer/CoreSimulator/Devices/\(id)/data/x", bytes: size)
        }
    }

    @Test func ticksOnlyWhatComesBackByItself() async throws {
        let s = try Sandbox(); try s.tools()
        let comesBack = ["Library/Developer/Xcode/DerivedData/Chinni-abcdefghijklmnopqrstuvwxyzab", ".npm/_cacache", "Library/Caches/Homebrew"]
        let needsAnEye = ["Library/Developer/Xcode/Archives/2026-05-01", "Library/pnpm/store", ".npm/_npx", ".cache/ishim", ".android/avd/Pixel.avd", ".m2/repository"]
        for p in comesBack + needsAnEye { try s.file("\(p)/d", bytes: 1_500_000) }
        try s.file(".npm/_logs/d", bytes: 1_500_000)
        // This one belongs to AI agents.
        try s.file(".cache/huggingface/hub/models--a--b/d", bytes: 1_500_000)
        let items = try await s.scanDeveloper()
        let home = s.workspace.home.path + "/"
        #expect(Set(items.map { $0.url.path.replacingOccurrences(of: home, with: "") }) == Set(comesBack + needsAnEye))
        #expect(Set(items.filter(\.preselected).map { $0.url.path.replacingOccurrences(of: home, with: "") }) == Set(comesBack))
        #expect(items.contains { $0.name == "Chinni" && $0.group == "Xcode" })
        // Listed once, not again among ordinary caches.
        #expect(try await JunkScanner(s.workspace, runningApps: []).scan { _ in }.isEmpty)
    }

    @Test func anOpenOwnerStopsTheRemoval() async throws {
        let s = try Sandbox(); try s.tools()
        let built = try s.file("Library/Developer/Xcode/DerivedData/A/d", bytes: 1_500_000).deletingLastPathComponent()
        let item = try #require(try await s.scanDeveloper().first)
        #expect(item.preselected)
        #expect(try await s.scanDeveloper(running: ["com.apple.dt.Xcode"]).first?.verdict == .review)
        // Xcode was opened after the scan.
        await #expect(throws: SafetyError.appIsRunning) { try await s.remover(running: ["com.apple.dt.Xcode"]).moveToTrash(item) }
        #expect(s.exists(built))
        let removed = try await s.remover().moveToTrash(item)
        #expect(!s.exists(built) && s.exists(removed.trashed) && s.exists(built.deletingLastPathComponent()))
    }

    @Test func aCacheInUseWaits() async throws {
        let s = try Sandbox(); try s.tools()
        let lock = try s.file(".gradle/caches/8/lock", bytes: 1_500_000), item = try #require(try await s.scanDeveloper().first)
        #expect(item.preselected)
        let build = try FileHandle(forReadingFrom: lock)
        #expect(try await s.scanDeveloper().first?.preselected == false)
        await #expect(throws: SafetyError.inUse) { try await s.remover().moveToTrash(item) }
        #expect(s.exists(lock))
        try build.close()
        #expect(s.exists(try await s.remover().moveToTrash(item).trashed) && !s.exists(lock))
    }

    @Test func guardKnowsOnlyTheListedPlaces() throws {
        let s = try Sandbox(), g = SafetyGuard(s.workspace), home = s.workspace.home
        try s.file("Documents/a/b"); try s.file(".npm/_cacache/x"); try s.file("Library/Developer/Xcode/DerivedData/A/Build/x")
        try s.file("Library/Developer/CoreSimulator/Devices/\(mine)/data/x"); try s.file("Library/Developer/CoreSimulator/Devices/device_set.plist")
        try s.fm.createSymbolicLink(at: home.appending(path: "Library/Developer/Xcode/DerivedData/link"), withDestinationURL: home.appending(path: "Documents"))
        func item(_ path: String, _ kind: CleanItem.Kind) -> CleanItem {
            CleanItem(url: home.appending(path: path), kind: kind, name: "", group: "", size: 1, verdict: .safe)
        }
        let derived = "Library/Developer/Xcode/DerivedData", devices = "Library/Developer/CoreSimulator/Devices"
        for bad in [item("Documents/a", .developer), item(".npm", .developer), item(".npm/_cacache/x", .developer), item(derived, .developer),
                    item("\(derived)/A/Build", .developer), item("\(derived)/link", .developer), item("\(derived)/link/a", .developer),
                    item("\(devices)/\(mine)", .developer), item(devices, .simulator(id: "Devices")), item("\(devices)/device_set.plist", .simulator(id: "device_set.plist")),
                    item("\(devices)/\(mine)", .simulator(id: old)), item("Documents/a", .simulator(id: mine)),
                    item("tool", .tool(.simulatorRuntime(id: "all")))] {
            #expect(throws: SafetyError.self, "\(bad.url.path)") { try g.check(bad) }
        }
        for good in [item(".npm/_cacache", .developer), item("\(derived)/A", .developer), item("\(devices)/\(mine)", .simulator(id: mine)), item("tool", .tool(.dockerBuildCache))] {
            #expect(throws: Never.self, "\(good.url.path)") { try g.check(good) }
        }
    }

    @Test func simulatorsAreNeverTickedAndCanBePutBack() async throws {
        let s = try Sandbox(); try s.tools(devices: devices()); try fill(s)
        let items = try await s.scanDeveloper()
        #expect(items.count == 3 && !items.contains(where: \.preselected))
        #expect(items.first { $0.url.lastPathComponent == open }?.verdict == .blocked)
        let gone = try #require(items.first { $0.url.lastPathComponent == old })
        #expect(gone.name == "iPhone 17, iOS 26.5" && gone.group == DeveloperScanner.deadSimulators)
        let removed = try await s.remover().moveToTrash(gone)
        // Xcode keeps its record while the folder can still come back from the Trash.
        #expect(s.exists(removed.trashed) && !s.exists(gone.url) && s.asked.isEmpty)
        try s.remover().erase(removed)
        #expect(!s.exists(removed.trashed) && s.asked == ["simctl delete \(old)"])

        // Started after the scan.
        let other = try #require(items.first { $0.url.lastPathComponent == mine })
        try s.tools(devices: devices(mineState: "Booted"))
        await #expect(throws: SafetyError.appIsRunning) { try await s.remover().moveToTrash(other) }
        #expect(s.exists(other.url))
    }

    private let images = """
    {"Images":[{"Repository":"<none>","Containers":"0","UniqueSize":"1.5GB"},{"Repository":"<none>","Containers":"1","UniqueSize":"9GB"},
               {"Repository":"postgres","Containers":"0","UniqueSize":"7GB"}],
     "Containers":[{"Size":"3GB"}],"Volumes":[{"Name":"baza","Size":"28GB"}],
     "BuildCache":[{"InUse":"false","Shared":"false","Size":"800MB"},{"InUse":"true","Shared":"false","Size":"5GB"}]}
    """

    @Test func dockerOffersOnlyLeftovers() async throws {
        let s = try Sandbox(); try s.tools(docker: images)
        let items = try await s.scanDeveloper()
        #expect(items.map(\.size) == [1_500_000_000, 800_000_000])
        #expect(items.allSatisfy { $0.skipsTrash && !$0.preselected && $0.verdict == .review })
        for item in items { #expect(try await s.remover().moveToTrash(item).trashed == nil) }
        #expect(s.asked == ["docker image prune --force", "docker builder prune --all --force"])
    }

    @Test func systemsStayWhileASimulatorIsOpen() async throws {
        let id = "44444444-4444-4444-8444-444444444444", s = try Sandbox()
        let runtimes = """
        {"\(id)":{"identifier":"\(id)","version":"27.2","build":"24B1","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.iOS-27-2","sizeBytes":8000000000,"deletable":true},
         "x":{"identifier":"x","version":"26.5","build":"23A1","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.iOS-26-5","sizeBytes":8000000000,"deletable":false}}
        """
        try s.tools(devices: devices(), runtimes: runtimes)
        let item = try #require(try await s.scanDeveloper().first { $0.skipsTrash })
        #expect(item.name == "iOS 27.2 (24B1) tizimi" && !item.preselected)
        await #expect(throws: SafetyError.appIsRunning) { try await s.remover().moveToTrash(item) }
        #expect(s.asked.isEmpty)
        try s.tools(devices: devices(openState: "Shutdown"), runtimes: runtimes)
        _ = try await s.remover().moveToTrash(item)
        #expect(s.asked == ["simctl runtime delete \(id)"])
    }

    @Test func worksWithoutAnyTool() async throws {
        let s = try Sandbox(); try s.file(".npm/_cacache/d", bytes: 1_500_000)
        #expect(try await s.scanDeveloper().map(\.name) == ["npm"])
        let job = CleanItem(url: URL(filePath: "/tool/x"), kind: .tool(.dockerBuildCache), name: "", group: "", size: 1, verdict: .review)
        await #expect(throws: SafetyError.toolFailed) { try await s.remover().moveToTrash(job) }
    }

    @Test func readsNamesAndSizes() {
        #expect(DeveloperTools.system("com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4") == "iOS 27.2")
        #expect(DeveloperTools.system("com.apple.CoreSimulator.SimRuntime.xrOS-26-0") == "visionOS 26.0")
        #expect(DeveloperTools.bytes("13.32kB") == 13_320 && DeveloperTools.bytes("5.5GB") == 5_500_000_000 && DeveloperTools.bytes("N/A") == 0)
    }
}
