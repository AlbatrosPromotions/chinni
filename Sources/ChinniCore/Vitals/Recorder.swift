import Darwin
import Foundation
import IOKit
import Synchronization

/// Writes down what the Mac does, second by second and always, so that a person can go back to the moment it froze and see who did that.
/// Kept in memory only, for an hour. The kernel goes on counting while everything stands still, so the first look after a freeze covers all of it.
public final class Recorder: @unchecked Sendable {
    private let tape = Mutex(Tape())
    private let state = Mutex(State())
    private struct State { var isRunning = false, isResting = false }

    // Below is touched by the recording thread only.
    private let table = ProcessTable(), traffic = Traffic(), lines = Lines(), power = Sensors(), window = WindowServer()
    private lazy var ledger = Ledger()
    private let cores = Double(max(1, ProcessInfo.processInfo.activeProcessorCount))
    private var last: Reading?
    private var book: [Ledger.ID: Line] = [:], watched: Set<Ledger.ID> = [], big: Set<Ledger.ID> = [], everyoneAt = 0.0, sharedAt = 0.0
    private var strangers: Set<Ledger.ID>?, tools: [Ledger.ID: [String]] = [:], apartAt = 0.0
    private var people: [Ledger.ID: Tape.Who] = [:], nobody: Set<Ledger.ID> = []
    /// What the processes of this person had used by the last full look.
    private var inside: (at: Double, cpu: [Running.ID: Double]) = (0, [:])
    private var flowing = 0.0
    private var calmSince = 0.0

    public init() {}

    // MARK: Asking

    /// Seconds of the last while, oldest first. Where the Mac slept there are none.
    public func series(last seconds: Double) -> [Second] {
        let now = Clock.now
        return tape.withLock { t in
            let recent = t.tail(seconds, now: now)
            return zip(recent, t.tools(from: recent.startIndex)).map { f, tools in
                var s = Self.second(f, t.zero)
                s.tools = min(1, tools / cores)
                return s
            }
        }
    }

    /// What went on at that time and who was behind it.
    public func moment(at time: Date) -> Moment? {
        tape.withLock { t in t.nearest(to: time.timeIntervalSince1970 - t.zero).map { Self.moment(t, $0) } }
    }

    /// The same for a second that `series` gave.
    public func moment(of s: Second) -> Moment? { moment(at: s.at.addingTimeInterval(-min(s.span, 1) / 2)) }

    /// When the Mac did not answer, newest first.
    public func freezes(last seconds: Double) -> [Freeze] {
        let now = Clock.now
        return tape.withLock { t in
            let recent = t.tail(seconds, now: now)
            return recent.indices.reversed().filter { recent[$0].isFrozen }.map { i in
                // It began somewhere in the second before the look that did not come, so half of that second is the best guess.
                let m = Self.moment(t, i), length = Double(recent[i].span) - 0.5
                return Freeze(began: m.second.at.addingTimeInterval(-length), length: length, moment: m)
            }
        }
    }

    private static func second(_ f: Tape.Frame, _ zero: Double) -> Second {
        var s = Second()
        s.at = Date(timeIntervalSince1970: f.at + zero)
        s.span = Double(f.span)
        s.load = Double(f.load); s.memory = Int64(f.memory)
        s.read = Double(f.read); s.written = Double(f.written); s.down = Double(f.down); s.up = Double(f.up); s.swapped = Double(f.swapped)
        s.watts = f.watts >= 0 ? Double(f.watts) : nil
        s.isFrozen = f.isFrozen
        return s
    }
    private static func moment(_ t: Tape, _ i: Int) -> Moment {
        Moment(second: second(t.frames[i], t.zero), strain: Tape.strain(t.frames[i]), programs: t.programs(at: i))
    }

    // MARK: Recording

    public func start() {
        guard state.withLock({ s in defer { s.isRunning = true }; return !s.isRunning }) else { return }
        // A normal low priority would leave this without a turn at the very moment it is needed. The work itself is a few thousandths of a second.
        let t = Thread { [self] in run() }
        t.name = "uz.chinni.recorder"
        t.qualityOfService = .userInteractive
        t.start()
    }
    public func stop() { state.withLock { $0.isRunning = false } }

    /// The screen is dark: nobody can feel a freeze, so a look now and then is enough.
    public func rest(_ on: Bool) { state.withLock { $0.isResting = on } }

