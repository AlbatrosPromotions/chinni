import Foundation

/// The address this Mac has on the internet. Only somebody outside can tell it, so it is asked for only while the person looks at the internet page.
public enum OutsideAddress {
    /// Free, open source, and says that it keeps no record of who asked. It hears nothing but the question itself: not even which app is asking.
    public static let service = URL(string: "https://api.ipify.org")!

    public static func ask() async -> String? {
        let how = URLSessionConfiguration.ephemeral
        how.timeoutIntervalForRequest = 8
        how.httpCookieAcceptPolicy = .never
        how.httpShouldSetCookies = false
        how.urlCache = nil
        how.httpAdditionalHeaders = ["User-Agent": "address", "Accept-Language": "en"]
        let session = URLSession(configuration: how)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, answer) = try? await session.data(from: service), (answer as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return read(String(decoding: data.prefix(64), as: UTF8.self))
    }

    /// Whatever answers, only an address is ever shown.
    static func read(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var four = in_addr(), six = in6_addr()
        return inet_pton(AF_INET, t, &four) == 1 || inet_pton(AF_INET6, t, &six) == 1 ? t : nil
    }
}
