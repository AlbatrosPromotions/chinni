import Foundation

/// One question on its way out. Every provider gets the same words; only the envelope differs.
public struct AIAsk: Sendable, Equatable {
    public var model: String
    /// How to behave. Written by Cubeam, holds nothing about this Mac.
    public var rules: String
    /// The only thing about this Mac that leaves it.
    public var message: String
    public init(model: String, rules: String, message: String) { self.model = model; self.rules = rules; self.message = message }
    /// Thinking counts too. An answer that does not fit is thrown away, so there is room to spare.
    static let limit = 16_000
}

public enum AIEvent: Sendable, Equatable {
    case text(String)
    /// Another model took over: what came before does not count.
    case restart
    case usage(input: Int?, output: Int?)
    case finished
    case failed(AIFailure)
}

/// Why there is no answer. Nothing the server wrote is ever shown, it only helps to choose one of these.
public enum AIFailure: Error, Sendable, Equatable {
    case badKey, noCredit, spendLimit, tooOften, forbidden, noModel, noWorkspace, tooLong, busy, offline, silent, refused, cut, garbled
    case other(Int)

    public func text(_ p: AIProvider) -> Phrase {
        switch self {
        case .badKey: "\(p.name) bu kalitni qabul qilmadi. U eskirgan yoki öçirilgan bölişi mumkin."
        case .noCredit: "\(p.company) hisobida pul qolmagan. Uni saytida töldiriş mumkin."
        case .spendLimit: "\(p.company) hisobida belgilangan xarajat çegarasiga yetildi."
        case .tooOften: "Savollar juda tez-tez ketdi. Bir daqiqadan keyin urinib köring."
        case .forbidden: "\(p.name) ruxsat bermadi: kalitning huquqi yetmaydi yoki xizmat bu mamlakatda işlamaydi."
        case .noModel: "Bu model kalitingiz uçun oçilmagan. Boşqasini tanlang."
        case .noWorkspace: "Bu kalit bitta workspaceʼga boğlanmagan. Kalitni aniq bir workspace uçun yarating."
        case .tooLong: "Yuborilayotgan röyxat juda uzun. Bir qismini belgidan çiqaring."
        case .busy: "\(p.name) hozir band. Bir daqiqadan keyin urinib köring."
        case .offline: "Internetga ulanib bölmadi."
        case .silent: "\(p.name) javob bermay qoldi. Qayta söraş mumkin."
        case .refused: "\(p.name) bu savolga javob berişni istamadi. Uni boşqaça yozib köring."
        case .cut: "Javob oxirigaça yetib kelmadi. Savolni torroq qilib köring."
        case .garbled: "Javob çala keldi. Qayta söraş mumkin, u alohida hisoblanadi."
        case .other(let code): "\(p.name) xato qaytardi (\(String(code)))."
        }
    }
    /// The key itself has to be looked at, asking again will not help.
    public var isAboutKey: Bool { [.badKey, .forbidden, .noWorkspace].contains(self) }

    static func of(status: Int, body: Data) -> AIFailure {
        let error = JSON(String(decoding: body.prefix(20_000), as: UTF8.self))?["error"]
        let words = [error?["type"], error?["code"], error?["details"]?["error_code"]].compactMap { $0?.string }
        let message = (error?["message"]?.string ?? "").lowercased()
        func says(_ s: String...) -> Bool { s.contains { w in words.contains { $0.contains(w) } } }
        // Money first: it comes under several numbers.
        if says("spend_limit", "usage_limit") || message.contains("usage limit") { return .spendLimit }
        if status == 402 || says("credit_balance", "insufficient_quota", "payment_required") || message.contains("credit balance") { return .noCredit }
        if message.contains("anthropic-workspace-id") { return .noWorkspace }
        // Google answers a wrong key with 400.
        if status == 401 || says("authentication", "invalid_api_key") || message.contains("api key not valid") { return .badKey }
        return switch status {
        case 403: .forbidden
        case 404: .noModel
        case 413: .tooLong
        case 429: .tooOften
        case 408, 504: .silent
        case 500, 502, 503, 529: .busy
        case 400 where message.contains("too long") || message.contains("context"): .tooLong
        default: .other(status)
        }
    }
    /// The same for an error that arrives in the middle of an answer, where there is no status.
    static func of(word: String) -> AIFailure {
        if ["overloaded", "unavailable", "server_error", "api_error", "server_is_overloaded"].contains(where: word.contains) { return .busy }
        if ["safety", "prohibited", "blocked", "blocklist", "spii", "recitation", "content_filter", "invalid_prompt"].contains(where: word.contains) { return .refused }
        if word.contains("rate_limit") || word.contains("too_many") { return .tooOften }
        if word.contains("quota") || word.contains("payment") { return .noCredit }
        if word.contains("timeout") || word.contains("deadline") { return .silent }
        return .garbled
    }
}

