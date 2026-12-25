import Foundation
import Testing
@testable import ChinniCore

@Suite struct LastLookTests {
    private func item(_ url: URL, _ kind: CleanItem.Kind = .largeFile, _ verdict: Verdict = .review) -> CleanItem {
        CleanItem(url: url, kind: kind, name: url.lastPathComponent, group: "Yaqinda işlatilgan", note: "\(3) ta \(Phrase("fayl"))", size: 5, lastUsed: Date(timeIntervalSince1970: 1000), verdict: verdict, preselected: verdict == .safe)
    }

    @Test func comesBackAsItWas() throws {
        let s = try Sandbox(), folder = LastLook.folder(in: s.workspace, id: "sinov")
        let look = LastLook(at: .now, items: [item(try s.file("Movies/a.mov")), item(try s.file("Library/Caches/x/a"), .junk, .safe), item(URL(filePath: "/docker"), .tool(.dockerBuildCache), .safe)])
        look.save("large", version: "1", in: folder)
        let back = try #require(LastLook.load("large", version: "1", in: folder))
        #expect(back.items == look.items && abs(back.at.timeIntervalSince(look.at)) < 0.01)
        #expect(back.items[1].preselected && back.items[0].note.text == look.items[0].note.text)
        #expect(LastLook.load("junk", version: "1", in: folder) == nil)
    }

    /// The person sees only the very file that was on the list.
    @Test func leavesOutWhatIsNotTheSame() throws {
        let s = try Sandbox(), folder = LastLook.folder(in: s.workspace, id: "sinov")
        let same = try s.file("Movies/same.mov"), gone = try s.file("Movies/gone.mov"), written = try s.file("Movies/written.mov"), replaced = try s.file("Movies/replaced.mov")
        LastLook(at: .now, items: [same, gone, written, replaced].map { item($0) }).save("large", version: "1", in: folder)
        try s.fm.removeItem(at: gone)
        try Data("yangi".utf8).write(to: written)
        try s.fm.removeItem(at: replaced)
        try s.file("Movies/replaced.mov")
        #expect(LastLook.load("large", version: "1", in: folder)?.items.map(\.name) == ["same.mov"])
    }

    @Test func anAppGoesWithItsLeftovers() throws {
        let s = try Sandbox(), folder = LastLook.folder(in: s.workspace, id: "sinov")
        func app(_ name: String) throws -> InstalledApp {
            InstalledApp(app: item(try s.file("Applications/\(name).app/x").deletingLastPathComponent(), .application(bundleID: name)), leftovers: [item(try s.file("Library/Caches/\(name)/a"), .leftover(bundleID: name))], bundleID: name)
        }
        let one = try app("bir"), two = try app("ikki")
        LastLook(at: .now, items: [], apps: [one, two]).save("apps", version: "1", in: folder)
        try s.fm.removeItem(at: one.app.url)
        try s.fm.removeItem(at: two.leftovers[0].url)
        let back = try #require(LastLook.load("apps", version: "1", in: folder))
        #expect(back.apps.map(\.bundleID) == ["ikki"] && back.apps[0].leftovers.isEmpty && back.items == [two.app])
    }

    @Test func notWhenItIsOldOrFromAnotherVersion() throws {
        let s = try Sandbox(), folder = LastLook.folder(in: s.workspace, id: "sinov")
        LastLook(at: .now, items: []).save("junk", version: "1", in: folder)
        #expect(LastLook.load("junk", version: "1", in: folder)?.items.isEmpty == true)
        #expect(LastLook.load("junk", version: "2", in: folder) == nil)
        #expect(LastLook.load("junk", version: "1", in: folder, now: .now + 4 * 24 * 3600) == nil)
    }
}
