import Foundation
import IOKit.pwr_mgt

/// Everything the menu bar can show, read at one moment.
public struct Vitals: Sendable {
    public var at = Date.now
    public var load = ProcessorLoad()
    public var memory = MemoryState()
    public var sensors = SensorReading()
    public var battery: BatteryState?
    public var network = NetworkState()
    public var disk: DiskSpace?
    public var booted: Date?
    public var thermal = ProcessInfo.ThermalState.nominal
    public var lowPower = false
    /// Heaviest first by memory.
    public var programs: [Program] = []
    public var benches: [Bench] = []
    public var listeners: [Listener] = []
    public var wakers: [Waker] = []
    public var signs = Diagnosis.Signs()
    public var diagnosis = Diagnosis(cause: .fine)
    public init() {}
}

/// What changes slowly or costs more to ask.
public struct Slow: Sendable {
    public var health: BatteryHealth?
    public var drive: DriveHealth?
    public var gadgets: [Gadget] = []
    public var firewall: Bool?
    public init() {}
}

/// The little that is read while nobody looks.
public struct Glance: Sendable {
    public var load = 0.0
    public var chip: Double?
    public var memory = MemoryState()
    public var disk: DiskSpace?
    /// Whoever used the processor most since the last glance, among this person's programs.
    public var busiest: Program?
    public init() {}
}

/// Looks at this Mac without admin rights and without changing anything. All reading happens on one quiet queue.
public final class Monitor: @unchecked Sendable {
    private let queue = DispatchQueue(label: "uz.chinni.monitor", qos: .utility)
    private let table = ProcessTable(), workshop = Workshop(), network = NetworkMeter()
    private lazy var sensors = Sensors()
    private var meter = ProcessorMeter(), idle = ProcessorMeter()
    private var last: (at: TimeInterval, all: [Running.ID: Running])?
    private var glanced: (at: TimeInterval, cpu: [Running.ID: Double])?
    private var othersAt: (now: TimeInterval, before: TimeInterval)?
    private var othersBefore: [Running.ID: Double] = [:], othersRate: [Running.ID: Double] = [:]
    /// Smoothed over about ten seconds.
    private var smooth: Double?
    private let home: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) { self.home = home }

    private func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { c in queue.async { c.resume(returning: work()) } }
    }

    public func glance(withChip: Bool) async -> Glance {
        await onQueue { [self] in
            var g = Glance()
            g.load = idle.read()?.total ?? 0
            g.chip = withChip ? sensors.read().chip : nil
            g.memory = Kernel.memory()
            g.disk = DiskSpace.current(at: home)
            // A few milliseconds, so that a peak in the chart can later say who caused it.
            let now = ProcessInfo.processInfo.systemUptime, mine = table.read(withOthers: false).filter(\.isMine)
            if let before = glanced, now - before.at > 1 {
                var rate: [Running.ID: Double] = [:]
                for p in mine { if let old = before.cpu[p.id] { rate[p.id] = max(0, p.cpuTime - old) / (now - before.at) } }
                g.busiest = Program.gather(mine, rate: rate, power: [:], roles: workshop.roles(mine)).max { $0.cpu < $1.cpu }.flatMap { $0.cpu > 0.1 ? $0 : nil }
            }
            glanced = (now, Dictionary(mine.map { ($0.id, $0.cpuTime) }, uniquingKeysWith: { $1 }))
            return g
        }
    }

    /// Forgets the last look, so that the first figures after a pause are not an average of the whole pause.
    public func begin() { queue.async { [self] in last = nil; othersAt = nil; othersBefore = [:]; othersRate = [:]; smooth = nil; _ = meter.read() } }

    public func look() async -> Vitals { await onQueue { [self] in read() } }

    private func read() -> Vitals {
        var v = Vitals()
        let now = ProcessInfo.processInfo.systemUptime
        v.load = meter.read() ?? .init()
        v.memory = Kernel.memory()
        v.sensors = sensors.read()
        v.battery = .read()
        v.network = network.read()
        v.disk = DiskSpace.current(at: home)
        v.booted = Kernel.booted()
        v.thermal = ProcessInfo.processInfo.thermalState
        v.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

        // `ps` is the costly part, and the system's own processes change slowly.
        let withOthers = othersAt.map { now - $0.now > 5.5 } ?? true
        let all = table.read(withOthers: withOthers)
        var rate: [Running.ID: Double] = [:], power: [Running.ID: Double] = [:]
        if withOthers {
            let others = all.filter { !$0.isMine }
            if let before = othersAt?.now {
                othersRate = [:]
                for p in others { if let old = othersBefore[p.id] { othersRate[p.id] = max(0, p.cpuTime - old) / (now - before) } }
            }
            othersBefore = Dictionary(others.map { ($0.id, $0.cpuTime) }, uniquingKeysWith: { $1 })
            othersAt = (now, othersAt?.now ?? now)
        }
        if let last, now - last.at > 0.1 {
            for p in all where p.isMine {
                guard let old = last.all[p.id] else { continue }
                rate[p.id] = max(0, p.cpuTime - old.cpuTime) / (now - last.at)
                power[p.id] = max(0, p.energy - old.energy) / (now - last.at)
            }
        }
        rate.merge(othersRate) { $1 }
        last = (now, Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { $1 }))

        let work = workshop.look(all, rate: rate)
        v.benches = work.benches
        v.listeners = work.listeners
        v.programs = Program.gather(all, rate: rate, power: power, roles: work.roles).sorted { $0.memory > $1.memory }
        v.wakers = Waker.read(all)

        smooth = smooth.map { $0 * 0.75 + v.load.total * 0.25 } ?? v.load.total
        var s = Diagnosis.Signs()
        s.load = smooth ?? 0
        s.cores = v.load.cores.count
        s.memory = v.memory
        s.thermal = v.thermal
        s.disk = v.disk
        s.lowPower = v.lowPower
        s.programs = v.programs
        s.benches = v.benches
        s.listeners = v.listeners
        v.signs = s
        v.diagnosis = .of(s)
        return v
    }

    /// Takes up to a second, most of it macOS thinking.
    public func slow() async -> Slow {
        await withCheckedContinuation { c in
            DispatchQueue.global(qos: .utility).async {
                var s = Slow()
                s.health = .read()
                s.drive = .read()
                s.gadgets = Gadget.read()
                s.firewall = NetworkMeter.firewallIsOn()
                c.resume(returning: s)
            }
        }
    }
}

