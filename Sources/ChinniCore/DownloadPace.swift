import Foundation

/// How a download is going: how much has come, how fast, and how long it will still take.
/// Times are handed in, so that it can be tried without waiting. Any clock that only goes forward will do.
public struct DownloadPace: Sendable {
    public private(set) var received: Int64 = 0
    /// Nil until somebody says how much there is.
    public private(set) var total: Int64?
    private let began: TimeInterval
    private var lastCame: TimeInterval
    /// What had come by which moment, for the last few seconds.
    private var marks: [(at: TimeInterval, bytes: Int64)]

    /// The speed is that of these last seconds: long enough not to jump about, short enough to follow a change.
    static let window = 3.0
    /// Before this much time a speed would be a guess.
    static let warmUp = 0.8
    /// Silence of this length is worth saying aloud. Not longer than the window, or there would be neither a speed nor a word about it.
    static let silence = window

    public init(total: Int64? = nil, at now: TimeInterval) {
        self.total = total.flatMap { $0 > 0 ? $0 : nil }
        began = now
        lastCame = now
        marks = [(now, 0)]
    }

    /// The server's own word is better than what the list of versions promised.
    public mutating func expect(_ bytes: Int64) { if bytes > 0 { total = bytes } }

    public mutating func add(_ bytes: Int64, at now: TimeInterval) {
        guard bytes > 0 else { return }
        received += bytes
        lastCame = now
        // Data comes in thousands of small pieces; ten marks a second are plenty.
        if let last = marks.last, marks.count > 1, now - last.at < 0.1 { marks[marks.count - 1].bytes = received } else { marks.append((now, received)) }
        while marks.count > 2, marks[1].at <= now - Self.window { marks.removeFirst() }
    }

    /// Between 0 and 1. More than was promised means the promise was wrong, so then nothing is said.
    public var done: Double? {
        guard let total, received <= total else { return nil }
        return Double(received) / Double(total)
    }

    public func isSilent(at now: TimeInterval) -> Bool { now - lastCame >= Self.silence && done != 1 }

    /// Bytes a second.
    public func speed(at now: TimeInterval) -> Double? {
        guard now - began >= Self.warmUp, received > 0, !isSilent(at: now) else { return nil }
        let first = marks.last { $0.at <= now - Self.window } ?? marks[0]
        guard now > first.at, received > first.bytes else { return nil }
        return Double(received - first.bytes) / (now - first.at)
    }

    /// Whole seconds, never zero while something is still to come.
    public func secondsLeft(at now: TimeInterval) -> Int? {
        guard done != nil, let total, received < total, let speed = speed(at: now) else { return nil }
        let left = (Double(total - received) / speed).rounded(.up)
        return left < 86_400 ? max(1, Int(left)) : nil
    }
}