extension AIProvider {
    private func request(_ base: URL?, _ path: String, key: String) -> URLRequest {
        var r = URLRequest(url: (base ?? self.base).appending(path: path))
        r.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        r.httpShouldHandleCookies = false
        r.setValue("Chinni", forHTTPHeaderField: "User-Agent")
        switch self {
        case .claude:
            r.setValue(key, forHTTPHeaderField: "x-api-key")
            r.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        case .openai: r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        case .gemini:
            r.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            r.setValue("2026-05-20", forHTTPHeaderField: "Api-Revision")
        }
        return r
    }

    /// The list of models costs nothing and answers only to a working key.
    func checkRequest(key: String, base: URL? = nil) -> URLRequest {
        var r = request(base, self == .gemini ? "v1beta/models" : "v1/models", key: key)
        r.timeoutInterval = 20
        return r
    }

    func askRequest(_ ask: AIAsk, key: String, base: URL? = nil) -> URLRequest {
        let path = switch self { case .claude: "v1/messages"; case .openai: "v1/responses"; case .gemini: "v1beta/interactions" }
        var r = request(base, path, key: key)
        r.httpMethod = "POST"
        r.timeoutInterval = 150
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        // A harmless question is sometimes declined by mistake; then Anthropic lets another of its models answer. Haiku has no stand-in.
        if self == .claude, !ask.model.contains("haiku") { r.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta") }
        r.httpBody = Data(body(ask).text.utf8)
        return r
    }

    private func body(_ ask: AIAsk) -> JSON {
        let model = JSON.Field("model", .string(ask.model)), stream = JSON.Field("stream", .bool(true))
        // Neither OpenAI nor Google is asked to keep the conversation.
        let forget = JSON.Field("store", .bool(false))
        switch self {
        case .claude:
            var all = [
                model, JSON.Field("max_tokens", .number(Double(AIAsk.limit))), stream, .init("system", .string(ask.rules)),
                .init("messages", .array([.object([.init("role", .string("user")), .init("content", .string(ask.message))])])),
                .init("output_config", .object([
                    .init("effort", .string("medium")),
                    .init("format", .object([.init("type", .string("json_schema")), .init("schema", Plan.schema)]))])),
            ]
            if !ask.model.contains("haiku") { all.append(.init("fallbacks", .string("default"))) }
            return .object(all)
        case .openai:
            return .object([
                model, stream, forget, .init("max_output_tokens", .number(Double(AIAsk.limit))), .init("instructions", .string(ask.rules)),
                .init("input", .string(ask.message)), .init("reasoning", .object([.init("effort", .string("medium"))])),
                .init("text", .object([.init("format", .object([
                    .init("type", .string("json_schema")), .init("name", .string("plan")), .init("strict", .bool(true)), .init("schema", Plan.schema)]))])),
            ])
        case .gemini:
            return .object([
                model, stream, forget, .init("system_instruction", .string(ask.rules)), .init("input", .string(ask.message)),
                .init("generation_config", .object([.init("max_output_tokens", .number(Double(AIAsk.limit))), .init("thinking_level", .string("medium"))])),
                .init("response_format", .object([
                    .init("type", .string("text")), .init("mime_type", .string("application/json")), .init("schema", Plan.schema)])),
            ])
        }
    }

    /// What one message of the stream says. Kinds nobody knows yet are skipped, as all three ask.
    func events(_ data: String) -> [AIEvent] {
        guard let m = JSON(data) else { return [] }
        func count(_ j: JSON?, _ key: String) -> Int? { j?[key]?.number.flatMap { Int(exactly: $0.rounded()) } }
        switch self {
        case .claude:
            switch m["type"]?.string {
            case "message_start":
                let u = m["message"]?["usage"]
                return [.usage(input: count(u, "input_tokens"), output: nil)]
            case "content_block_start": return m["content_block"]?["type"]?.string == "fallback" ? [.restart] : []
            case "content_block_delta":
                guard m["delta"]?["type"]?.string == "text_delta", let t = m["delta"]?["text"]?.string else { return [] }
                return [.text(t)]
            case "message_delta":
                let used = AIEvent.usage(input: count(m["usage"], "input_tokens"), output: count(m["usage"], "output_tokens"))
                return switch m["delta"]?["stop_reason"]?.string {
                case nil: [used]
                case "end_turn", "stop_sequence": [used, .finished]
                case "refusal": [used, .failed(.refused)]
                case "max_tokens", "model_context_window_exceeded": [used, .failed(.cut)]
                default: [used, .failed(.garbled)]
                }
            case "error": return [.failed(.of(word: m["error"]?["type"]?.string ?? ""))]
            default: return []
            }
        case .openai:
            let r = m["response"], used = AIEvent.usage(input: count(r?["usage"], "input_tokens"), output: count(r?["usage"], "output_tokens"))
            switch m["type"]?.string {
            case "response.output_text.delta": return m["delta"]?.string.map { [.text($0)] } ?? []
            case "response.refusal.delta", "response.refusal.done": return [.failed(.refused)]
            case "response.completed": return [used, .finished]
            case "response.incomplete": return [used, .failed(r?["incomplete_details"]?["reason"]?.string == "content_filter" ? .refused : .cut)]
            case "response.failed": return [used, .failed(.of(word: r?["error"]?["code"]?.string ?? ""))]
            case "error": return [.failed(.of(word: m["code"]?.string ?? ""))]
            default: return []
            }
        case .gemini:
            switch m["event_type"]?.string {
            case "step.delta":
                guard m["delta"]?["type"]?.string == "text", let t = m["delta"]?["text"]?.string else { return [] }
                return [.text(t)]
            case "interaction.completed":
                let i = m["interaction"], u = i?["usage"]
                // Google counts the thinking apart, though it is billed as output.
                let out = count(u, "total_output_tokens").map { $0 + (count(u, "total_thought_tokens") ?? 0) }
                let used = AIEvent.usage(input: count(u, "total_input_tokens"), output: out)
                return [used, i?["status"]?.string == "completed" ? .finished : .failed(.cut)]
            case "error": return [.failed(.of(word: m["error"]?["code"]?.string ?? ""))]
            default: return []
            }
        }
    }
}

/// Cuts a stream of bytes into the messages of server-sent events.
struct EventStream {
    private var line: [UInt8] = [], data: [String] = []
    /// Gives back a message when this byte completes one.
    mutating func take(_ byte: UInt8) -> String? {
        guard byte == 10 else {
            // Nothing sensible is this long.
            if line.count < 4_000_000 { line.append(byte) }
            return nil
        }
        if line.last == 13 { line.removeLast() }
        defer { line.removeAll(keepingCapacity: true) }
        if line.isEmpty { return flush() }
        let text = String(decoding: line, as: UTF8.self)
        if text.hasPrefix("data:") { data.append(String(text.dropFirst(text.hasPrefix("data: ") ? 6 : 5))) }
        return nil
    }
    /// The last message may come without an empty line after it.
    mutating func flush() -> String? {
        defer { data = [] }
        return data.isEmpty ? nil : data.joined(separator: "\n")
    }
}
