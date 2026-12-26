import ChinniCore
import Foundation

extension CubePart {
    var section: Section? {
        switch self {
        case .junk: .junk
        case .agents: .agents
        case .developer: .developer
        case .large: .large
        case .apps: .apps
        case .disk: .map
        case .ice: .freezer
        case .back: nil
        }
    }
    init?(_ s: Section) {
        guard let part = Self.allCases.first(where: { $0.section == s.row }) else { return nil }
        self = part
    }
    /// In the order of the arrow keys.
    static let menu: [CubePart] = [.junk, .large, .apps, .disk, .agents, .developer, .ice]
}

/// What goes on in "Umumiy", which is the cube itself.
enum CubeStage: Equatable { case start, scanning, found, cleaning, trash, asking, erasing, free }

extension AppModel {
    var cubeStage: CubeStage {
        let m = self[.home]
        switch m.phase {
        case .intro: return asksWaiting ? .asking : .start
        case .scanning: return .scanning
        case .results: return asksWaiting ? .asking : .found
        case .cleaning: return .cleaning
        case .done:
            if m.isErasing { return .erasing }
            if m.outcome.erased || m.outcome.trashed.isEmpty && !m.outcome.removed.isEmpty { return .free }
            return asksWaiting ? .asking : .trash
        }
    }
    /// What can go now, written down for the menu bar whenever a check or a cleaning has ended and when the person turns to something else.
    func leaveNote() {
        guard [.found, .trash, .free].contains(cubeStage), let at = lookedAt(.home) else { return }
        let note = JunkNote(at: at, bytes: pendingSize), store = BarStore()
        if store.junk != note { store.junk = note }
    }

    /// The pieces that lead somewhere on this Mac.
    var cubeMenu: [CubePart] { CubePart.menu.filter { p in p.section.map { !$0.isForDevelopers || showsDeveloper } ?? false } }

    /// Whether its list is known to the cube: while the Mac is read anew the pieces light up one after another.
    private func isTold(_ s: Section) -> Bool {
        switch self[.home].phase {
        // Its own page may have been opened first.
        case .intro: self[s].readAt != nil && read.contains(s)
        case .scanning: self[s].readAt != nil && !isLooking(s) && read.contains(s)
        default: self[s].readAt != nil
        }
    }

    /// Ticked here or in the sections, and not moved yet.
    var pendingSize: Int64 {
        let told = parts.filter(isTold)
        // Only large files and apps can stand in another list too, and nobody but the person ticks those.
        if leaving.isEmpty, self[.large].selection.isEmpty, self[.apps].selection.isEmpty { return told.reduce(0) { $0 + self[$1].selectedSize } }
        return CleanItem.once(told.flatMap { self[$0].selected }).reduce(0) { leaving.contains($1.id) ? $0 : $0 + $1.size }
    }
    /// Found but not ticked, apart from large files and apps, which nobody calls junk.
    var undecidedSize: Int64 { safeParts.reduce(0) { isTold($1) ? $0 + max(0, self[$1].found - self[$1].selectedSize) : $0 } }
    /// In the Trash because of Cubeam, and still taking its room there.
    var trashSize: Int64 {
        waitingSize + sections.values.reduce(0) { sum, m in
            guard m.phase == .done, m.section != .freezer else { return sum }
            let all = m.outcome.trashed.reduce(0) { $0 + $1.item.size }
            return sum + max(0, all - (m.isErasing ? m.meter?.progress.bytes ?? 0 : 0))
        }
    }

