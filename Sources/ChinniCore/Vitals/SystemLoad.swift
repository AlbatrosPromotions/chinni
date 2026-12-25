import Darwin
import Foundation
import IOKit.ps

/// How hard the processor works, as shares of all cores together.
public struct ProcessorLoad: Sendable, Equatable {
    public var user = 0.0, system = 0.0
    /// Each core on its own, 0 to 1.
    public var cores: [Double] = []
    public var total: Double { min(1, user + system) }
    public init(user: Double = 0, system: Double = 0, cores: [Double] = []) { self.user = user; self.system = system; self.cores = cores }
}

public struct MemoryState: Sendable, Equatable {
    public enum Pressure: Int, Sendable, Comparable {
        case calm = 1, tight = 2, critical = 4
        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }
    public var total: Int64 = 0
    /// Programs' own memory, the system's, what is squeezed, and files kept at hand that can go at any moment.
    public var apps: Int64 = 0, wired: Int64 = 0, compressed: Int64 = 0, cached: Int64 = 0
    public var swap: Int64 = 0
    public var pressure = Pressure.calm
    public var used: Int64 { apps + wired + compressed }
    /// How it feels, in one word for the whole panel. Pressure alone comes and goes; together with much memory already on the disk it is felt.
    public var strain: Pressure {
        if pressure == .critical { return .critical }
        return (pressure == .tight && swap > total / 8) || (total > 0 && swap > total / 2) ? .tight : .calm
    }
    public var free: Int64 { max(0, total - used - cached) }
    public init(total: Int64 = 0, apps: Int64 = 0, wired: Int64 = 0, compressed: Int64 = 0, cached: Int64 = 0, swap: Int64 = 0, pressure: Pressure = .calm) {
        self.total = total; self.apps = apps; self.wired = wired; self.compressed = compressed; self.cached = cached; self.swap = swap; self.pressure = pressure
    }
}

enum Kernel {
    static func number<T: FixedWidthInteger>(_ name: String, _ type: T.Type = T.self) -> T? {
        var v = T.zero, size = MemoryLayout<T>.size
        return sysctlbyname(name, &v, &size, nil, 0) == 0 ? v : nil
    }

    static func memory() -> MemoryState {
        var s = vm_statistics64(), count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &s) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) } }
        var m = MemoryState(total: number("hw.memsize") ?? 0)
        if ok == KERN_SUCCESS {
            let page = Int64(getpagesize())
            // The same sums as Activity Monitor.
            m.apps = max(0, Int64(s.internal_page_count) - Int64(s.purgeable_count)) * page
            m.wired = Int64(s.wire_count) * page
            m.compressed = Int64(s.compressor_page_count) * page
            m.cached = (Int64(s.external_page_count) + Int64(s.purgeable_count)) * page
        }
        var swap = xsw_usage(), size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { m.swap = Int64(clamping: swap.xsu_used) }
        m.pressure = number("kern.memorystatus_vm_pressure_level", Int32.self).flatMap { .init(rawValue: Int($0)) } ?? .calm
        return m
    }

    /// macOS has run out of memory and says so.
    static var isShort: Bool { number("kern.memorystatus_vm_pressure_level", Int32.self) == 4 }

    /// Room the files of moved-out memory take on the disk, used or not.
    static func swapFiles() -> Int64 {
        var swap = xsw_usage(), size = MemoryLayout<xsw_usage>.size
        return sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 ? Int64(clamping: swap.xsu_total) : 0
    }

    static func booted() -> Date? {
        var t = timeval(), size = MemoryLayout<timeval>.size
        return sysctlbyname("kern.boottime", &t, &size, nil, 0) == 0 ? Date(timeIntervalSince1970: Double(t.tv_sec)) : nil
    }
}

/// Load is a difference between two looks, so this remembers the last one.
struct ProcessorMeter {
    private var last: [[UInt32]] = []

    mutating func read() -> ProcessorLoad? {
        var cores = natural_t(0), info: processor_info_array_t?, count = mach_msg_type_number_t(0)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &info, &count) == KERN_SUCCESS, let info else { return nil }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(count) * vm_size_t(MemoryLayout<integer_t>.size)) }
        let states = Int(CPU_STATE_MAX)
        let now = (0..<Int(cores)).map { c in (0..<states).map { UInt32(bitPattern: info[c * states + $0]) } }
        defer { last = now }
        return last.count == now.count ? Self.load(from: last, to: now) : nil
    }

    static func load(from a: [[UInt32]], to b: [[UInt32]]) -> ProcessorLoad {
        var out = ProcessorLoad(), user = 0.0, system = 0.0, all = 0.0
        for (x, y) in zip(a, b) {
            // The counters wrap round.
            let d = zip(x, y).map { Double($1 &- $0) }
            let sum = d.reduce(0, +), u = d[Int(CPU_STATE_USER)] + d[Int(CPU_STATE_NICE)], s = d[Int(CPU_STATE_SYSTEM)]
            out.cores.append(sum > 0 ? (u + s) / sum : 0)
            user += u; system += s; all += sum
        }
        if all > 0 { out.user = user / all; out.system = system / all }
        return out
    }
}