    private func run() {
        // macOS slows down programs that show no window, and a slowed clock would look like a frozen Mac.
        let claim = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Cubeam")
        defer { ProcessInfo.processInfo.endActivity(claim) }
        var next = Clock.awake
        while true {
            let s = state.withLock { $0 }
            guard s.isRunning else { break }
            let pace = s.isResting ? 10.0 : 1.0
            autoreleasepool { tick(pace: pace) }
            next = max(next + pace, Clock.awake + 0.2)
            Clock.wait(until: next)
        }
        traffic.stop()
        last = nil
    }

    /// The figures that only grow, at one moment.
    private struct Reading {
        var at = Clock.now, awake = Clock.awake
        var ticks: (busy: Double, all: Double) = (0, 0)
        var disk: (read: Double, written: Double) = (0, 0), net: (down: Double, up: Double) = (0, 0)
        var swapped = 0.0, pace = 1.0
    }

    private func tick(pace: Double) {
        // Everything a person sees goes through the window server. While it does not answer, this waits as well, and the wait is part of the freeze.
        window.ask()
        var r = Reading()
        r.pace = pace
        r.ticks = Self.ticks()
        let m = Self.pages()
        r.swapped = m.swapped
        r.disk = lines.disk()
        r.net = lines.net()
        defer { last = r }
        guard let last else { _ = look(awake: r.awake, span: 1, busy: 0, disk: 0, isAll: true); return }

        // Asking the power controller costs as much as half of all this, so it is asked every other second.
        if !wattsAreFresh { watts = Float(power.watts() ?? -1) }
        wattsAreFresh.toggle()
        let awake = max(0.001, r.awake - last.awake), slept = (r.at - last.at) - awake
        var f = Tape.Frame(at: r.at, span: Float(awake), load: 0, memory: Float(m.used), read: 0, written: 0, down: 0, up: 0, swapped: 0, watts: watts)
        // The counters wrap round or start over when a disk or a link goes away.
        func rate(_ now: Double, _ before: Double) -> Float { Float(max(0, now - before) / awake) }
        let all = r.ticks.all - last.ticks.all
        f.load = all > 0 ? Float(min(1, max(0, r.ticks.busy - last.ticks.busy) / all)) : 0
        f.read = rate(r.disk.read, last.disk.read); f.written = rate(r.disk.written, last.disk.written)
        f.down = rate(r.net.down, last.net.down); f.up = rate(r.net.up, last.net.up)
        f.swapped = rate(r.swapped, last.swapped)
        // Right after sleep everything is slow and nobody wonders.
        if slept > 1 { calmSince = r.awake + 10 }
        f.isShort = Kernel.isShort
        f.isFrozen = pace == 1 && last.pace == 1 && slept <= 1 && r.awake > calmSince && awake > 1 + Self.patience

        flowing = Double(f.down + f.up)
        if flowing > 200_000 { traffic.start(); quietNet = 0 } else { quietNet += 1; if quietNet == 20 { traffic.stop() } }
        let isBusy = f.load > 0.25 || f.read + f.written > 20_000_000 || f.swapped > 20_000_000 || flowing > 200_000 || f.isFrozen
        if isBusy || r.awake - sharedAt > 4.5 {
            // The first look after some calm seconds covers all of them.
            let since = calm.reduce((span: awake, cpu: Double(f.load) * awake, disk: Double(f.read + f.written) * awake)) { ($0.span + $1.span, $0.cpu + $1.cpu, $0.disk + $1.disk) }
            f.shares = look(awake: r.awake, span: since.span, busy: since.cpu / since.span * cores, disk: since.disk / since.span, isAll: f.isFrozen || !calm.isEmpty)
            sharedAt = r.awake
            calm = []
        } else { calm.append((awake, Double(f.load) * awake, Double(f.read + f.written) * awake)) }
        let zero = Date.now.timeIntervalSince1970 - Clock.now
        tape.withLock { t in
            // Somebody has set the clock. Its own small corrections would only make the past tremble.
            if abs(zero - t.zero) > 0.5 { t.zero = zero }
            t.add(f)
        }
    }
    private var quietNet = 20, watts: Float = -1, wattsAreFresh = false
    /// Seconds in which nobody was asked.
    private var calm: [(span: Double, cpu: Double, disk: Double)] = []
    /// People begin to notice at about half a second.
    static let patience = 0.5

    /// One account as it stood when it was last read.
    private struct Line { var account: Account, at: Double, isAlive: Bool }

