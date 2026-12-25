import Darwin
import Foundation

/// One running program at one moment. Identity is the pid together with its start, because pids are reused.
public struct Running: Sendable, Equatable, Identifiable {
    public struct ID: Hashable, Sendable {
        public var pid: pid_t
        public var start: Double
        public init(pid: pid_t, start: Double) { self.pid = pid; self.start = start }
    }
    public var id: ID
    public var parent: pid_t
    public var name: String
    public var path: String
    /// The app macOS holds responsible: a browser for its helpers, a terminal for what was typed in it.
    public var owner: pid_t
    /// Runs as this person. Others give away only what `ps` shows.
    public var isMine: Bool
    /// Seconds of processor time since it began.
    public var cpuTime: Double
    /// The figure Activity Monitor calls Memory.
    public var memory: Int64
    /// Joules since it began, where the processor counts them.
    public var energy: Double
    /// Whose account in `Ledger` it goes on.
    var coalition: Ledger.ID = 0
    public var pid: pid_t { id.pid }
    public var started: Date { Date(timeIntervalSince1970: id.start) }

    public init(id: ID, parent: pid_t = 1, name: String, path: String = "", owner: pid_t? = nil, isMine: Bool = true,
                cpuTime: Double = 0, memory: Int64 = 0, energy: Double = 0) {
        self.id = id; self.parent = parent; self.name = name; self.path = path; self.owner = owner ?? id.pid
        self.isMine = isMine; self.cpuTime = cpuTime; self.memory = memory; self.energy = energy
    }
}

/// Reads the list of processes. Keep one and ask it again: what never changes about a process is read once.
/// Not thread safe; one queue owns it.
final class ProcessTable {
    private struct Fixed { var path: String; var name: String; var owner: pid_t; var coalition: Ledger.ID }
    private var known: [Running.ID: Fixed] = [:]
    private var others: [pid_t: (cpu: Double, memory: Int64)] = [:]
    private let me = getuid()

    private static let responsible: (@convention(c) (pid_t) -> pid_t)? = {
        // Not in any public header, so the table lives without it if it ever goes away.
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(f, to: (@convention(c) (pid_t) -> pid_t).self)
    }()
    private static let ticks: Double = {
        var t = mach_timebase_info()
        mach_timebase_info(&t)
        return Double(t.numer) / Double(t.denom) / 1e9
    }()

