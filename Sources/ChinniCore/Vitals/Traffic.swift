import Foundation

/// How much each process sends and receives, by macOS's own count. Asking costs a few milliseconds, so it is done only while something is moving.
/// Not in any public header: looked up at run time, and simply absent where a later macOS lacks it.
final class Traffic {
    private typealias Object = OpaquePointer
    private typealias Create = @convention(c) (CFAllocator?, DispatchQueue, @escaping @convention(block) (Object, UnsafeRawPointer?) -> Void) -> Object?
    private typealias Add = @convention(c) (Object, UInt64, UInt32) -> Int32
    private typealias SetWord = @convention(c) (Object, @escaping @convention(block) (CFDictionary) -> Void) -> Void
    private typealias SetEnd = @convention(c) (Object, @escaping @convention(block) () -> Void) -> Void
    private typealias Ask = @convention(c) (Object, @escaping @convention(block) () -> Void) -> Void
    private typealias End = @convention(c) (Object) -> Void

    private struct Calls { let create: Create, tcp: Add, udp: Add, onCounts: SetWord, onWords: SetWord, onEnd: SetEnd, describe: End, ask: Ask, destroy: End }
    private static let calls: Calls? = {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/NetworkStatistics.framework/NetworkStatistics", RTLD_LAZY) else { return nil }
        func find<T>(_ name: String, _ type: T.Type) -> T? { dlsym(lib, name).map { unsafeBitCast($0, to: type) } }
        guard let create = find("NStatManagerCreate", Create.self), let tcp = find("NStatManagerAddAllTCPWithFilter", Add.self), let udp = find("NStatManagerAddAllUDPWithFilter", Add.self),
              let onCounts = find("NStatSourceSetCountsBlock", SetWord.self), let onWords = find("NStatSourceSetDescriptionBlock", SetWord.self),
              let onEnd = find("NStatSourceSetRemovedBlock", SetEnd.self), let describe = find("NStatSourceQueryDescription", End.self),
              let ask = find("NStatManagerQueryAllSources", Ask.self), let destroy = find("NStatManagerDestroy", End.self) else { return nil }
        return Calls(create: create, tcp: tcp, udp: udp, onCounts: onCounts, onWords: onWords, onEnd: onEnd, describe: describe, ask: ask, destroy: destroy)
    }()

    /// Everything here is touched on this queue only.
    private let queue = DispatchQueue(label: "uz.chinni.traffic", qos: .utility)
    private var manager: Object?
    private var flows: [Object: (pid: pid_t, bytes: Double?)] = [:]
    /// Bytes of each process since the last answer.
    private var moved: [pid_t: Double] = [:]
    private var isAsking = false, startedAt = 0.0, takenAt = 0.0

    var isOn: Bool { queue.sync { manager != nil } }

    func start() {
        guard let calls = Self.calls else { return }
        queue.async { [self] in
            guard manager == nil else { return }
            startedAt = Clock.awake
            takenAt = startedAt
            manager = calls.create(nil, queue) { [weak self] flow, _ in
                calls.onCounts(flow) { [weak self] in self?.note(flow, $0 as NSDictionary) }
                calls.onWords(flow) { [weak self] in self?.meet(flow, $0 as NSDictionary) }
                calls.onEnd(flow) { [weak self] in self?.flows[flow] = nil }
                // Whose it is, asked once.
                calls.describe(flow)
            }
            guard let manager else { return }
            _ = calls.tcp(manager, 0, 0)
            _ = calls.udp(manager, 0, 0)
            ask()
        }
    }

    func stop() {
        queue.async { [self] in
            if let manager { Self.calls?.destroy(manager) }
            manager = nil; flows = [:]; moved = [:]; isAsking = false
        }
    }

    private func meet(_ flow: Object, _ d: NSDictionary) {
        func pid(_ key: String) -> pid_t { (d[key] as? NSNumber)?.int32Value ?? 0 }
        // A service that fetches for an app names that app as well.
        let owner = pid("epid") > 0 ? pid("epid") : pid("processID")
        flows[flow, default: (0, nil)].pid = owner
    }

    private func note(_ flow: Object, _ d: NSDictionary) {
        func number(_ key: String) -> Double { (d[key] as? NSNumber)?.doubleValue ?? 0 }
        // Only what went over the air or a cable; programs also talk to each other inside the Mac.
        let bytes = number("rxWiFiBytes") + number("txWiFiBytes") + number("rxWiredBytes") + number("txWiredBytes") + number("rxCellularBytes") + number("txCellularBytes")
        let old = flows[flow] ?? (0, nil)
        // What had passed before anyone looked is not news, except for a connection that has only just been made.
        if let before = old.bytes ?? (Clock.awake - startedAt > 3 ? 0 : nil), bytes > before, old.pid > 0 { moved[old.pid, default: 0] += bytes - before }
        flows[flow] = (old.pid, bytes)
    }

    private func ask() {
        guard let calls = Self.calls, let manager, !isAsking else { return }
        isAsking = true
        calls.ask(manager) { [weak self] in self?.isAsking = false }
    }

    /// Bytes by process since the last time and how many seconds that was. Asks anew for the next time.
    func take() -> (bytes: [pid_t: Double], seconds: Double) {
        queue.sync {
            let now = Clock.awake
            defer { moved = [:]; takenAt = now; ask() }
            return (moved, max(0.5, now - takenAt))
        }
    }
}
