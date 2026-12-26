import Foundation

/// Whose AI answers. The person brings a key of their own; Cubeam has none and stands in between nobody.
/// Names, addresses and prices were read from the providers' own pages on 2026-12-25.
public enum AIProvider: String, CaseIterable, Sendable, Identifiable {
    case claude, openai, gemini
    public var id: String { rawValue }

    public var name: String { switch self { case .claude: "Claude"; case .openai: "OpenAI"; case .gemini: "Gemini" } }
    public var company: String { switch self { case .claude: "Anthropic"; case .openai: "OpenAI"; case .gemini: "Google" } }

    var base: URL {
        switch self {
        case .claude: URL(string: "https://api.anthropic.com")!
        case .openai: URL(string: "https://api.openai.com")!
        case .gemini: URL(string: "https://generativelanguage.googleapis.com")!
        }
    }
    /// Where a key is made.
    public var keysPage: URL {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/keys/api-keys")!
        case .openai: URL(string: "https://platform.openai.com/api-keys")!
        case .gemini: URL(string: "https://aistudio.google.com/apikey")!
        }
    }

    /// The first one is used until the person picks another.
    public var models: [AIModel] {
        switch self {
        case .claude: [
            AIModel(id: "claude-opus-5-6", name: "Opus 5.6", input: 4, output: 20),
            AIModel(id: "claude-sonnet-5-6", name: "Sonnet 5.6", input: 2, output: 10),
            AIModel(id: "claude-haiku-5-5", name: "Haiku 5.5", input: 0.10, output: 0.50),
        ]
        case .openai: [
            AIModel(id: "gpt-6.2-sol", name: "GPT‑6.2 Sol", input: 2, output: 10),
            AIModel(id: "gpt-6.3-astra", name: "GPT‑6.3 Astra", input: 8, output: 40),
            AIModel(id: "gpt-6-luna", name: "GPT‑6 Luna", input: 0.10, output: 0.50),
        ]
        case .gemini: [
            AIModel(id: "gemini-helium", name: "Helium", input: 1.50, output: 7.50, hasFreeTier: true),
            AIModel(id: "gemini-4-carbon", name: "4 Carbon", input: 4, output: 20),
            AIModel(id: "gemini-3.5-flash-lite", name: "3.5 Flash‑Lite", input: 0.30, output: 2.50, hasFreeTier: true),
        ]
        }
    }
    public func model(_ id: String?) -> AIModel { models.first { $0.id == id } ?? models[0] }
}

public struct AIModel: Sendable, Equatable, Identifiable {
    public let id: String, name: String
    /// Dollars for a million tokens.
    public let input: Double, output: Double
    /// Google lets some models be used without paying, and then may learn from what was sent.
    public var hasFreeTier = false

    public func cost(input i: Int, output o: Int) -> Double { (Double(i) * input + Double(o) * output) / 1_000_000 }

    /// Before sending nobody knows how long the answer will be. This much is usual for a plan, the thinking included.
    static let usualAnswer = 2_600
    /// Letters of JSON and Uzbek for one token, on the careful side.
    static let lettersPerToken = 2.8
    public static func tokens(letters: Int) -> Int { Int((Double(letters) / lettersPerToken).rounded(.up)) }
    public func estimate(letters: Int) -> Double { cost(input: Self.tokens(letters: letters), output: Self.usualAnswer) }
}

/// What a pasted text looks like, before anything is sent anywhere.
public enum PastedKey: Sendable, Equatable {
    case empty
    case key(AIProvider)
    /// Fits none of the known beginnings, so the person says whose it is.
    case unknown
    /// Manages a company's account and cannot ask questions.
    case admin(AIProvider)
    /// Signs in to a subscription. It belongs to that program alone.
    case subscription
    /// Has spaces, line breaks or letters no key has.
    case broken

    public static func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    public init(_ text: String) {
        let t = Self.clean(text)
        func starts(_ s: String...) -> Bool { s.contains { t.hasPrefix($0) } }
        self = if t.isEmpty { .empty }
            else if t.count < 20 || t.count > 512 || !t.utf8.allSatisfy({ (0x21...0x7E).contains($0) }) { .broken }
            else if starts("sk-ant-admin") { .admin(.claude) }
            else if starts("sk-ant-oat", "sk-ant-ort", "sk-ant-sid") { .subscription }
            else if starts("sk-ant-") { .key(.claude) }
            else if starts("sk-admin-") { .admin(.openai) }
            else if starts("sk-proj-", "sk-svcacct-") { .key(.openai) }
            else if starts("AIza", "AQ.") { .key(.gemini) }
            else if starts("sk-or-") { .unknown }
            else if starts("sk-") { .key(.openai) }
            else { .unknown }
    }
}