    /// `withOthers` also runs `ps`, the only way to see how busy the system's own processes are without admin rights.
    /// `counting` picks the processes whose figures are wanted; asking for them is most of the cost.
    func read(withOthers: Bool, counting: (Ledger.ID) -> Bool = { _ in true }) -> [Running] {
        if withOthers { readOthers() }
        var seen: [Running.ID: Fixed] = [:]
        var result: [Running] = []
        for k in Self.all() {
            let pid = k.kp_proc.p_pid
            guard pid > 0, k.kp_proc.p_stat != SZOMB else { continue }
            let t = k.kp_proc.p_un.__p_starttime
            let id = Running.ID(pid: pid, start: Double(t.tv_sec) + Double(t.tv_usec) / 1e6)
            let mine = k.kp_eproc.e_ucred.cr_uid == me
            let fixed = known[id] ?? Self.fixed(pid, comm: k.kp_proc.p_comm)
            seen[id] = fixed
            var p = Running(id: id, parent: k.kp_eproc.e_ppid, name: fixed.name, path: fixed.path, owner: fixed.owner, isMine: mine)
            p.coalition = fixed.coalition
            if !counting(fixed.coalition) {
                result.append(p)
                continue
            }
            if mine {
                var r = rusage_info_v6()
                let ok = withUnsafeMutablePointer(to: &r) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) } }
                if ok == 0 {
                    p.cpuTime = Double(r.ri_user_time + r.ri_system_time) * Self.ticks
                    p.memory = Int64(clamping: r.ri_phys_footprint)
                    p.energy = Double(r.ri_energy_nj) / 1e9
                }
            } else if let o = others[pid] {
                p.cpuTime = o.cpu
                p.memory = o.memory
            }
            result.append(p)
        }
        known = seen
        return result
    }

    private static func all() -> [kinfo_proc] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL], size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else { return [] }
        let stride = MemoryLayout<kinfo_proc>.stride
        // A few more may start in between.
        var list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 32)
        size = list.count * stride
        guard sysctl(&mib, 3, &list, &size, nil, 0) == 0 else { return [] }
        return Array(list.prefix(size / stride))
    }

    private static func fixed(_ pid: pid_t, comm: (CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar)) -> Fixed {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        let path = n > 0 ? string(buffer) : ""
        let short = withUnsafeBytes(of: comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return Fixed(path: path, name: path.isEmpty ? short : (path as NSString).lastPathComponent,
                     owner: responsible.map { $0(pid) }.flatMap { $0 > 0 ? $0 : nil } ?? pid, coalition: Ledger.coalition(of: pid) ?? 0)
    }

    private func readOthers() {
        guard let text = Shell.run("/bin/ps", ["-Axo", "pid=,uid=,time=,rss="], limit: 3) else { return }
        others = Self.parse(text, except: me)
    }

    /// Lines such as `  612   88  321:07.54 180224`.
    static func parse(_ text: String, except me: uid_t) -> [pid_t: (cpu: Double, memory: Int64)] {
        var out: [pid_t: (cpu: Double, memory: Int64)] = [:]
        for line in text.split(separator: "\n") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true)
            guard f.count >= 4, let pid = pid_t(f[0]), let uid = uid_t(f[1]), uid != me, let kb = Int64(f[3]) else { continue }
            out[pid] = (seconds(f[2]), kb * 1024)
        }
        return out
    }
    /// `1-02:03:04.50`, `12:34.56` and everything between.
    static func seconds(_ s: Substring) -> Double {
        let halves = s.split(separator: "-")
        let days = halves.count == 2 ? Double(halves[0]) ?? 0 : 0
        return days * 86_400 + (halves.last ?? "").split(separator: ":").reduce(0) { $0 * 60 + (Double($1.replacing(",", with: ".")) ?? 0) }
    }

    static func string(_ b: [CChar]) -> String { String(decoding: b.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self) }

    /// Where a program of this person's was started, which for a developer's tools is the project.
    static func folder(of pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return path.isEmpty ? nil : path
    }

    /// The words it was started with. They can hold secrets: only match against them, never show them.
    static func words(of pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var raw = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &raw, &size, nil, 0) == 0, size > 4 else { return [] }
        let count = raw.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        var i = 4
        while i < size, raw[i] != 0 { i += 1 }
        while i < size, raw[i] == 0 { i += 1 }
        var out: [String] = []
        while out.count < min(count, 12), i < size {
            let end = raw[i..<size].firstIndex(of: 0) ?? size
            out.append(String(decoding: raw[i..<end], as: UTF8.self))
            i = end + 1
        }
        return out
    }
}

/// Runs one of the system's own tools and gives back what it printed. nil when it fails or takes too long.
/// Ends a tool that somebody no longer waits for.
final class Leash: @unchecked Sendable {
    private let lock = NSLock()
    private var tool: Foundation.Process?, isPulled = false

    func hold(_ p: Foundation.Process) { lock.withLock { tool = p; if isPulled { p.terminate() } } }
    func pull() { lock.withLock { isPulled = true; tool?.terminate() } }
}

enum Shell {
    static func run(_ tool: String, _ arguments: [String], limit: TimeInterval, leash: Leash? = nil) -> String? {
        let p = Foundation.Process(), out = Pipe()
        p.executableURL = URL(filePath: tool)
        p.arguments = arguments
        p.environment = ["LC_ALL": "C", "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }
        leash?.hold(p)
        let late = DispatchWorkItem { p.terminate() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + limit, execute: late)
        let data = (try? out.fileHandleForReading.readToEnd()) ?? Data()
        p.waitUntilExit()
        late.cancel()
        return p.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
    }
}