public enum Stopper {
    public enum Answer: Sendable {
        case asked, gone, refused
        /// macOS itself keeps it running, and was asked to let it rest until the next login.
        case rested
    }
    /// Asks one of this person's programs to finish, the way Terminal's ^C does.
    /// The pid is checked together with its start, so a newcomer that got the same number is safe.
    public static func ask(_ id: Running.ID) -> Answer { ask([id])[0] }

    public static func ask(_ ids: [Running.ID]) -> [Answer] {
        let all = Dictionary(ProcessTable().read(withOthers: false).map { ($0.pid, $0) }, uniquingKeysWith: { $1 })
        var services: [pid_t: String]?
        return ids.map { id in
            guard let now = all[id.pid], now.id == id else { return .gone }
            guard now.isMine, !Program.isSystem(now), id.pid != getpid() else { return .refused }
            // A server set up to start with the Mac is started again at once unless launchd is told to leave it.
            if now.parent == 1 {
                services = services ?? Keepers.services(in: Shell.run("/bin/launchctl", ["list"], limit: 5) ?? "")
                if let label = services?[id.pid] {
                    return Shell.run("/bin/launchctl", ["bootout", "gui/\(getuid())/\(label)"], limit: 25) != nil ? .rested : .refused
                }
            }
            return kill(id.pid, SIGTERM) == 0 ? .asked : .refused
        }
    }

    /// Those still running.
    public static func left(_ ids: [Running.ID]) -> [Running.ID] {
        let all = Set(ProcessTable().read(withOthers: false).map(\.id))
        return ids.filter(all.contains)
    }
}

/// How fast the internet is right now, measured by macOS's own tool. It takes about fifteen seconds and uses real traffic.
public struct SpeedTest: Sendable, Equatable {
    /// Bits a second.
    public var down: Double, up: Double
    /// Milliseconds there and back.
    public var delay: Double?
    public init(down: Double, up: Double, delay: Double? = nil) { self.down = down; self.up = up; self.delay = delay }

    public static func run() async -> SpeedTest? {
        await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async {
                c.resume(returning: Shell.run("/usr/bin/networkQuality", ["-c", "-M", "20"], limit: 40).flatMap { parse(Data($0.utf8)) })
            }
        }
    }
    static func parse(_ json: Data) -> SpeedTest? {
        guard let d = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let down = (d["dl_throughput"] as? NSNumber)?.doubleValue, let up = (d["ul_throughput"] as? NSNumber)?.doubleValue, down > 0 else { return nil }
        return SpeedTest(down: down, up: up, delay: (d["base_rtt"] as? NSNumber)?.doubleValue)
    }
}

/// Keeps the Mac awake for a while because the person asked for it.
@MainActor public final class StayAwake {
    private var claim: IOPMAssertionID?
    /// nil while nothing is held; `.distantFuture` until told otherwise.
    public private(set) var until: Date?
    public init() {}

    public func hold(_ seconds: TimeInterval?, reason: String) {
        release()
        var id = IOPMAssertionID(0)
        guard IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleSystemSleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &id) == kIOReturnSuccess else { return }
        if let seconds { IOPMAssertionSetProperty(id, kIOPMAssertionTimeoutKey as CFString, seconds as CFNumber) }
        claim = id
        until = seconds.map { Date(timeIntervalSinceNow: $0) } ?? .distantFuture
    }
    public func release() {
        if let claim { IOPMAssertionRelease(claim) }
        claim = nil
        until = nil
    }
    /// macOS lets go by itself when the time is over.
    public var isHolding: Bool { until.map { $0 > .now } ?? false }

    public nonisolated static func sleepNow() { _ = Shell.run("/usr/bin/pmset", ["sleepnow"], limit: 5) }
}
