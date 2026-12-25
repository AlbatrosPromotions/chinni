import Foundation

/// One plain reason why the Mac is slow, and the one step that helps most.
public struct Diagnosis: Sendable, Equatable {
    public enum Cause: Sendable, Equatable {
        /// Nothing stands out.
        case fine
        /// Memory is short, so macOS keeps moving it to the disk and back.
        case memory
        /// The Mac got hot and slowed itself down.
        case heat
        /// The disk has almost no room, and macOS needs some to breathe.
        case disk
        case processor
        /// Nothing hurts yet, but at this pace the disk is full in so many days.
        case filling(days: Int, perDay: Int64)
        /// macOS is busy with work that ends by itself.
        case housekeeping(Chore)
        /// The person asked for this.
        case lowPower
    }
    public enum Chore: Sendable, Equatable { case spotlight, backup, photos, update, cloud }
    public enum Step: Sendable, Equatable {
        case none, wait
        case clean
        /// See who has been taking the space.
        case history
        /// Close this program, or look into it when closing is not simple.
        case close(Program)
        /// End these servers, forgotten for days.
        case stop([Listener])
        /// The load is a developer's: this project weighs most.
        case look(Bench)
    }
    public var cause: Cause
    public var step: Step
    /// Whoever weighs most in this cause.
    public var culprit: Program?
    public init(cause: Cause, step: Step = .none, culprit: Program? = nil) { self.cause = cause; self.step = step; self.culprit = culprit }
}

extension Diagnosis {
    /// What is worth knowing for the verdict. Everything comes from the last look.
    public struct Signs: Sendable {
        /// Averaged over some seconds, or a single busy moment would be blamed.
        public var load = 0.0
        public var cores = 8
        public var memory = MemoryState()
        public var thermal = ProcessInfo.ThermalState.nominal
        public var disk: DiskSpace?
        public var forecast = DiskHistory.Forecast.steady
        public var lowPower = false
        public var programs: [Program] = []
        public var benches: [Bench] = []
        public var listeners: [Listener] = []
        public init() {}
    }

    /// What frees most memory for the least trouble: servers nobody uses, then the heaviest app.
    public static func relief(_ s: Signs) -> Step {
        let idle = forgotten(s.listeners)
        if idle.reduce(0, { $0 + $1.memory }) >= 500_000_000 { return .stop(idle) }
        let top = s.programs.filter { !$0.isSystem }.max { $0.memory < $1.memory }
        return step(top, s.benches.max { $0.memory < $1.memory })
    }
    /// The same for the processor.
    public static func calm(_ s: Signs) -> Step { step(s.programs.max { $0.cpu < $1.cpu }, s.benches.max { $0.cpu < $1.cpu }) }

    /// One entry for each process, whatever number of ports it holds.
    public static func forgotten(_ all: [Listener], now: Date = .now) -> [Listener] {
        var seen: Set<Running.ID> = []
        return all.filter { $0.isForgotten(now: now) && seen.insert($0.process).inserted }
    }

    // Closing a tool could throw work away, and a project stands for several tools at once, so there the project is named.
    private static func step(_ top: Program?, _ bench: Bench?) -> Step {
        guard let top else { return .none }
        if top.tool != nil { return bench.map { .look($0) } ?? .none }
        return top.isSystem ? .wait : .close(top)
    }

    /// Checked from what hurts most to what hurts least.
    public static func of(_ s: Signs) -> Diagnosis {
        let byMemory = s.programs.filter { !$0.isSystem }.max { $0.memory < $1.memory }
        let byLoad = s.programs.max { $0.cpu < $1.cpu }

        if s.memory.pressure == .critical { return Diagnosis(cause: .memory, step: relief(s), culprit: byMemory) }
        if let d = s.disk, d.free < max(5_000_000_000, d.total / 50) { return Diagnosis(cause: .disk, step: .clean) }
        if s.thermal == .serious || s.thermal == .critical { return Diagnosis(cause: .heat, step: calm(s), culprit: byLoad) }
        // Pressure alone comes and goes. Together with much memory already on the disk it is felt.
        if s.memory.pressure == .tight, s.memory.swap > s.memory.total / 8 { return Diagnosis(cause: .memory, step: relief(s), culprit: byMemory) }
        if s.load > 0.75 {
            if let p = byLoad, let chore = chore(p.name), p.cpu > 1 { return Diagnosis(cause: .housekeeping(chore), step: .wait, culprit: p) }
            return Diagnosis(cause: .processor, step: calm(s), culprit: byLoad)
        }
        // Room was short a while ago, and what was moved out has to come back piece by piece.
        if s.memory.swap > s.memory.total / 2, s.memory.total > 0 { return Diagnosis(cause: .memory, step: relief(s), culprit: byMemory) }
        // Last of what matters: it can wait until tomorrow, but not until the disk is full.
        if case .fills(let days, let perDay) = s.forecast, days <= FillWatch.sight { return Diagnosis(cause: .filling(days: days, perDay: perDay), step: .history) }
        if s.lowPower { return Diagnosis(cause: .lowPower) }
        return Diagnosis(cause: .fine)
    }

    /// The system's own work that slows a Mac for a while.
    public static func chore(_ name: String) -> Chore? {
        switch name {
        case "mds", "mds_stores", "mdworker", "mdworker_shared", "mdbulkimport", "corespotlightd", "spotlightknowledged": .spotlight
        case "backupd", "backupd-helper": .backup
        case "photoanalysisd", "mediaanalysisd", "photolibraryd", "cloudphotod": .photos
        case "softwareupdated", "installd", "system_installd", "mobileassetd", "XProtectRemediator": .update
        case "bird", "cloudd", "fileproviderd": .cloud
        default: nil
        }
    }
}
