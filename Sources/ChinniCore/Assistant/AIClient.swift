import Foundation

/// Talks to one provider directly from this Mac. Keeps nothing: no cookies, no cache, no log, and the key goes to that provider only.
public struct AIClient: Sendable {
    public let provider: AIProvider
    private let key: String, base: URL?

    /// `base` is for tests with a pretend server.
    public init(_ provider: AIProvider, key: String, base: URL? = nil) {
        self.provider = provider
        self.key = PastedKey.clean(key)
        self.base = base
    }

    /// Follows no redirect, or the key would travel to wherever it points.
    private final class Strict: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
    }
    private static func session() -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.urlCredentialStorage = nil
        c.timeoutIntervalForResource = 600
        return URLSession(configuration: c, delegate: Strict(), delegateQueue: nil)
    }

    /// Whether the key works. Costs nothing.
    public func check() async -> AIFailure? {
        let session = Self.session()
        defer { session.finishTasksAndInvalidate() }
        do {
            let (body, response) = try await session.data(for: provider.checkRequest(key: key, base: base))
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return status == 200 ? nil : .of(status: status, body: body)
        } catch { return Self.failure(error) }
    }

    /// Ends after `.finished` or `.failed`. Stopping the task that reads it also hangs up, and nothing more is written or billed.
    public func ask(_ ask: AIAsk) -> AsyncStream<AIEvent> {
        AsyncStream { out in
            let task = Task {
                let session = Self.session()
                defer { session.invalidateAndCancel(); out.finish() }
                do {
                    let (bytes, response) = try await session.bytes(for: provider.askRequest(ask, key: key, base: base))
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard status == 200 else {
                        var body = Data()
                        for try await b in bytes { body.append(b); if body.count >= 20_000 { break } }
                        out.yield(.failed(.of(status: status, body: body)))
                        return
                    }
                    var stream = EventStream()
                    for try await b in bytes {
                        guard let data = stream.take(b) else { continue }
                        for e in provider.events(data) {
                            out.yield(e)
                            switch e { case .finished, .failed: return; default: break }
                        }
                    }
                    for e in stream.flush().map(provider.events) ?? [] {
                        out.yield(e)
                        switch e { case .finished, .failed: return; default: break }
                    }
                    // Hung up before saying that it was done.
                    out.yield(.failed(.cut))
                } catch { if !Task.isCancelled { out.yield(.failed(Self.failure(error))) } }
            }
            out.onTermination = { _ in task.cancel() }
        }
    }

    private static func failure(_ error: any Error) -> AIFailure {
        switch (error as? URLError)?.code {
        case .timedOut, .networkConnectionLost: .silent
        default: .offline
        }
    }
}