    /// Who has used what since the last look. `busy` cores and `disk` bytes a second are what the whole Mac did meanwhile.
    ///
    /// Reading all five hundred accounts every second would cost more than everything else here together. So everyone is asked once in five seconds,
    /// and in between only those who were doing something then. If these do not explain what the Mac did, somebody has just woken up, and everyone is asked at once.
    private func look(awake: Double, span: Double, busy: Double, disk: Double, isAll: Bool) -> [Tape.Share]? {
        guard let ledger else { return nil }
        let isFirst = book.isEmpty
        var used: [Ledger.ID: Account] = [:]
        func read(_ id: Ledger.ID, isAlive: Bool, over fixed: Double? = nil) {
            guard let now = ledger.account(id) else { book[id] = nil; return }
            let old = book[id]
            book[id] = Line(account: now, at: awake, isAlive: isAlive)
            if isFirst { return }
            let b = old?.account ?? Account(), time = max(0.001, fixed ?? old.map { awake - $0.at } ?? span)
            used[id] = Account(cpu: max(0, now.cpu - b.cpu) / time, read: max(0, now.read - b.read) / time, written: max(0, now.written - b.written) / time, memory: now.memory)
        }
        for id in watched { read(id, isAlive: true) }
        // What is still without a name.
        let cpuLeft = max(0, busy - used.values.reduce(0) { $0 + $1.cpu }), diskLeft = max(0, disk - used.values.reduce(0) { $0 + $1.read + $1.written })
        let isSurprise = cpuLeft > 0.3 + busy * 0.15 || diskLeft > 10_000_000 + disk * 0.3
        if isAll || isSurprise || awake - everyoneAt > 4.5 {
            everyoneAt = awake
            let known = Set(used.keys), all = ledger.all()
            for c in all where !known.contains(c.id) {
                // A service that has ended may be started again on the same account, with all it had used before. So its line is kept,
                // and the look right after its end takes in what it did last.
                if let old = book[c.id], !c.isAlive, !old.isAlive { continue }
                // Whoever explains a surprise did it just now, not evenly since the last time everyone was asked.
                read(c.id, isAlive: c.isAlive, over: isSurprise && !isAll ? span : nil)
            }
            if isSurprise, !isAll {
                let fresh = used.keys.filter { !known.contains($0) }, cpu = fresh.reduce(0) { $0 + used[$1]!.cpu }, moved = fresh.reduce(0) { $0 + used[$1]!.read + used[$1]!.written }
                for id in fresh {
                    if cpu > cpuLeft { used[id]!.cpu *= cpuLeft / cpu }
                    if moved > diskLeft { used[id]!.read *= diskLeft / moved; used[id]!.written *= diskLeft / moved }
                }
            }
            let there = Set(all.map(\.id)), alive = Set(all.lazy.filter(\.isAlive).map(\.id))
            for id in book.keys where !there.contains(id) { book[id] = nil }
            watched = alive.filter { used[$0].map { $0.cpu > 0.01 || $0.read + $0.written > 50_000 } ?? false }
            // One that ended between the list and its reading has no line any more.
            big = alive.filter { (book[$0]?.account.memory ?? 0) > 80_000_000 }
            if alive.contains(where: { people[$0] == nil && !nobody.contains($0) }) { strangers = alive }
        }

        // An app that runs many tools, such as a terminal, is taken apart when it works hard.
        let hard = Set(used.lazy.filter { $0.value.cpu > 0.4 }.map(\.key)), isDue = awake - inside.at > 10
        if strangers != nil || isDue || (awake - apartAt > 1.8 && busy > cores * 0.5 && !hard.isEmpty) {
            apartAt = awake
            let all = table.read(withOthers: false) { isDue || hard.contains($0) }
            if let alive = strangers { meet(all, alive); strangers = nil }
            tools = takeApart(all, hard, isDue: isDue, awake: awake)
        }
        if isFirst { return nil }
        // Memory moves slowly: what the big ones held a few seconds ago will do.
        for id in big where used[id] == nil { used[id] = book[id].map { Account(memory: $0.account.memory) } }

        var net: [Ledger.ID: Double] = [:]
        if traffic.isOn {
            let (moved, time) = traffic.take(), total = moved.values.reduce(0, +) / time
            // Both count the same bytes at slightly different moments. What nobody owns up to stays without a name.
            let scale = total > flowing ? flowing / total : 1
            for (pid, bytes) in moved { if let c = Ledger.coalition(of: pid) { net[c, default: 0] += bytes / time * scale } }
        }

        var sums: [String: (who: Tape.Who, share: Tape.Share)] = [:]
        for id in Set(used.keys).union(net.keys) {
            guard let who = people[id] else { continue }
            var s = sums[who.key] ?? (who, Tape.Share(who: 0))
            if let u = used[id] { s.share.cpu += Float(u.cpu); s.share.disk += Float(u.read + u.written); s.share.memory += Float(u.memory) }
            s.share.network += Float(net[id] ?? 0)
            if s.share.inside.count < 2 { s.share.inside += tools[id] ?? [] }
            sums[who.key] = s
        }
        let worth = Self.worth(sums.map { ($0.key, $0.value.share) })
        return tape.withLock { t in
            worth.map { key in
                var s = sums[key]!.share
                s.who = t.number(of: sums[key]!.who)
                return s
            }
        }
    }

