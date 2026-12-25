import Foundation
import Testing
@testable import ChinniCore

@Suite struct FeedbackTests {
    /// The window shows these three parts, so nothing else may be in the message.
    @Test func theMessageIsWhatTheWindowShows() {
        let f = Feedback(kind: .bug, text: "  Xarita oçilmadi\n", facts: ["Çinni 0.7.1, macOS 27.3", "Mac16,1"])
        #expect(f.message == "\(f.heading)\n\nXarita oçilmadi\n\nÇinni 0.7.1, macOS 27.3\nMac16,1")
        #expect(Feedback(kind: .idea, text: "Salom").message.hasSuffix("\n\nSalom"))
    }

    /// `bot/worker.js` turns away any other first line.
    @Test func theBotKnowsEveryHeading() throws {
        for kind in Feedback.Kind.allCases {
            for language in Language.allCases {
                let heading = "#chinni \(kind.title.text(in: language))"
                #expect(heading.wholeMatch(of: /#chinni [^\n#·]{1,40}/) != nil, "\(heading)")
            }
        }
        let bot = try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../bot/worker.js").standardizedFileURL, encoding: .utf8)
        let most = try #require(bot.firstMatch(of: /const MOST = (\d+);/).flatMap { Int($0.1) })
        #expect(bot.contains("/^#chinni [^\\n#·]{1,40}$/"))
        let longest = Feedback(kind: .other, text: String(repeating: "a", count: Feedback.limit), facts: Feedback.facts(version: "10.10.10", section: "Dasturçi axlati", fullAccess: false))
        #expect(longest.canGo && longest.message.utf16.count <= most)
    }

    @Test func whatCannotGo() {
        #expect(!Feedback(kind: .bug, text: " \n ").canGo)
        #expect(!Feedback(kind: .bug, text: String(repeating: "a", count: Feedback.limit + 1)).canGo)
        // The bot counts an emoji as several letters.
        #expect(Feedback(kind: .bug, text: String(repeating: "👍", count: Feedback.limit)).excess == Feedback.limit)
    }

    @Test func factsNameNobody() {
        let all = Feedback.facts(version: "0.7.1", section: "Umumiy", fullAccess: true).joined(separator: "\n")
        #expect(all.contains("0.7.1") && all.contains("macOS"))
        #expect(!all.contains(NSUserName()) && !all.contains(NSFullUserName()) && !all.contains(ProcessInfo.processInfo.hostName))
    }

    @Test func opensOnlyTelegram() {
        func link(_ s: String) -> URL? { Feedback.replyLink(Data(#"{"reply":"\#(s)"}"#.utf8)) }
        #expect(link("https://t.me/chinni_bot?start=5_ab")?.absoluteString == "https://t.me/chinni_bot?start=5_ab")
        for bad in ["http://t.me/a", "https://t.me.evil.com/a", "https://evil.com/t.me", "file:///etc/passwd", "tg://resolve?domain=a", ""] { #expect(link(bad) == nil, "\(bad)") }
        #expect(Feedback.replyLink(Data("salom".utf8)) == nil)
    }

    @Test func noAddressMeansNoButton() {
        #expect(Feedback.address(nil) == nil && Feedback.address("") == nil && Feedback.address("salom") == nil && Feedback.address("http://example.com") == nil)
        #expect(Feedback.address("https://chinni-fikr.sinov.workers.dev") != nil)
    }
}
