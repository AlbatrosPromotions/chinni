import AppKit
import ChinniCore
import Observation

/// What lies in the freezer, which old projects could go there, and the one that is being frozen or thawed right now.
@MainActor @Observable
final class FreezerModel {
    enum Fate: Equatable {
        case melting(FreezeProgress)
        /// Held against the folder in its old place, byte by byte.
        case comparing
        /// Back in its place. The card stays until the list is read anew, to say where it went.
        case back(URL, isElsewhere: Bool)
        case failed(String)
    }

    private(set) var frozen: [Frozen] = []
    private(set) var fates: [Frozen.ID: Fate] = [:]
    /// nil until somebody has looked for them.
    private(set) var projects: [OldProject]?
    var selection: Set<String> = []
    /// Cards that came with the last freezing. Their frost still has to grow.
    private(set) var fresh: Set<Frozen.ID> = []

    private(set) var current: OldProject?
    private(set) var place = 0
    private(set) var count = 0
    private(set) var step = FreezeProgress.Step.looking
    private(set) var share = 0.0
    private(set) var isStopping = false
    private(set) var isErasing = false
    /// Originals already gone from the Trash. The others can be tried again.
    private(set) var erased: Set<CleanItem.ID> = []
    @ObservationIgnored private var done: Int64 = 0
    @ObservationIgnored private var total: Int64 = 1
    @ObservationIgnored private var began = Date()
    @ObservationIgnored private var halt = Halt()

    var isEmpty: Bool { frozen.isEmpty && projects == nil }
    var saved: Int64 { inside.reduce(0) { $0 + $1.saved } }
    /// Without those that are back already.
    var inside: [Frozen] { frozen.filter { if case .back = fates[$0.id] { false } else { true } } }
    var melting: Double? { fates.values.lazy.compactMap { if case .melting(let p) = $0 { p.share } else { nil } }.first }
    var isBusy: Bool { fates.values.contains { switch $0 { case .melting, .comparing: true; default: false } } }
    var picked: [OldProject] { (projects ?? []).filter { selection.contains($0.id) } }

    struct Group: Identifiable { var id: OldProject.Age, items: [OldProject] }
    var groups: [Group] {
        OldProject.Age.allCases.compactMap { age in
            let own = (projects ?? []).filter { $0.age == age }
            return own.isEmpty ? nil : Group(id: age, items: own)
        }
    }

    /// `keepingBack` leaves the cards of projects that have just come back, so that nobody loses sight of them.
    func reload(_ workspace: Workspace, keepingBack: Bool = false) {
        guard !isBusy else { return }
        var now = Freezer(workspace).list()
        if keepingBack {
            for (i, f) in frozen.enumerated() { if case .back = fates[f.id], !now.contains(where: { $0.id == f.id }) { now.insert(f, at: min(i, now.count)) } }
        }
        let ids = Set(now.map(\.id))
        fates = keepingBack ? fates.filter { ids.contains($0.key) } : [:]
        frozen = now
    }
    func show(_ found: [OldProject]) {
        projects = found
        selection.formIntersection(found.filter { $0.blocked == nil }.map(\.id))
    }
    func toggle(_ p: OldProject) {
        guard p.blocked == nil else { return }
        if selection.remove(p.id) == nil { selection.insert(p.id) }
    }
    func toggle(_ g: Group) {
        let ids = g.items.filter { $0.blocked == nil }.map(\.id)
        if ids.allSatisfy(selection.contains) { selection.subtract(ids) } else { selection.formUnion(ids) }
    }

    // MARK: Freezing

    func stop() { isStopping = true; halt.stop() }

    fileprivate func freeze(_ picked: [OldProject], in workspace: Workspace, with remover: Remover, _ outcome: @MainActor (Outcome) -> Void) async {
        halt = Halt()
        erased = []
        (isStopping, share, done, count, began) = (false, 0, 0, picked.count, Date())
        total = max(1, picked.reduce(0) { $0 + $1.size })
        let halt = halt, before = Set(frozen.map(\.id))
        var result = Outcome()
        for (i, p) in picked.enumerated() where !halt.isStopped {
            (current, place, step) = (p, i + 1, .looking)
            do {
                let (_, removed) = try await Task.detached(priority: .userInitiated) {
                    try await Freezer(workspace).freeze(p, remover: remover, halt: halt) { now in Task { @MainActor in self.follow(now, of: p) } }
                }.value
                result.removed.append(removed)
                projects?.removeAll { $0.id == p.id }
                selection.remove(p.id)
            } catch FreezeError.stopped {
                break
            } catch {
                // Only its name and the reason are shown; nothing is ever removed by this item.
                result.failures.append(RemovalFailure(item: CleanItem(url: p.url, kind: .largeFile, name: p.name, group: "Loyihalar", size: p.size, verdict: .blocked), reason: error.localizedDescription))
            }
            done += p.size
        }
        // From here on there is nothing left to stop. The frost has to be seen growing, however quick the Mac is.
        current = nil
        while !result.removed.isEmpty, share < 1 {
            try? await Task.sleep(for: .milliseconds(16))
            share = min(1, max(share, pace))
        }
        reload(workspace)
        fresh = Set(frozen.map(\.id)).subtracting(before)
        outcome(result)
    }
    private var pace: Double { Date().timeIntervalSince(began) / 3.2 }
    private func follow(_ now: FreezeProgress, of p: OldProject) {
        guard p.id == current?.id, !isStopping else { return }
        step = now.step
        share = max(share, min(pace, (Double(done) + Double(p.size) * now.share) / Double(total)))
    }
    func settled() { fresh = [] }

    // MARK: Thawing