    /// Only those who could be the answer to a question are written down.
    static func worth(_ all: [(key: String, share: Tape.Share)]) -> Set<String> {
        var out: Set<String> = []
        func pick(_ n: Int, _ least: Float, _ value: (Tape.Share) -> Float) {
            out.formUnion(all.filter { value($0.share) >= least }.sorted { value($0.share) > value($1.share) }.prefix(n).map(\.key))
        }
        pick(6, 0.02, \.cpu)
        pick(6, 100_000_000, \.memory)
        pick(4, 200_000, \.disk)
        pick(4, 10_000, \.network)
        return out
    }

    /// Gives the accounts the names people know them by.
    private func meet(_ all: [Running], _ alive: Set<Ledger.ID>) {
        let groups = Dictionary(grouping: all.filter { $0.coalition > 0 }, by: \.coalition), byPid = Dictionary(all.map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
        people = people.filter { book[$0.key] != nil }
        // Ended before it could be asked for its name.
        nobody = alive.filter { people[$0] == nil && groups[$0] == nil }
        for (id, list) in groups where people[id] == nil { people[id] = Self.who(list, byPid) }
    }

    static func who(_ list: [Running], _ byPid: [pid_t: Running]) -> Tape.Who? {
        // The heart of macOS keeps its account together with the very first process.
        if let first = list.first(where: { $0.pid == 1 }) { return Tape.Who(key: "system:kernel_task", name: "kernel_task", bundle: "", head: first.id, isSystem: true, tool: nil) }
        // The app that answers for the others, else whoever was there first. Claude opens Claude Code, which is packed as an app too: the older one opened the other.
        guard let first = list.filter({ $0.owner == $0.pid && !Program.bundle(of: $0.path).isEmpty }).min(by: { $0.id.start < $1.id.start }) ?? list.min(by: { $0.id.start < $1.id.start }) else { return nil }
        let head = byPid[first.owner] ?? first, bundle = Program.bundle(of: head.path), name = Program.name(head), isSystem = Program.isSystem(head)
        if isSimulated(head) { return Tape.Who(key: "simulator", name: "Simulator", bundle: "", head: head.id, isSystem: true, tool: nil) }
        let tool = Tool.of(name: head.name, path: head.path, words: ProcessTable.words(of: head.pid))
        return Tape.Who(key: tool == .claude ? "claude" : !bundle.isEmpty ? bundle : isSystem ? "system:" + name : "\(name) \(head.pid)", name: name, bundle: bundle, head: head.id, isSystem: isSystem,
                        tool: !bundle.isEmpty && tool != .claude || tool == .other || tool == .shell ? nil : tool, isOfXcode: Program.isOfXcode(head))
    }

    /// A telephone that runs inside this Mac, with a whole system of its own.
    private static func isSimulated(_ p: Running) -> Bool { p.path.contains("/CoreSimulator") || p.path.contains(".simruntime/") }

    /// Which tools inside the busy ones do the work.
    private func takeApart(_ all: [Running], _ hard: Set<Ledger.ID>, isDue: Bool, awake: Double) -> [Ledger.ID: [String]] {
        var out: [Ledger.ID: [String: Double]] = [:]
        let since = Date.now.timeIntervalSince1970 - (awake - inside.at)
        for p in all where p.isMine && hard.contains(p.coalition) {
            // One that is younger than the last look began from nothing.
            guard let old = inside.cpu[p.id] ?? (p.id.start > since ? 0 : nil), p.cpuTime - old > 0.05, let who = people[p.coalition] else { continue }
            // Parts of the app itself and of the system say nothing to anybody.
            if p.id == who.head || Program.isSystem(p) || Self.isSimulated(p) || (!who.bundle.isEmpty && p.path.hasPrefix(who.bundle)) { continue }
            let tool = Tool.of(name: p.name, path: p.path, words: ProcessTable.words(of: p.pid))
            if tool == .shell || tool == who.tool { continue }
            out[p.coalition, default: [:]][tool == .other ? Program.name(p) : tool.title, default: 0] += p.cpuTime - old
        }
        let mine = all.filter { $0.isMine && (isDue || hard.contains($0.coalition)) }
        if isDue { inside = (awake, Dictionary(mine.map { ($0.id, $0.cpuTime) }, uniquingKeysWith: { $1 })) } else { for p in mine { inside.cpu[p.id] = p.cpuTime } }
        return out.mapValues { $0.sorted { $0.value > $1.value }.prefix(2).map(\.key) }
    }

    // MARK: The whole Mac

    private static func ticks() -> (busy: Double, all: Double) {
        var l = host_cpu_load_info(), n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard withUnsafeMutablePointer(to: &l, { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n) } }) == KERN_SUCCESS else { return (0, 0) }
        let busy = Double(l.cpu_ticks.0) + Double(l.cpu_ticks.1) + Double(l.cpu_ticks.3)
        return (busy, busy + Double(l.cpu_ticks.2))
    }

    private static func pages() -> (used: Double, swapped: Double) {
        var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard withUnsafeMutablePointer(to: &s, { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(host, HOST_VM_INFO64, $0, &n) } }) == KERN_SUCCESS else { return (0, 0) }
        let page = Double(getpagesize())
        // The same sum as `Kernel.memory`.
        let used = max(0, Double(s.internal_page_count) - Double(s.purgeable_count)) + Double(s.wire_count) + Double(s.compressor_page_count)
        return (used * page, (Double(s.swapins) + Double(s.swapouts)) * page)
    }
}

