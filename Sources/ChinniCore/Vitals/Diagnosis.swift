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
        /// macOS is busy with work that ends by itself.
        case housekeeping(Chore)
        /// The person asked for this.
        case lowPower
    }
    public enum Chore: Sendable, Equatable { case spotlight, backup, photos, update, cloud }
    public enum Step: Sendable, Equatable {
        case none, wait
        case clean
        /// Close this program, or look into it when closing is not simple.
        case close(Program)
        /// The load is a developer's: these projects weigh most.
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
        public var lowPower = false
        public var programs: [Program] = []
        public var benches: [Bench] = []
        public init() {}
    }

    /// Checked from what hurts most to what hurts least.
    public static func of(_ s: Signs) -> Diagnosis {
        let byMemory = s.programs.filter { !$0.isSystem }.max { $0.memory < $1.memory }
        let byLoad = s.programs.max { $0.cpu < $1.cpu }

        // Closing a tool could throw work away, and a project stands for several tools at once, so there the project is named.
        func step(_ top: Program?, _ bench: Bench?) -> Step {
            guard let top else { return .none }
            if top.tool != nil { return bench.map { .look($0) } ?? .none }
            return top.isSystem ? .wait : .close(top)
        }
        func memoryStep() -> Step { step(byMemory, s.benches.max { $0.memory < $1.memory }) }
        func loadStep() -> Step { step(byLoad, s.benches.max { $0.cpu < $1.cpu }) }

        if s.memory.pressure == .critical { return Diagnosis(cause: .memory, step: memoryStep(), culprit: byMemory) }
        if let d = s.disk, d.free < max(5_000_000_000, d.total / 50) { return Diagnosis(cause: .disk, step: .clean) }
        if s.thermal == .serious || s.thermal == .critical { return Diagnosis(cause: .heat, step: loadStep(), culprit: byLoad) }
        // Pressure alone comes and goes. Together with much memory already on the disk it is felt.
        if s.memory.pressure == .tight, s.memory.swap > s.memory.total / 8 { return Diagnosis(cause: .memory, step: memoryStep(), culprit: byMemory) }
        if s.load > 0.75 {
            if let p = byLoad, let chore = chore(p.name), p.cpu > 1 { return Diagnosis(cause: .housekeeping(chore), step: .wait, culprit: p) }
            return Diagnosis(cause: .processor, step: loadStep(), culprit: byLoad)
        }
        // Room was short a while ago, and what was moved out has to come back piece by piece.
        if s.memory.swap > s.memory.total / 2, s.memory.total > 0 { return Diagnosis(cause: .memory, step: memoryStep(), culprit: byMemory) }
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