    /// The figures of this Mac, as the cube shows them.
    var cube: CubeFacts {
        if isWelcome { return .greeting }
        var f = CubeFacts()
        let asked = page == .search || page == .assistant ? self[current] : nil, work = asked.flatMap(work)
        let stage = work ?? cubeStage, gb = { (b: Int64) in Float(Double(b) / 1e9) }
        f.stand = stand
        f.isChecked = stage != .start && stage != .scanning
        f.isFree = stage == .free
        f.full = disk.map { Float($0.used) / Float(max(1, $0.total)) } ?? 0.5
        for p in CubePart.allCases {
            guard let s = p.section, p != .disk, p != .ice else { continue }
            guard !s.isForDevelopers || showsDeveloper else { f.hidden.insert(p); continue }
            guard isTold(s) else { continue }
            let m = self[s]
            switch p {
            case .apps:
                let top = m.apps.sorted { $0.total > $1.total }.prefix(18), most = Float(max(1, top.first?.total ?? 1))
                f.apps = top.map { .init(share: Float($0.total) / most, isTicked: m.selection.contains($0.id)) }
            case .large:
                // One light for all of them, and it only gets brighter with ticks: whether they go is for the person to say.
                let all = m.items.reduce(0) { leaving.contains($1.id) ? $0 : $0 + $1.size }
                guard all > 0 else { break }
                f.holding.insert(p)
                f.ticked = Float(m.selected.reduce(0) { leaving.contains($1.id) ? $0 : $0 + $1.size }) / Float(all)
                // Beside what waits in the Trash, and when all is clean, only a line of it is left.
                f.strips[p] = [.init(gb: [.trash, .asking, .erasing, .free].contains(stage) ? min(0.24, gb(all)) : gb(all))]
            default:
                if m.items.contains(where: { !leaving.contains($0.id) }) { f.holding.insert(p) }
                f.strips[p] = strips(m, gb)
            }
        }
        f.waiting = gb(trashSize + (stage == .start ? 0 : pendingSize) + (stage == .cleaning ? leavingSize : 0))
        if stage == .scanning || asked != nil && isReading { f.looking = CubePart.menu.filter { p in p.section.map { parts.contains($0) && isLooking($0) } ?? false } }
        if page == .history, self[.history].phase == .scanning { f.looking = [.disk] }
        guard let asked, work == nil else { return f }
        switch (page, assistant.stage) {
        case (.search, _): if !search.isBlank { light(&f, by: asked.items, asked.selection) }
        case (_, .waiting), (_, .review):
            let going = assistant.going.flatMap { if case .items(let all) = $0.target { all } else { [CleanItem]() } }
            // It thinks about these, one after another.
            if assistant.stage == .waiting { f.looking = CubePart.menu.filter { p in going.contains { CubePart($0) == p } } } else { light(&f, by: going, []) }
        case (_, .plan): light(&f, by: asked.items, asked.selection)
        default: break
        }
        return f
    }

    /// The answer to a question, seen on the cube: only the pieces it is about hold light.
    private func light(_ f: inout CubeFacts, by items: [CleanItem], _ on: Set<String>) {
        let ids = Set(items.map(\.id)), gb = { (b: Int64) in Float(Double(b) / 1e9) }
        // What lies in another one of them is counted with it.
        let all = items.filter { !leaving.contains($0.id) && $0.parentID.map(ids.contains) != true }
        (f.isChecked, f.holding, f.strips, f.ticked, f.apps) = (true, [], [:], 0, [])
        for (part, own) in Dictionary(grouping: all, by: { CubePart($0) ?? .back }) where part.isMouth {
            let sizes = own.map(\.size).sorted(by: >), sum = sizes.reduce(0, +)
            f.holding.insert(part)
            if part == .large {
                f.strips[part] = [.init(gb: gb(sum))]
                f.ticked = Float(own.reduce(0) { on.contains($1.id) ? $0 + $1.size : $0 }) / Float(max(1, sum))
            } else { f.strips[part] = sizes.prefix(5).map { .init(gb: gb($0)) } + (sizes.count > 5 ? [.init(gb: gb(sizes.dropFirst(5).reduce(0, +)), age: 0.5)] : []) }
        }
        let apps = all.filter { if case .application = $0.kind { true } else { false } }.sorted { $0.size > $1.size }.prefix(18), most = Float(max(1, apps.first?.size ?? 1))
        f.apps = apps.map { .init(share: Float($0.size) / most, isTicked: on.contains($0.id)) }
        f.waiting = gb(trashSize + all.reduce(0) { on.contains($1.id) ? $0 + $1.size : $0 })
    }

    /// The ticked things of a section by group, the largest first. What does not fit is one strip.
    private func strips(_ m: SectionModel, _ gb: (Int64) -> Float) -> [CubeFacts.Strip] {
        let all = m.groups.compactMap { g -> (size: Int64, age: Float)? in
            var size: Int64 = 0, last = Date.distantPast
            for i in g.items where m.selection.contains(i.id) && !leaving.contains(i.id) {
                size += i.size
                last = max(last, i.lastUsed ?? .distantPast)
            }
            guard size > 0 else { return nil }
            return (size, last == .distantPast ? 0.2 : Float(min(1, max(0, -last.timeIntervalSinceNow / 31_536_000))))
        }
        .sorted { $0.size > $1.size }
        let rest = all.dropFirst(6).reduce(0) { $0 + $1.size }
        return all.prefix(6).map { .init(gb: gb($0.size), age: ($0.age * 20).rounded() / 20) } + (rest > 0 ? [.init(gb: gb(rest), age: 0.5)] : [])
    }