/// Two clocks: one stands still while the Mac sleeps, the other does not.
enum Clock {
    private static let ticks: Double = {
        var t = mach_timebase_info()
        mach_timebase_info(&t)
        return Double(t.numer) / Double(t.denom) / 1e9
    }()
    static var now: Double { Double(mach_continuous_time()) * ticks }
    static var awake: Double { Double(mach_absolute_time()) * ticks }
    static func wait(until t: Double) { mach_wait_until(UInt64(max(0, t) / ticks)) }
}

/// Asks the window server the smallest thing there is. It answers in a hundredth of a millisecond, unless the screen stands still.
private final class WindowServer {
    private let connection: (@convention(c) () -> Int32)?, space: (@convention(c) (Int32) -> UInt64)?
    init() {
        let lib = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        connection = lib.flatMap { dlsym($0, "SLSMainConnectionID") }.map { unsafeBitCast($0, to: (@convention(c) () -> Int32).self) }
        space = lib.flatMap { dlsym($0, "SLSGetActiveSpace") }.map { unsafeBitCast($0, to: (@convention(c) (Int32) -> UInt64).self) }
    }
    func ask() { if let connection, let space { _ = space(connection()) } }
}

/// What has passed through the disks and the network since the Mac started.
private final class Lines {
    private var drives: [io_object_t] = [], drivesAt = -Double.infinity
    private var links: Set<UInt32> = [], linksAt = -Double.infinity
    deinit { drives.forEach { IOObjectRelease($0) } }

    func disk() -> (read: Double, written: Double) {
        // Disks come and go, but not every second.
        if Clock.awake - drivesAt > 30 {
            drivesAt = Clock.awake
            drives.forEach { IOObjectRelease($0) }
            drives = []
            var it: io_iterator_t = 0
            if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &it) == KERN_SUCCESS {
                while case let d = IOIteratorNext(it), d != 0 { drives.append(d) }
                IOObjectRelease(it)
            }
        }
        var out = (read: 0.0, written: 0.0)
        for d in drives {
            guard let s = IORegistryEntryCreateCFProperty(d, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSDictionary else { continue }
            out.read += (s["Bytes (Read)"] as? NSNumber)?.doubleValue ?? 0
            out.written += (s["Bytes (Write)"] as? NSNumber)?.doubleValue ?? 0
        }
        return out
    }

    func net() -> (down: Double, up: Double) {
        if Clock.awake - linksAt > 60 {
            linksAt = Clock.awake
            links = Set(NetworkMeter.links().map { if_nametoindex($0) }.filter { $0 > 0 })
        }
        return NetworkMeter.passed(through: links)
    }
}
