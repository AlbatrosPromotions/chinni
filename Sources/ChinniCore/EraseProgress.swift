import Darwin
import Foundation

/// How far a clean-up or an erasing has come. Never runs ahead of the work: an item counts in full only once it is gone.
public struct EraseProgress: Sendable, Equatable {
    public let total: Int64
    public let count: Int
    public fileprivate(set) var finished = 0
    /// What is being moved or erased at the moment.
    public fileprivate(set) var name = ""
    fileprivate var before: Int64 = 0, size: Int64 = 0, current: Int64 = 0

    public var bytes: Int64 { min(total, before + min(size, current)) }
    public var isOver: Bool { finished >= count }
    public var done: Double {
        guard !isOver else { return 1 }
        // Things without a size still move it.
        return total > 0 ? Double(bytes) / Double(total) : Double(finished) / Double(max(1, count))
    }
}

/// Written by the work, read by the screen, and the way to ask for a stop. Moving to the Trash is counted by items, erasing by files as well.
public final class EraseMeter: @unchecked Sendable {
    private let lock = NSLock()
    private var state: EraseProgress
    private var isStopped = false
    private var guess: EraseGuess

    public init(_ items: [CleanItem], at now: TimeInterval) {
        state = EraseProgress(total: items.reduce(0) { $0 + max(0, $1.size) }, count: items.count)
        guess = EraseGuess(at: now)
    }
    public convenience init(_ removed: [Removed], at now: TimeInterval) { self.init(removed.map(\.item), at: now) }

    public var progress: EraseProgress { lock.withLock { state } }
    /// The item under way is finished first: half of a folder left in the Trash would look as if it could be put back. What was over already is not stopped.
    public func stop() { lock.withLock { if state.finished < state.count { isStopped = true } } }
    public var wasStopped: Bool { lock.withLock { isStopped } }

    /// Asked by the screen a few times a second. Nil while it would be a guess.
    public func secondsLeft(at now: TimeInterval) -> Int? { lock.withLock { guess.secondsLeft(done: state.done, at: now) } }

    public func begin(_ item: CleanItem) {
        lock.withLock { state.name = item.name; state.size = max(0, item.size); state.current = 0 }
    }
    func add(_ bytes: Int64) { lock.withLock { state.current += bytes } }
    /// What could not be moved or erased is over too, or the line would never reach its end.
    public func end() {
        lock.withLock { state.before += state.size; state.size = 0; state.current = 0; state.finished += 1 }
    }
}

/// Time left, told only when it means something. A thousand small files take longer than one large one of the same size,
/// so early or restless estimates are kept back.
struct EraseGuess: Sendable {
    /// Below these there is too little to judge by, or nothing worth telling.
    static let warmUp = 4.0, least = 0.08, window = 3.0
    private let began: TimeInterval
    /// When the end was expected, as seen over the last seconds.
    private var ends: [(at: TimeInterval, end: TimeInterval)] = []
    init(at now: TimeInterval) { began = now }

    mutating func secondsLeft(done: Double, at now: TimeInterval) -> Int? {
        let passed = now - began
        guard done > 0, done < 1 else { return nil }
        let end = began + passed / done
        ends.append((now, end))
        ends.removeAll { $0.at < now - Self.window }
        guard passed >= Self.warmUp, done >= Self.least, let first = ends.first, now - first.at >= Self.window * 0.6 else { return nil }
        let all = ends.map(\.end), left = end - now
        guard all.max()! - all.min()! <= max(3, left * 0.3) else { return nil }
        // In steps of five seconds: a number that changes with every glance promises more than is known.
        return max(5, Int((left / 5).rounded(.up)) * 5)
    }
}

/// `removefile` does what Finder's emptying does and tells of every file on the way.
enum Eraser {
    static func remove(_ url: URL, _ meter: EraseMeter?) throws {
        guard let meter else { return try FileManager.default.removeItem(at: url) }
        let state = removefile_state_alloc()
        defer { removefile_state_free(state) }
        let box = Box(meter), context = Unmanaged.passUnretained(box).toOpaque()
        let ask: removefile_callback_t = { _, path, context in
            guard let path, let context else { return Int32(REMOVEFILE_PROCEED) }
            var st = stat()
            // Another name of the file elsewhere keeps its space.
            let isFile = lstat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFREG && st.st_nlink == 1
            Unmanaged<Box>.fromOpaque(context).takeUnretainedValue().size = isFile ? Int64(st.st_blocks) * 512 : 0
            return Int32(REMOVEFILE_PROCEED)
        }
        let tell: removefile_callback_t = { _, _, context in
            guard let context else { return Int32(REMOVEFILE_PROCEED) }
            let box = Unmanaged<Box>.fromOpaque(context).takeUnretainedValue()
            if box.size > 0 { box.meter.add(box.size); box.size = 0 }
            return Int32(REMOVEFILE_PROCEED)
        }
        removefile_state_set(state, UInt32(REMOVEFILE_STATE_CONFIRM_CALLBACK), unsafeBitCast(ask, to: UnsafeRawPointer.self))
        removefile_state_set(state, UInt32(REMOVEFILE_STATE_CONFIRM_CONTEXT), context)
        removefile_state_set(state, UInt32(REMOVEFILE_STATE_STATUS_CALLBACK), unsafeBitCast(tell, to: UnsafeRawPointer.self))
        removefile_state_set(state, UInt32(REMOVEFILE_STATE_STATUS_CONTEXT), context)
        let result = withExtendedLifetime(box) { removefile(url.path, state, removefile_flags_t(REMOVEFILE_RECURSIVE)) }
        if result != 0 { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
    private final class Box { let meter: EraseMeter; var size: Int64 = 0; init(_ m: EraseMeter) { meter = m } }
}
