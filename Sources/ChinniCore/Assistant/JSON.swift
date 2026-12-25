import Foundation

/// JSON whose keys keep their order: the AI writes its answer in the order of the schema, so the sentence comes before the steps.
public indirect enum JSON: Sendable, Equatable {
    public struct Field: Sendable, Equatable {
        public var key: String, value: JSON
        public init(_ key: String, _ value: JSON) { self.key = key; self.value = value }
    }
    case null, bool(Bool), number(Double), string(String), array([JSON]), object([Field])

    public subscript(key: String) -> JSON? { if case .object(let f) = self { f.last { $0.key == key }?.value } else { nil } }
    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var number: Double? { if case .number(let n) = self { n } else { nil } }
    public var array: [JSON] { if case .array(let a) = self { a } else { [] } }

    public var text: String {
        switch self {
        case .null: "null"
        case .bool(let b): b ? "true" : "false"
        case .number(let n): n == n.rounded() && abs(n) < 1e15 ? String(Int64(n)) : String(n)
        case .string(let s): Self.quoted(s)
        case .array(let a): "[" + a.map(\.text).joined(separator: ",") + "]"
        case .object(let f): "{" + f.map { Self.quoted($0.key) + ":" + $0.value.text }.joined(separator: ",") + "}"
        }
    }

    private static func quoted(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\t": out += "\\t"
            case _ where u.value < 0x20 || (0x7F...0x9F).contains(u.value) || u == "\u{2028}" || u == "\u{2029}": out += String(format: "\\u%04x", u.value)
            default: out.unicodeScalars.append(u)
            }
        }
        return out + "\""
    }

    /// The whole text must be one value, or it is nil.
    public init?(_ text: String) {
        var r = Reader(text)
        guard let v = r.value(depth: 0), !r.isCut, r.atEnd else { return nil }
        self = v
    }

    /// Reads what has arrived so far of a value that is still being written: open strings, lists and objects are closed where the text stops.
    public static func partial(_ text: String) -> JSON? {
        var r = Reader(text)
        return r.value(depth: 0)
    }

    private struct Reader {
        private let c: [Unicode.Scalar]
        private var i = 0
        /// The text ended inside a value.
        private(set) var isCut = false
        init(_ s: String) { c = Array(s.unicodeScalars) }

        var atEnd: Bool { mutating get { space(); return i >= c.count } }
        private mutating func space() { while i < c.count, [" ", "\n", "\r", "\t"].contains(c[i]) { i += 1 } }

        mutating func value(depth: Int) -> JSON? {
            space()
            guard depth < 32 else { return nil }
            guard i < c.count else { isCut = true; return nil }
            switch c[i] {
            case "{": return object(depth)
            case "[": return array(depth)
            case "\"": return string().map(JSON.string)
            case "t": return word("true", .bool(true))
            case "f": return word("false", .bool(false))
            case "n": return word("null", .null)
            default:
                let start = i
                while i < c.count, c[i].isASCII, "+-.eE0123456789".unicodeScalars.contains(c[i]) { i += 1 }
                if i == c.count, depth > 0 { isCut = true; return nil }
                return Double(String(String.UnicodeScalarView(c[start..<i]))).flatMap { $0.isFinite ? .number($0) : nil }
            }
        }

        private mutating func word(_ w: String, _ v: JSON) -> JSON? {
            for u in w.unicodeScalars {
                guard i < c.count else { isCut = true; return nil }
                guard c[i] == u else { return nil }
                i += 1
            }
            return v
        }

        private mutating func object(_ depth: Int) -> JSON? {
            i += 1
            var fields: [Field] = []
            space()
            if i < c.count, c[i] == "}" { i += 1; return .object([]) }
            while true {
                space()
                guard i < c.count else { isCut = true; return .object(fields) }
                guard c[i] == "\"", let key = string() else { return nil }
                if isCut { return .object(fields) }
                space()
                guard i < c.count else { isCut = true; return .object(fields) }
                guard c[i] == ":" else { return nil }
                i += 1
                let v = value(depth: depth + 1)
                if let v { fields.append(Field(key, v)) } else if !isCut { return nil }
                if isCut { return .object(fields) }
                space()
                guard i < c.count else { isCut = true; return .object(fields) }
                if c[i] == "}" { i += 1; return .object(fields) }
                guard c[i] == "," else { return nil }
                i += 1
            }
        }

        private mutating func array(_ depth: Int) -> JSON? {
            i += 1
            var all: [JSON] = []
            space()
            if i < c.count, c[i] == "]" { i += 1; return .array([]) }
            while true {
                let v = value(depth: depth + 1)
                if let v { all.append(v) } else if !isCut { return nil }
                if isCut { return .array(all) }
                space()
                guard i < c.count else { isCut = true; return .array(all) }
                if c[i] == "]" { i += 1; return .array(all) }
                guard c[i] == "," else { return nil }
                i += 1
            }
        }

        private mutating func string() -> String? {
            i += 1
            var units: [UInt16] = []
            func made() -> String { String(decoding: units, as: UTF16.self) }
            while i < c.count {
                let u = c[i]
                i += 1
                switch u {
                case "\"": return made()
                case "\\":
                    guard i < c.count else { isCut = true; return made() }
                    let e = c[i]
                    i += 1
                    switch e {
                    case "n": units.append(10)
                    case "t": units.append(9)
                    case "r": units.append(13)
                    case "b": units.append(8)
                    case "f": units.append(12)
                    case "\"", "\\", "/": units.append(UInt16(e.value))
                    case "u":
                        guard i + 4 <= c.count else { isCut = true; i = c.count; return made() }
                        guard let n = UInt16(String(String.UnicodeScalarView(c[i..<(i + 4)])), radix: 16) else { return nil }
                        units.append(n)
                        i += 4
                        // Half of a pair at the very end would show as a box until the other half comes.
                        if i == c.count, (0xD800..<0xDC00).contains(n) { units.removeLast(); isCut = true; return made() }
                    default: return nil
                    }
                default: units.append(contentsOf: String(u).utf16)
                }
            }
            isCut = true
            return made()
        }
    }
}
