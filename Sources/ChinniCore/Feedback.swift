import Foundation
import IOKit

/// What a person says about the app, exactly as it will be sent: `bot/worker.js` passes these letters on to the author's Telegram.
/// No name goes with it. Whoever wants an answer opens the bot afterwards, and only then is seen.
public struct Feedback: Sendable, Equatable {
    public enum Kind: String, CaseIterable, Sendable {
        case bug, idea, other
        public var title: Phrase {
            switch self {
            case .bug: "Xato"
            case .idea: "Taklif"
            case .other: "Boşqa gap"
            }
        }
    }

    public var kind: Kind
    public var text: String
    /// Lines about the app and the Mac; empty when the person took them out.
    public var facts: [String]

    public init(kind: Kind, text: String, facts: [String] = []) {
        self.kind = kind
        self.text = text
        self.facts = facts
    }

    /// The bot takes a little more than this, for the lines below the text.
    public static let limit = 2000

    public var words: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Counted the way the bot counts, where an emoji is two letters or more.
    public var excess: Int { max(0, words.utf16.count - Self.limit) }
    public var canGo: Bool { !words.isEmpty && excess == 0 }

    /// The same tag in every message, so that one search in Telegram finds them all, in whatever language they are.
    public var heading: String { "#chinni \(kind.title.text)" }
    public var message: String { ([heading, words] + (facts.isEmpty ? [] : [facts.joined(separator: "\n")])).joined(separator: "\n\n") }

    public enum Trouble: Error, Equatable, Sendable { case offline, refused }

    /// Hands the message over. What comes back is the link that lets the author answer in Telegram.
    public func send(to address: URL) async throws(Trouble) -> URL? {
        var request = URLRequest(url: address.appending(path: "fikr"), timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Otherwise macOS adds its own version here, which the person has not seen.
        request.setValue("Chinni", forHTTPHeaderField: "User-Agent")
        request.setValue("*", forHTTPHeaderField: "Accept-Language")
        request.httpBody = try? JSONEncoder().encode(["text": message])
        let session = AIClient.session()
        defer { session.finishTasksAndInvalidate() }
        guard let (body, response) = try? await session.data(for: request) else { throw .offline }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw .refused }
        return Self.replyLink(body)
    }

    /// Only a Telegram page is ever opened, whatever the answer says.
    static func replyLink(_ body: Data) -> URL? {
        guard let link = (try? JSONDecoder().decode([String: String].self, from: body))?["reply"].flatMap({ URL(string: $0) }) else { return nil }
        return link.scheme == "https" && link.host() == "t.me" ? link : nil
    }

    /// Where the bot lives. Empty or not a safe address: the app then has no feedback button at all.
    public static func address(_ s: String?) -> URL? {
        guard let url = s.flatMap({ URL(string: $0) }), let host = url.host(), !host.isEmpty else { return nil }
        #if DEBUG
        if url.scheme == "http", host == "127.0.0.1" || host == "localhost" { return url }
        #endif
        return url.scheme == "https" ? url : nil
    }

    /// What helps to find a bug. No name of a person, a file or a folder, and no number that belongs to this Mac alone.
    public static func facts(version: String, section: String?, access: FullAccess) -> [String] {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let system = "\(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
        return ["Çinni \(version), macOS \(system)", machine,
                section.map { tr("Bölim: \($0)") },
                text(of: access)].compactMap(\.self)
    }

    private static func text(of access: FullAccess) -> String {
        switch access {
        case .given: tr("Töliq disk ruxsati bor")
        case .missing: tr("Töliq disk ruxsati yöq")
        case .unknown: tr("Töliq disk ruxsati aniqlanmadi")
        }
    }

    /// "MacBook Pro (16-inch, 2021), Apple M1 Pro". Intel Macs do not know their own name, only "MacBookPro16,1".
    static let machine: String? = {
        let parts = [productName ?? text("hw.model"), text("machdep.cpu.brand_string")].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }()

    private static var productName: String? {
        let entry = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        guard entry != 0 else { return nil }
        defer { IOObjectRelease(entry) }
        let data = IORegistryEntryCreateCFProperty(entry, "product-name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data
        return data.flatMap { String(data: $0.prefix { $0 != 0 }, encoding: .utf8) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func text(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
}
