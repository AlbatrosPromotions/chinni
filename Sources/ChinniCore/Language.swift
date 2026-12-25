import Foundation
import Synchronization

/// The languages of the interface. The text in the code is Uzbek; `Translations.swift` holds the others.
public enum Language: String, CaseIterable, Sendable, Identifiable {
    case uz, ru, en
    public var id: String { rawValue }

    private static let chosen = Mutex(Language.uz)
    /// Set once at the start and again when the person switches.
    public static var current: Language {
        get { chosen.withLock { $0 } }
        set { chosen.withLock { $0 = newValue } }
    }

    /// Its own name, so it can be found by someone who reads nothing else on the screen.
    public var name: String {
        switch self {
        case .uz: "Özbekça"
        case .ru: "Русский"
        case .en: "English"
        }
    }

    public var locale: Locale {
        switch self {
        case .uz: Locale(identifier: "uz_Latn_UZ")
        case .ru: Locale(identifier: "ru_RU")
        case .en: Locale(identifier: "en_US")
        }
    }

    /// B, KB, MB, GB, TB.
    public var sizeUnits: [String] { self == .ru ? ["Б", "КБ", "МБ", "ГБ", "ТБ"] : ["B", "KB", "MB", "GB", "TB"] }

    /// The first of the Mac's languages that the app knows, else English.
    public static func matching(_ preferred: [String]) -> Language {
        preferred.lazy.compactMap { Language(rawValue: String($0.prefix { $0 != "-" && $0 != "_" }).lowercased()) }.first ?? .en
    }

    /// "1 файл, 2 файла, 5 файлов": which of the listed forms goes with a number.
    func form(for n: Double) -> Int {
        switch self {
        case .uz: return 0
        case .en: return n == 1 ? 0 : 1
        case .ru:
            guard n == n.rounded(), abs(n) < 1e15 else { return 1 }
            let i = Int(abs(n)), last = i % 10, two = i % 100
            if last == 1, two != 11 { return 0 }
            return (2...4).contains(last) && !(12...14).contains(two) ? 1 : 2
        }
    }
}

/// A sentence that is put into words only when shown, so switching the language changes lists that were made earlier.
/// Written as an Uzbek literal: `let p: Phrase = "\(n) ta fayl"`. Names of files and folders go through `.plain`.
public struct Phrase: Sendable, Hashable, Codable, ExpressibleByStringInterpolation {
    enum Piece: Sendable, Hashable, Codable { case text(String), number(Double), phrase(Phrase) }

    /// The Uzbek text with `%@` in place of each value; the key in the translations.
    let key: String
    let pieces: [Piece]
    /// A name, never translated.
    let isPlain: Bool

    public init(stringLiteral value: String) { key = value; pieces = []; isPlain = false }
    public init(stringInterpolation s: StringInterpolation) { key = s.key; pieces = s.pieces; isPlain = false }
    private init(plain: String) { key = plain; pieces = []; isPlain = true }
    public static func plain(_ name: String) -> Phrase { Phrase(plain: name) }
    private init(key: String, pieces: [Piece]) { self.key = key; self.pieces = pieces; isPlain = false }
    /// The same sentence with "…" in place of every name in it.
    var withNamesHidden: Phrase {
        isPlain ? .plain("…") : Phrase(key: key, pieces: pieces.map { p in
            switch p { case .text: .text("…"); case .number: p; case .phrase(let q): .phrase(q.withNamesHidden) }
        })
    }

    public struct StringInterpolation: StringInterpolationProtocol {
        var key = "", pieces: [Piece] = []
        public init(literalCapacity: Int, interpolationCount: Int) { pieces.reserveCapacity(interpolationCount) }
        public mutating func appendLiteral(_ s: String) { key += s }
        private mutating func append(_ p: Piece) { key += "%@"; pieces.append(p) }
        public mutating func appendInterpolation(_ s: some StringProtocol) { append(.text(String(s))) }
        public mutating func appendInterpolation(_ n: Int) { append(.number(Double(n))) }
        public mutating func appendInterpolation(_ n: Double) { append(.number(n)) }
        public mutating func appendInterpolation(_ p: Phrase) { append(.phrase(p)) }
    }

    public static func == (a: Phrase, b: Phrase) -> Bool { a.key == b.key && a.pieces == b.pieces }
    public func hash(into h: inout Hasher) { h.combine(key); h.combine(pieces) }

    public var isEmpty: Bool { key.isEmpty }
    public var text: String { text(in: .current) }

    public func text(in language: Language) -> String {
        if isPlain { return key }
        let words = pieces.map { piece -> String in
            switch piece {
            case .text(let s): s
            case .number(let n): n.formatted(.number.precision(.fractionLength(0...1)).locale(language.locale))
            case .phrase(let p): p.text(in: language)
            }
        }
        // A text nobody has translated yet stays readable in Uzbek.
        guard language != .uz, let template = Translations.table[key]?[language] else { return Self.fill(key, words) }
        return fill(template, words, language)
    }

    private static func fill(_ key: String, _ words: [String]) -> String {
        guard !words.isEmpty else { return key }
        let parts = key.components(separatedBy: "%@")
        return parts.enumerated().map { $1 + ($0 < words.count && $0 < parts.count - 1 ? words[$0] : "") }.joined()
    }

    /// `%1` is the first value, `{1:file|files}` the form that goes with it.
    private func fill(_ template: String, _ words: [String], _ language: Language) -> String {
        guard !words.isEmpty else { return template }
        let c = Array(template)
        var out = "", i = 0
        while i < c.count {
            if c[i] == "%", i + 1 < c.count, let n = c[i + 1].wholeNumberValue, words.indices.contains(n - 1) {
                out += words[n - 1]
                i += 2
            } else if c[i] == "{", i + 2 < c.count, c[i + 2] == ":", let n = c[i + 1].wholeNumberValue, pieces.indices.contains(n - 1), let end = c[i...].firstIndex(of: "}") {
                let forms = String(c[(i + 3)..<end]).components(separatedBy: "|")
                if case .number(let v) = pieces[n - 1] { out += forms[min(language.form(for: v), forms.count - 1)] }
                i = end + 1
            } else {
                out.append(c[i])
                i += 1
            }
        }
        return out
    }
}

/// The phrase in the current language.
public func tr(_ p: Phrase) -> String { p.text }
