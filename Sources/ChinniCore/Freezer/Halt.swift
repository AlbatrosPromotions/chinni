import Foundation
import Synchronization

/// Lets the person stop long work, and carries the reason why it stopped through Apple's archive library, which knows only "I/O error".
public final class Halt: Sendable {
    private let reason = Mutex<FreezeError?>(nil)
    public init() {}
    public func stop() { set(.stopped) }
    public var isStopped: Bool { error != nil }
    func set(_ e: FreezeError) { reason.withLock { $0 = $0 ?? e } }
    var error: FreezeError? { reason.withLock { $0 } }
    func check() throws { if let e = error { throw e } }
}