    fileprivate func thaw(_ f: Frozen, in workspace: Workspace, with remover: Remover) async {
        halt = Halt()
        let halt = halt
        isStopping = false
        began = Date()
        fates[f.id] = .melting(FreezeProgress())
        do {
            let t = try await Task.detached(priority: .userInitiated) {
                try await Freezer(workspace).thaw(f, remover: remover, halt: halt) { now in Task { @MainActor in self.melt(f, now) } }
            }.value
            var end = FreezeProgress()
            (end.step, end.share) = (.done, 1)
            while pace < 1 { melt(f, end); try? await Task.sleep(for: .milliseconds(16)) }
            fates[f.id] = .back(t.url, isElsewhere: t.isElsewhere)
        } catch FreezeError.stopped {
            fates[f.id] = nil
        } catch { fates[f.id] = .failed(error.localizedDescription) }
    }

    /// Ice does not vanish at once, however quick the Mac is.
    private func melt(_ f: Frozen, _ now: FreezeProgress) {
        guard case .melting(let seen) = fates[f.id] else { return }
        var next = now
        next.share = max(seen.share, min(pace, now.share))
        fates[f.id] = .melting(next)
    }

    /// The project was put back by hand. If it is the same to the last byte, its frozen copy is one too many.
    fileprivate func dropSpare(_ f: Frozen, in workspace: Workspace, with remover: Remover) async {
        guard let item = Freezer.spare(f) else { return }
        fates[f.id] = .comparing
        do {
            _ = try await Task.detached(priority: .userInitiated) { try await remover.moveToTrash(item) }.value
            fates[f.id] = .back(f.original, isElsewhere: false)
        } catch FreezeError.incomplete { fates[f.id] = .failed(tr("Papkadagi loyiha muzdagidan farq qiladi, şuning uçun nusxa joyida qoldi")) }
        catch { fates[f.id] = .failed(error.localizedDescription) }
    }

    // MARK: The originals

    /// Originals that still lie in the Trash.
    func waiting(_ o: Outcome) -> [Removed] { o.trashed.filter { !erased.contains($0.item.id) } }

    fileprivate func erase(_ removed: [Removed], with remover: Remover) async -> [RemovalFailure] {
        isErasing = true
        defer { isErasing = false }
        let failed = await Task.detached(priority: .userInitiated) { () -> [RemovalFailure] in
            removed.compactMap { r -> RemovalFailure? in
                do { try remover.erase(r); return nil } catch { return RemovalFailure(item: r.item, reason: error.localizedDescription) }
            }
        }.value
        erased.formUnion(Set(removed.map(\.item.id)).subtracting(failed.map(\.item.id)))
        return failed
    }
}

extension AppModel {
    private var remover: Remover { Remover(workspace, git: git, runningApps: { Self.runningApps() }) }

    /// Whoever has something in the freezer sees it at once; there is nothing to look for first.
    func lookIntoFreezer() {
        let m = self[.freezer]
        guard m.phase == .intro || m.phase == .results, !freezer.isBusy else { return }
        freezer.reload(workspace, keepingBack: true)
        if m.phase == .intro, !freezer.frozen.isEmpty { m.phase = .results }
        if m.phase == .results, freezer.isEmpty { m.phase = .intro }
    }

    private func working(_ reason: String, _ work: () async -> Void) async {
        beginWork()
        // Neither sleep nor a quick log-out in the middle of it.
        let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .suddenTerminationDisabled], reason: reason)
        await work()
        ProcessInfo.processInfo.endActivity(activity)
        endWork()
        refresh()
    }

    func freezePicked() {
        let m = self[.freezer], picked = freezer.picked
        guard !picked.isEmpty, m.phase == .results, !freezer.isBusy else { return }
        m.outcome = Outcome()
        m.phase = .cleaning
        m.task = Task {
            await working("Freezing") {
                await freezer.freeze(picked, in: workspace, with: remover) { outcome in
                    m.outcome = outcome
                    if outcome.removed.isEmpty, outcome.failures.isEmpty { m.phase = freezer.isEmpty ? .intro : .results; return }
                    m.phase = .done
                    if !outcome.removed.isEmpty { gleam += 1; map.isStale = true }
                }
            }
        }
    }

    func thaw(_ f: Frozen) {
        guard !freezer.isBusy, self[.freezer].phase == .results else { return }
        Task { await working("Thawing") { await freezer.thaw(f, in: workspace, with: remover) } }
    }
    func dropSpare(_ f: Frozen) {
        guard !freezer.isBusy, self[.freezer].phase == .results else { return }
        Task { await working("Comparing") { await freezer.dropSpare(f, in: workspace, with: remover) } }
    }

    /// Erases the originals for good, each one only after its frozen copy has been read through once more.
    func eraseOriginals() {
        let m = self[.freezer], removed = freezer.waiting(m.outcome)
        guard !freezer.isErasing, !removed.isEmpty else { return }
        Task {
            await working("Erasing") {
                let failed = await freezer.erase(removed, with: remover)
                m.outcome.failures = failed
                m.outcome.erased = failed.isEmpty
                if failed.count < removed.count { gleam += 1 }
            }
        }
    }

    func aimFreezer(_ t: inout PlateTarget, _ m: SectionModel) {
        t.dust = m.phase == .intro ? 0.30 : 0
        switch m.phase {
        case .cleaning: t.frost = freezer.share
        case .done: t.frost = m.outcome.removed.isEmpty ? 0 : 1
        case .results:
            // The last one takes the ice with it.
            let inside = freezer.inside.count
            t.frost = inside == 0 ? 0 : inside == 1 ? 1 - (freezer.melting ?? 0) : 1
        default: t.frost = 0
        }
    }
}