    // MARK: Words

    /// The second line of a name on the cube.
    func figure(_ p: CubePart) -> String {
        guard let s = p.section else { return "" }
        let m = self[s], isDone = [.trash, .asking, .erasing].contains(cubeStage)
        switch p {
        case .disk: return disk.map { tr("\(Format.size($0.free)) böş") } ?? ""
        case .ice: return freezer.frozen.isEmpty ? "" : tr("\(freezer.frozen.count) ta loyiha")
        case .back: return ""
        default: break
        }
        // Another page of this section is at work.
        if m.phase == .cleaning || m.meter != nil { return tr("Iş davom etyapti") }
        if cubeStage != .cleaning, isLooking(s) { return tr("Tekşirilmoqda") }
        guard isTold(s) else { return cubeStage == .start || cubeStage == .scanning ? "" : tr("Hali tekşirilmagan") }
        if p == .apps { return tr("\(m.apps.count) ta ilova") }
        let left = m.items.reduce(0) { leaving.contains($1.id) ? $0 : $0 + $1.size }
        if p == .large { return largeSize > 0 ? Format.size(largeSize) : tr("toza") }
        if left == 0 { return isDone && self[.home].outcome.trashed.contains { CubePart($0.item) == p } ? tr("Savatda") : tr("toza") }
        let ticked = m.selected.reduce(0) { leaving.contains($1.id) ? $0 : $0 + $1.size }
        let stays = leaving.isEmpty ? m.found : SectionModel.total(m.items.filter { !leaving.contains($0.id) })
        return ticked > 0 ? Format.size(ticked) : tr("\(Format.size(stays)) qoladi")
    }

    /// Both lists of that piece, and a file that is in both only once.
    private var largeSize: Int64 {
        let m = self[.large], ids = Set(m.items.map(\.id))
        return self[.copies].groups.flatMap(\.sets).flatMap(\.extras).filter { !ids.contains($0.id) }.reduce(m.found) { $0 + $1.size }
    }

    /// More about a piece that somebody points at.
    func detail(_ p: CubePart) -> String {
        guard let s = p.section else { return "" }
        let m = self[s]
        if let notice = m.notice { return notice.text }
        switch p {
        case .disk:
            if let word = history.forecast.warning { return word }
            return disk.map { tr("Disk hajmi \(Format.size($0.total))") } ?? ""
        case .ice, .back: return tr("Uzoq tegilmagan loyihalar siqilib, bitta faylga joylanadi")
        default: break
        }
        guard isTold(s) else { return isLooking(s) ? tr("Tekşirilmoqda") : tr("Hali tekşirilmagan") }
        let ticked = m.selection.isEmpty ? "" : ", " + tr("\(Format.size(m.selectedSize)) tanlangan")
        switch p {
        case .large: return tr("\(m.items.count) ta katta fayl") + ticked
        case .apps: return tr("\(m.apps.count) ta ilova") + ticked
        default:
            let count = m.items.count { $0.parentID == nil }
            if count == 0 { return tr("Bu yer toza") }
            return m.found > m.selectedSize && m.selectedSize > 0 ? tr("\(count) ta topildi, jami \(Format.size(m.found))") : tr("\(count) ta topildi")
        }
    }
}

extension CubePart {
    /// Which piece a thing came from.
    init?(_ item: CleanItem) {
        switch item.kind {
        case .junk: self = .junk
        case .largeFile, .copy: self = .large
        case .application, .leftover: self = .apps
        case .worktree, .buildCache, .agent, .pieces: self = .agents
        case .developer, .simulator, .tool: self = .developer
        case .project, .thawed: self = .ice
        }
    }
}

extension DiskHistory.Forecast {
    /// Said only while there is still time to do something, or it would be one more figure to ignore.
    var warning: String? {
        guard case .fills(let days, _) = self, days <= Ribbon.sight else { return nil }
        return days < 1 ? tr("Bugun töladi") : tr("Disk \(days) kunda töladi")
    }
}
