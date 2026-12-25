import Foundation

/// How many threads read folders at once in the whole app. Measured on an M1 Pro: four are the quickest,
/// eight take twice as long and three times the processor time, because they wait for each other inside the file system.
enum Readers {
    static let most = 4
    private static let seats = DispatchSemaphore(value: most)

    /// For the thread that has work to do anyway.
    static func sit() { seats.wait() }
    static func leave() { seats.signal() }
    /// Runs `work` on a thread of its own, but only if a seat is free. Plain threads: blocking a Swift task on a dispatch queue can starve both pools.
    static func help(_ quality: QualityOfService, _ group: DispatchGroup, _ work: @escaping @Sendable () -> Void) -> Bool {
        guard seats.wait(timeout: .now()) == .success else { return false }
        group.enter()
        let thread = Thread { work(); seats.signal(); group.leave() }
        thread.qualityOfService = quality
        thread.start()
        return true
    }
}
