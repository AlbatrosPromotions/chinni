import Darwin
import Foundation

/// What an app or a service has used since it began.
struct Account: Equatable {
    /// Seconds of processor time.
    var cpu = 0.0
    /// Bytes really read from and written to the disk.
    var read = 0.0, written = 0.0
    var memory: Int64 = 0
}

/// The accounts macOS itself keeps: every app together with all its helpers, and every service of the system, is one "coalition".
/// Unlike a list of processes they can be read for the system's own services without admin rights, and they still hold what helpers used that have ended since.
/// None of it is in a public header, so it is looked up at run time and checked before it is believed.
final class Ledger {
    typealias ID = UInt64
    private struct Entry { var id: UInt64 = 0, kind: UInt32 = 0, tasks: UInt32 = 0 }
    private typealias List = @convention(c) (Int32, Int32, UnsafeMutableRawPointer?, Int32) -> Int32
    private typealias Usage = @convention(c) (UInt64, UnsafeMutableRawPointer, Int) -> Int32
    private let list: List, usage: Usage
    private var entries = [Entry](repeating: Entry(), count: 2048)
    private var words = [UInt64](repeating: 0, count: 64)
    /// Older versions of macOS leave memory out.
    private(set) var knowsMemory = false

    private static let ticks: Double = {
        var t = mach_timebase_info()
        mach_timebase_info(&t)
        return Double(t.numer) / Double(t.denom) / 1e9
    }()

    init?() {
        func find<T>(_ name: String, _ type: T.Type) -> T? { dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) } }
        guard let list = find("proc_listcoalitions", List.self), let usage = find("coalition_info_resource_usage", Usage.self) else { return nil }
        self.list = list
        self.usage = usage
        // In the middle of the page macOS says how many kinds of priority it knows. Another number there means another layout.
        guard let mine = Self.coalition(of: getpid()), let account = account(mine), words[23] == 7 else { return nil }
        var r = rusage_info_v6()
        let ok = withUnsafeMutablePointer(to: &r) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0) } }
        knowsMemory = ok == 0 && account.memory >= Int64(r.ri_phys_footprint) / 2 && account.memory < 1 << 42
    }

    /// Everyone there is. `isAlive` is false when nothing of it runs any more.
    func all() -> [(id: ID, isAlive: Bool)] {
        let each = MemoryLayout<Entry>.stride
        while true {
            // 2: only one kind. 0: the kind that keeps accounts.
            let n = Int(entries.withUnsafeMutableBytes { list(2, 0, $0.baseAddress, Int32($0.count)) }) / each
            if n >= entries.count { entries = Array(repeating: Entry(), count: entries.count * 2); continue }
            return entries.prefix(max(0, n)).map { ($0.id, $0.tasks > 0) }
        }
    }

    func account(_ id: ID) -> Account? {
        let ok = words.withUnsafeMutableBytes { b in
            b.initializeMemory(as: UInt8.self, repeating: 0)
            return usage(id, b.baseAddress!, b.count)
        }
        guard ok == 0 else { return nil }
        return Account(cpu: Double(words[3]) * Self.ticks, read: Double(words[6]), written: Double(words[7]), memory: Int64(clamping: words[40]))
    }

    static func coalition(of pid: pid_t) -> ID? {
        var ids = [UInt64](repeating: 0, count: 5)
        // 20 is PROC_PIDCOALITIONINFO.
        return proc_pidinfo(pid, 20, 0, &ids, 40) > 0 && ids[0] > 0 ? ids[0] : nil
    }
}
