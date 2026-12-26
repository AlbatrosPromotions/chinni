import AppKit
import ChinniCore
import SwiftUI

/// The sentence at the top, the line under it, and the buttons that go with them.
struct BarWords {
    var title: String, line = "", deeds: [BarDeed] = []
}
/// What stands beside a piece of the cube.
struct BarName {
    var title: String, value: String
    /// A piece that can be chosen has a tick.
    var tick: Bool?
    var isLit = false
    /// A number and its unit stay on one line, a little smaller where there is no room.
    var isFigure = false
    var run: (@MainActor () -> Void)?
}
/// One small fact.
struct BarCell: Identifiable {
    enum Kind { case fact, copy, go, again, deed, cores, awake }
    var id: String { name }
    var name: String, value = "", kind = Kind.fact, isBad = false, help = ""
    /// More that can be done with it, in the menu of the right button.
    var also: [BarDeed] = []
    var run: (@MainActor () -> Void)?
}
/// Somebody at work.
struct BarRow: Identifiable {
    enum Icon { case program(Program), symbol(String), port(Int), none }
    var id: String, icon: Icon, name: String, detail = "", value: String
    /// 0...1 of the longest bar. nil draws none.
    var share: Double?
    var isWarning = false, isInside = false
    /// A word at its end; without one there is a cross.
    var word = ""
    var close: (@MainActor () -> Void)?
    var open: (@MainActor () -> Void)?
}

/// What the panel shows, put together from what the model knows. Every page is the same: one sentence, one cube or one line of time, one button.
extension BarModel {
    /// What a page measures over time.
    var measure: Measure { page.flatMap(Measure.init) ?? thinMeasure }
    /// Under the cube of the Mac stands the line of the part that matters now, or of the piece under the pointer.
    var thinMeasure: Measure { over.flatMap(page(of:)).flatMap(Measure.init) ?? headline.page.flatMap(Measure.init) ?? .processor }
    /// Whoever looks at a second in the past.
    var second: Second? { pin ?? peek }

    func page(of s: InsideFacts.Spot) -> Page? {
        switch s {
        case .tank: .disk
        case .part(let i): Self.seats.firstIndex(of: i).map { sides[$0] }
        default: nil
        }
    }

    // MARK: Words

    var words: BarWords {
        if let q = question {
            return BarWords(title: q.title, line: q.line, deeds: [BarDeed(q.yes) { [weak self] in self?.answer(true) }, BarDeed(BarText.no, isSoft: true) { [weak self] in self?.answer(false) }])
        }
        if page != .projects, page != .settings, isAll || page == nil, note == nil || pin != nil, let s = second { return past(s) }
        if let note { return BarWords(title: note.title, line: note.line, deeds: note.deeds) }
        switch page {
        case nil: return home
        case .processor:
            var w = BarWords(title: BarText.percent(load), line: tr("Protsessor"))
            if case .busy(let p) = headline { w.deeds = [BarDeed(tr("\(BarText.name(p))ni yopiş")) { [weak self] in self?.quit(p) }] } else { explain(&w, .processor, .heat) }
            return w
        case .memory: return memory
        case .network: return network
        case .disk: return diskWords
        case .battery: return battery
        case .projects:
            let n = vitals?.benches.count ?? 0, m = vitals?.benches.reduce(0) { $0 + $1.memory } ?? 0, lost = forgotten
            return BarWords(title: n == 0 ? tr("Hozir iş yöq") : tr("\(n) ta loyiha"), line: lost.isEmpty ? n == 0 ? "" : tr("\(Format.memory(m)) xotira") : tr("\(lost.count) ta unutilgan server"),
                            deeds: lost.isEmpty ? [] : [BarDeed(lost.count == 1 ? tr("Unutilganini töxtatiş") : tr("Unutilganlarini töxtatiş")) { [weak self] in self?.ask(stop: lost) }])
        case .settings: return BarWords(title: tr("Sozlamalar"))
        }
    }

    /// The Mac as a whole: the one thing that matters most now.
    private var home: BarWords {
        guard isWhole else { return BarWords(title: tr("Qarayapman")) }
        var w = BarWords(title: "")
        switch headline {
        case .fine: w.title = tr("Hammasi joyida")
        case .busy(let p):
            w = BarWords(title: tr("\(BarText.name(p)) Macʼni band qildi"), line: tr("Protsessor \(BarText.percent(load))"), deeds: [BarDeed(tr("Yopiş")) { [weak self] in self?.quit(p) }])
        case .froze(let f):
            w = BarWords(title: f.moment.culprit.map { tr("\(BarText.name($0)) Macʼni qotirdi") } ?? BarText.froze(f.length), line: BarText.ago(f.moment.second.at),
                         deeds: [BarDeed(tr("Köriş")) { [weak self] in self?.go(Measure(f.moment).page, all: true, at: f.moment.second) }])
        case .idle(let all):
            // Everybody who would be closed is named here. When there are too many for one line, they are shown first.
            let named = all.count <= 4
            w = BarWords(title: tr("\(Format.memory(all.reduce(0) { $0 + $1.memory })) xotira bekor"), line: named ? all.map(BarText.name).joined(separator: ", ") : tr("\(all.count) ta ilova işlatilmayapti"),
                         deeds: [named ? BarDeed(tr("Böşatiş")) { [weak self] in self?.relieveAll() } : BarDeed(tr("Köriş")) { [weak self] in self?.go(.memory) }])
        case .low(let g):
            w = BarWords(title: tr("\(BarText.short(g)) tugayapti"), line: tr("\(g.charge ?? 0)% qoldi, zaryadlab qöying"))
        case .ill(let d):
            w = BarWords(title: BarText.title(d, vitals?.memory), line: BarText.line(d, vitals, grower: growers.first))
            if let deed = deed(d.step) { w.deeds = [deed] }
        }
        // Asked once, and only when there is nothing more important.
        if asksAboutLogin, !headline.isTrouble {
            w = BarWords(title: tr("Mac yonganda özi çiqsinmi?"), line: tr("Cubeam şu yerda turadi"), deeds: [BarDeed(tr("Ha")) { [weak self] in self?.setLogin(true) }, BarDeed(BarText.no, isSoft: true) { [weak self] in self?.setLogin(false) }])
        }
        return w
    }

    /// The page of an ill part says the same as the first one: who it is, and what to do.
    private func explain(_ w: inout BarWords, _ causes: Diagnosis.Cause...) {
        guard case .ill(let d) = headline, causes.contains(d.cause) else { return }
        let line = BarText.line(d, vitals, grower: growers.first)
        if !line.isEmpty { w.line = line }
        if let deed = deed(d.step) { w.deeds = [deed] }
    }
    private func deed(_ s: Diagnosis.Step) -> BarDeed? {
        switch s {
        case .none, .wait: nil
        case .clean: BarDeed(tr("Joy böşatiş")) { BarControl.openMain("check") }
        case .history: BarDeed(tr("Köriş")) { [weak self] in self?.go(.disk, all: true); self?.stretch = .week }
        case .close(let p): BarDeed(tr("Yopiş")) { [weak self] in self?.quit(p) }
        case .stop(let l): BarDeed(tr("Töxtatiş")) { [weak self] in self?.ask(stop: l) }
        case .look(let b): BarDeed(tr("Köriş")) { [weak self] in self?.go(.projects); self?.opened = [b.id] }
        }
    }

    /// A second that has passed: who it was, and what can still be done about it.
    private func past(_ s: Second) -> BarWords {
        let m = measure, value = m.value(s), top = BarText.top(past, m), isHigh = s.isFrozen || value > m.high
        var w = BarWords(title: isHigh ? top.map { "\(BarText.name($0)) \(m.text($0))" } ?? m.text(value) : m.text(value), line: BarText.ago(s.at))
        if s.isFrozen {
            let why: String? = switch past?.strain { case .memory: tr("xotira yetmadi"); case .disk: tr("disk band edi"); default: nil }
            w.line = [BarText.froze(s.span - 0.5), why, BarText.ago(s.at)].compactMap(\.self).joined(separator: ", ")
        } else if page == nil, !isHigh, let top { w.title = "\(BarText.name(top)) \(m.text(top))" }
        if pin != nil {
            if isHigh, let now = top.flatMap(running) { w.deeds.append(BarDeed(tr("Yopiş")) { [weak self] in self?.quit(now) }) }
            w.deeds.append(BarDeed(tr("Hozir"), isSoft: true) { [weak self] in self?.hold(nil) })
        } else if page == nil { w.deeds = home.deeds }
        return w
    }

    private var memory: BarWords {
        guard let m = vitals?.memory else { return BarWords(title: tr("Qarayapman")) }
        if isAll { return BarWords(title: Format.memory(m.used), line: tr("Xotira, jami \(Format.memory(m.total))")) }
        guard !idle.isEmpty else {
            var w = BarWords(title: tr("\(Format.memory(max(0, m.total - m.used))) böş"), line: tr("Xotira, jami \(Format.memory(m.total))"))
            explain(&w, .memory)
            return w
        }
        let all = chosenIdle, sum = (all.isEmpty ? idle : all).reduce(0) { $0 + $1.memory }
        return BarWords(title: tr("\(Format.memory(sum)) bekor"), line: tr("Xotira, \(Format.memory(m.used)) band"), deeds: [BarDeed(tr("Böşatiş"), isOff: all.isEmpty) { [weak self] in self?.relieve() }])
    }

    private var network: BarWords {
        guard let n = vitals?.network else { return BarWords(title: tr("Qarayapman")) }
        if n.link == .none { return BarWords(title: tr("Internet yöq"), line: tr("Mac heç qaysi tarmoqqa ulanmagan")) }
        let now = BarWords(title: BarText.speed(n.down + n.up), line: n.security == .open ? tr("Bu Wi‑Fi himoyasiz") : n.security == .old ? tr("Bu Wi‑Fi himoyasi eskirgan") : tr("Internet"))
        if isAll { return now }
        func bits(_ b: Double) -> String { let p = BarText.bits(b); return p.number + " " + p.unit }
        let start: @MainActor @Sendable () -> Void = { [weak self] in self?.measureSpeed() }
        let cost = tr("Bir neça yuz MB yuklaydi")
        switch speed {
        case .unknown: return BarWords(title: now.title, line: now.line, deeds: [BarDeed(BarText.measureSpeed, help: cost, run: start)])
        case .measuring(let run):
            let way = BarText.name(run.way)
            return BarWords(title: BarText.arrow(run.way) + bits(live), line: run.left(at: self.now).map { tr("\(way), yana \($0) soniya") } ?? way, deeds: [BarDeed(tr("Töxtatiş"), isSoft: true) { [weak self] in self?.stopMeasuring() }])
        case .known(let s): return BarWords(title: BarText.arrow(.down) + (s.up.map { BarText.bits(s.down).number + "  " + BarText.arrow(.up) + bits($0) } ?? bits(s.down)), line: s.delay.map { tr("Keçikiş \(Int($0.rounded())) ms") } ?? tr("Internet"), deeds: [BarDeed(tr("Qayta ölçaş"), help: cost, run: start)])
        case .failed: return BarWords(title: tr("Ölçab bölmadi"), line: tr("Internet ulanganini tekşiring"), deeds: [BarDeed(tr("Qayta ölçaş"), help: cost, run: start)])
        }
    }

    private var diskWords: BarWords {
        guard let d = disk else { return BarWords(title: tr("Qarayapman")) }
        let free = tr("\(Format.size(d.free)) böş")
        if isAll {
            if stretch == .week { return day.flatMap { week.indices.contains($0) ? week[$0] : nil }.map { BarWords(title: tr("\(Format.size($0.free)) böş"), line: BarText.daysAgo(DiskHistory.day() - $0.day)) } ?? BarWords(title: free, line: BarText.fills(forecast)) }
            return BarWords(title: vitals == nil ? BarText.none : BarText.speed(lately?.second.disk ?? 0), line: tr("Disk bilan almaşinyapti"))
        }
        var w = BarWords(title: free, line: BarText.fills(forecast))
        if picksTrash {
            w.deeds = waiting > 0 ? [BarDeed(tr("\(Format.size(waiting)) böşatiş…")) { BarControl.openMain("trash") }] : [BarDeed(tr("Savatni oçiş")) { BarControl.openTrash() }]
            if let trash { (w.title, w.line) = trash > 0 ? (tr("Savatda \(Format.size(trash))"), waiting > 0 ? tr("Şundan \(Format.size(waiting)) ni Cubeam köçirgan") : free) : (tr("Savat böş"), free) }
        } else { w.deeds = [BarDeed(junk == nil ? tr("Tekşiriş") : tr("Tozalaş")) { BarControl.openMain("check") }] }
        return w
    }

    private var battery: BarWords {
        guard let b = vitals?.battery else { return BarWords(title: gadgets.isEmpty ? tr("Qurilma yöq") : tr("\(gadgets.count) ta qurilma"), line: tr("Ulangan qurilmalar")) }
        if isAll { return BarWords(title: vitals?.sensors.watts.map(BarText.watts) ?? "\(b.charge)%", line: b.isCharging ? tr("Quvvat olyapti") : tr("Mac yeyayotgan quvvat")) }
        var w = BarWords(title: "\(b.charge)%", line: BarText.battery(b))
        if let until = awakeUntil { w.line = BarText.holding(until); return w }
        let all = wakers
        if all.count == 1, let one = all.first {
            w.line = tr("\(program(one).map(BarText.name) ?? one.name) Macʼni uxlatmayapti")
            if let p = program(one) { w.deeds = [BarDeed(tr("\(BarText.name(p))ni yopiş")) { [weak self] in self?.quit(p) }] }
        } else if all.count > 1 {
            w.line = tr("\(all.count) ta ilova Macʼni uxlatmayapti")
            w.deeds = [BarDeed(tr("Köriş")) { [weak self] in self?.go(.battery, all: true) }]
        }
        return w
    }
    private var wakers: [Waker] { vitals?.wakers ?? [] }
    private func program(_ w: Waker) -> Program? { vitals?.programs.first { $0.id.pid == w.pid }.flatMap(running) }

    // MARK: The cube

    /// Up to three idle ones have a piece each, the rest share the fourth.
    private var bunches: [[Idler]] {
        let all = closed ?? idle
        return all.count > 4 ? all.prefix(3).map { [$0] } + [Array(all.dropFirst(3))] : all.map { [$0] }
    }
    private var charged: [Gadget] {
        let all = gadgets.filter { $0.kind != .disk }.sorted { ($0.charge ?? 200, $0.id) < ($1.charge ?? 200, $1.id) }
        return Array(all.prefix(4))
    }

    /// One of the four on the cube of the Mac: it stands open as wide as it is busy.
    private func quarter(_ p: Page) -> BarCube.Part {
        let isLit = headline.page == p && headline.isTrouble
        func share(_ x: Double) -> Float { Float(min(1, max(0.05, x))) }
        switch p {
        case .processor: return BarCube.Part(id: "cpu", sign: .processor, gap: share(load), isLit: isLit)
        case .memory:
            let used = vitals.map { Double($0.memory.used) / Double(max(1, $0.memory.total)) } ?? 0
            return BarCube.Part(id: "mem", sign: .memory, gap: share(used * 0.7), isLit: isLit)
        case .network:
            let n = vitals?.network, flow = (n?.down ?? 0) + (n?.up ?? 0)
            return BarCube.Part(id: "net", sign: .wifi, gap: n.map { $0.link == .none } == true ? 0 : share(flow / 6e6), isLit: isLit)
        default:
            let hasBattery = vitals == nil || vitals?.battery != nil
            return BarCube.Part(id: "bat", sign: hasBattery ? .battery : .headphones, gap: share((vitals?.sensors.watts ?? 6) / 22), isLit: isLit)
        }
    }

    var cube: BarCube {
        var c = BarCube(page: page?.rawValue ?? "mac", from: from)
        let v = vitals
        switch page {
        case nil:
            c.parts = Self.seats.indices.compactMap { seat in Self.seats.firstIndex(of: seat) }.map { quarter(sides[$0]) }
            c.tank = Float(used)
            (c.y, c.width) = (196, 211)
        case .memory:
            let m = v?.memory
            c.parts = bunches.map { b in
                let isGone = closed != nil && !b.contains { i in idle.contains { $0.id == i.id } }, sum = b.reduce(0) { $0 + $1.memory }
                return .init(id: "\(b[0].id.pid)", sign: nil, gap: isGone ? 0 : max(0.08, Float(min(1, Double(sum) / 3.2e9))), isLit: !isGone && !b.allSatisfy { kept.contains($0.id) })
            }
            if c.parts.isEmpty { c.tank = m.map { Float(Double($0.used) / Double(max(1, $0.total))) } ?? 0 } else { c.hasBack = true }
            (c.y, c.width) = (184, 195)
        case .network:
            let (down, up) = streams
            // The one that is through carries a tick until the other is through as well.
            c.parts = [.init(id: "down", sign: isThrough ? .check : .down, gap: down, isLit: step(.down) == .now), .init(id: "up", sign: .up, gap: up, isLit: step(.up) == .now)]
            (c.y, c.width) = (156, 205)
        case .disk:
            func share(_ bytes: Int64?, unknown: Float, _ low: Float, _ more: Float) -> Float {
                guard let bytes else { return unknown }
                return bytes > 0 ? low + more * Float(min(1, Double(bytes) / 20e9)) : 0
            }
            c.parts = [BarCube.Part(id: "junk", sign: .crossed, gap: share(junk?.bytes, unknown: 0.2, 0.35, 0.4), isLit: !picksTrash), BarCube.Part(id: "trash", sign: .bin, gap: share(trash, unknown: 0.1, 0.2, 0.3), isLit: picksTrash)]
            c.tank = Float(used)
            (c.y, c.width) = (180, 205)
        case .battery:
            c.parts = charged.map { .init(id: $0.id, sign: BarText.sign($0.kind), gap: Float($0.charge ?? 30) / 100, isLit: $0.isLow) }
            c.tank = v?.battery.map { Float($0.charge) / 100 }
            (c.y, c.width) = (178, 205)
        default: break
        }
        return c
    }
    /// Where a direction stands in the test that is going on.
    private func step(_ way: SpeedTest.Way) -> SpeedTest.Run.Step? { if case .measuring(let run) = speed { run.step(way) } else { nil } }
    private var isThrough: Bool { if case .done? = step(.down) { true } else { false } }
    /// How wide the two streams stand open. While the speed is measured the scale is that of a fast line, and the direction that waits for its turn is shut.
    private var streams: (Float, Float) {
        guard let n = vitals?.network, n.link != .none else { return (0, 0) }
        func gap(_ v: Double, _ full: Double) -> Float { Float(min(1, max(0.02, v / full))) }
        func gap(_ way: SpeedTest.Way) -> Float { switch step(way) { case .now: max(0.16, gap(live, 240e6)); case .done(let b): gap(b, 240e6); case .next, nil: 0 } }
        if case .known(let s) = speed, page == .network { return (gap(s.down, 240e6), s.up.map { gap($0, 240e6) } ?? 0) }
        return isMeasuring ? (gap(.down), gap(.up)) : (gap(n.down, 9e6), gap(n.up, 30e6))
    }

    func name(of spot: InsideFacts.Spot) -> BarName? {
        guard page != nil else {
            guard let p = page(of: spot) else { return nil }
            let isLit = Measure(p) == thinMeasure
            let value: String = switch p {
            case .processor: BarText.percent(load)
            case .memory: vitals.map { Format.memory($0.memory.used) } ?? BarText.none
            case .network: vitals.map { $0.network.link == .none ? BarText.no : BarText.speed($0.network.down + $0.network.up) } ?? BarText.none
            case .disk: disk.map { tr("\(Format.size($0.free)) böş") } ?? BarText.none
            default: vitals.map { v in v.battery.map { "\($0.charge)%" } ?? tr("\(gadgets.count) ta") } ?? BarText.none
            }
            let title = p == .battery && vitals != nil && vitals?.battery == nil ? tr("Qurilmalar") : BarText.title(p)
            return BarName(title: title, value: value, isLit: isLit) { [weak self] in self?.go(p) }
        }
        switch (page, spot) {
        case (.memory, .part(let i)):
            guard bunches.indices.contains(i) else { return nil }
            let b = bunches[i], sum = Format.memory(b.reduce(0) { $0 + $1.memory }), title = b.count == 1 ? BarText.name(b[0]) : tr("Boşqa \(b.count) ta")
            if closed != nil, !b.contains(where: { i in idle.contains { $0.id == i.id } }) { return BarName(title: title, value: tr("Yopildi")) }
            let isOn = !b.allSatisfy { kept.contains($0.id) }
            return BarName(title: title, value: sum, tick: isOn, isLit: isOn) { [weak self] in self?.toggle(b) }
        case (.memory, .rest):
            let m = vitals?.memory.used ?? 0, spare = idle.reduce(0) { $0 + $1.memory }
            return BarName(title: tr("Işlayotganlari"), value: Format.memory(max(0, m - spare)))
        case (.memory, .tank): return BarName(title: tr("Band"), value: Format.memory(vitals?.memory.used ?? 0))
        case (.network, .part(let i)):
            let n = vitals?.network, way: SpeedTest.Way = i == 0 ? .down : .up
            func bits(_ b: Double?) -> String { b.map { let p = BarText.bits($0); return p.number + " " + p.unit } ?? BarText.none }
            var name = BarName(title: BarText.name(way), value: n.map { BarText.speed(i == 0 ? $0.down : $0.up) } ?? BarText.none, isFigure: true)
            if case .known(let s) = speed { name.value = bits(i == 0 ? s.down : s.up) }
            // Its number is the large one above.
            switch step(way) {
            case .now: (name.value, name.isLit) = (tr("Ölçanyapti"), true)
            case .next: name.value = tr("Navbatda")
            case .done(let b): name.value = bits(b)
            case nil: break
            }
            return name
        case (.disk, .part(0)):
            return BarName(title: tr("Ortiqça"), value: junk.map { $0.bytes > 0 ? Format.size($0.bytes) : tr("Toza") } ?? tr("Tekşirilmagan"), isLit: !picksTrash) { [weak self] in self?.picksTrash = false }
        case (.disk, .part):
            return BarName(title: tr("Savat"), value: trash.map { $0 > 0 ? Format.size($0) : tr("Böş") } ?? BarText.none, isLit: picksTrash) { [weak self] in self?.picksTrash = true }
        case (.disk, .tank): return BarName(title: tr("Disk"), value: disk.map { Format.size($0.total) } ?? BarText.none)
        case (.battery, .part(let i)):
            guard charged.indices.contains(i) else { return nil }
            let g = charged[i]
            return BarName(title: BarText.short(g), value: BarText.charge(g), isLit: g.isLow)
        case (.battery, .tank): return BarName(title: "Mac", value: "\(vitals?.battery?.charge ?? 0)%")
        default: return nil
        }
    }

    // MARK: Small facts

    var cells: [BarCell] {
        guard let v = vitals, pin == nil else { return [] }
        switch page {
        case .processor:
            var out: [BarCell] = []
            let isHot = v.thermal.rawValue >= ProcessInfo.ThermalState.serious.rawValue, up = v.booted.map { BarCell(name: tr("Öçmay işlagani"), value: BarText.span(-$0.timeIntervalSinceNow)) }
            if let t = v.sensors.chip { out.append(BarCell(name: tr("Harorat"), value: BarText.degrees(t), isBad: isHot, help: isHot ? tr("Mac qizigan, özini sekinlaştirdi") : "")) }
            if !v.sensors.fans.isEmpty { out.append(BarCell(name: tr("Ventilyator"), value: BarText.fans(v.sensors.fans))) }
            if isForDeveloper {
                let n = v.benches.count
                out.append(BarCell(name: tr("Loyihalar"), value: n + v.listeners.count == 0 ? BarText.no : "\(n > 0 ? n : v.listeners.count)", kind: .go, isBad: !forgotten.isEmpty) { [weak self] in self?.go(.projects) })
            } else if let up { out.append(up) }
            out.append(BarCell(name: tr("Yadrolar"), kind: .cores))
            if let w = v.sensors.watts { out.append(BarCell(name: tr("Quvvat sarfi"), value: BarText.watts(w))) }
            if isForDeveloper, let up { out.append(up) }
            return out
        case .memory:
            let m = v.memory
            // With somebody to close, the cube and its names say it all.
            guard isAll else { return idle.isEmpty && closed == nil ? [BarCell(name: tr("Ilovalar"), value: Format.memory(m.apps)), BarCell(name: "macOS", value: Format.memory(m.wired)), BarCell(name: tr("Zaxira"), value: Format.memory(m.cached), help: tr("Kerak bölsa özi böşaydi")), BarCell(name: tr("Holati"), value: BarText.pressure(m.strain), isBad: m.strain != .calm)] : [] }
            return [BarCell(name: tr("Ilovalar"), value: Format.memory(m.apps)), BarCell(name: "macOS", value: Format.memory(m.wired)), BarCell(name: tr("Siqilgan"), value: Format.memory(m.compressed)),
                    BarCell(name: tr("Zaxira"), value: Format.memory(m.cached), help: tr("Kerak bölsa özi böşaydi")), BarCell(name: tr("Diskka ötgani"), value: m.swap > 0 ? Format.memory(m.swap) : BarText.no, isBad: m.swap > m.total / 2, help: tr("Xotiraga siğmagani")),
                    BarCell(name: tr("Holati"), value: BarText.pressure(m.strain), isBad: m.strain != .calm)]
        case .network: return net(v.network)
        case .disk: return isAll ? diskFacts(v) : diskCells
        case .battery:
            guard isAll else { return [BarCell(name: tr("Mac uxlamasin"), kind: .awake)] }
            guard let b = v.battery else { return [] }
            var out: [BarCell] = []
            if let h = slow?.health, let c = h.capacity { out.append(BarCell(name: tr("Siğim"), value: "\(c)%", isBad: h.needsService, help: h.needsService ? tr("macOS almaştirişni maslahat beryapti") : tr("Yangisiga nisbatan"))) }
            if let c = b.cycles { out.append(BarCell(name: tr("Sikl"), value: "\(c)", help: tr("Neça marta töla zaryadlangani"))) }
            if let t = v.sensors.battery { out.append(BarCell(name: tr("Harorat"), value: BarText.degrees(t), isBad: t >= 45)) }
            if let w = b.watts { out.append(BarCell(name: w > 0 ? tr("Kirayotgani") : tr("Çiqayotgani"), value: BarText.watts(w))) }
            if let a = b.adapterWatts { out.append(BarCell(name: tr("Zaryadlagiç"), value: BarText.watts(Double(a)))) }
            out = Array(out.prefix(5))
            out.append(BarCell(name: tr("Quvvatni tejaş"), value: v.lowPower ? tr("Yoqilgan") : tr("Öçiq"), kind: .go, help: tr("Tizim sozlamasini oçiş")) { BarControl.openSettings(.battery) })
            return out
        default: return []
        }
    }

    private func net(_ n: NetworkState) -> [BarCell] {
        func copied(_ name: String, _ value: String?) -> BarCell { guard let value else { return BarCell(name: name, value: BarText.none) }
            return BarCell(name: name, value: value, kind: .copy) { [weak self] in self?.copy(value) }
        }
        guard isAll else {
            var out = [copied(tr("Lokal IP"), n.address)]
            switch outside {
            case .known(let a): out.append(copied(tr("Taşqi IP"), a))
            case .asking: out.append(BarCell(name: tr("Taşqi IP"), value: "…"))
            case .unknown, .failed: out.append(BarCell(name: tr("Taşqi IP"), value: BarText.none))
            }
            if n.link == .cable { out.append(BarCell(name: tr("Ulaniş"), value: tr("Kabel"))) } else {
                out.append(BarCell(name: "Wi‑Fi", value: isJoining ? tr("Ulanyapti…") : n.link == .wifi ? wifiName ?? tr("Ulangan") : BarText.no, kind: .again, help: tr("Qayta ulaş")) { [weak self] in self?.askRejoin() })
            }
            out.append(BarCell(name: "VPN", value: n.hasTunnel ? tr("Yoqilgan") : BarText.no))
            return out
        }
        var out = [copied(tr("Router"), n.router), copied("DNS", n.names.first)]
        out.append(BarCell(name: tr("Aloqa"), value: n.rate.map { tr("\(String(Int($0))) Mbit/s") } ?? BarText.link(n)))
        if let s = n.signal { out.append(BarCell(name: tr("Signal"), value: s > 0.66 ? tr("Kuçli") : s > 0.33 ? tr("Örtaça") : tr("Kuçsiz"), isBad: s <= 0.33)) }
        if n.link == .wifi { out.append(BarCell(name: tr("Himoya"), value: n.security == .open ? BarText.no : n.securityName ?? BarText.none, isBad: n.security == .open || n.security == .old, help: BarText.protection(n))) }
        if let on = slow?.firewall { out.append(BarCell(name: tr("Himoya devori"), value: on ? tr("Yoqilgan") : tr("Öçiq"), kind: .go, isBad: !on, help: tr("Begona kompyuterlardan keladigan ulanişlarni tösadi")) { BarControl.openSettings(.firewall) }) }
        return out
    }

    private var diskCells: [BarCell] {
        let map = BarCell(name: tr("Disk xaritasi"), value: tr("Oçiş"), kind: .deed) { BarControl.openMain("map") }, story = BarCell(name: tr("Disk tarixi"), value: tr("Oçiş"), kind: .deed) { BarControl.openMain("history") }
        let disks = gadgets.filter { $0.kind == .disk }.prefix(3).map { g in
            let isLeaving = leaving.contains(g.id), free = g.space.map { ", " + tr("\(Format.size($0.free)) böş") } ?? ""
            var cell = BarCell(name: g.name + free, value: isLeaving ? tr("Uzilmoqda") : tr("Uziş"), kind: isLeaving ? .fact : .deed)
            if let v = g.volume { cell.also = [BarDeed(tr("Finderda oçiş")) { NSWorkspace.shared.open(v) }] }
            if !isLeaving { cell.run = { [weak self] in self?.eject(g) } }
            return cell
        }
        return switch disks.count { case 0: [map, story]; case 1: disks + [map]; case 2: disks + [map, story]; default: disks + [map] }
    }
    private func diskFacts(_ v: Vitals) -> [BarCell] {
        var out: [BarCell] = []
        if let h = slow?.drive {
            out += [BarCell(name: tr("Yozilgan"), value: Format.size(h.written), help: tr("Şu paytgaça diskka yozilgani")), BarCell(name: tr("Eskirgan"), value: "\(h.worn)%", isBad: h.worn >= 90, help: tr("Disk umridan işlatilgani"))]
            if let t = v.sensors.drive { out.append(BarCell(name: tr("Harorat"), value: BarText.degrees(t))) }
            out.append(BarCell(name: tr("Holati"), value: h.warns ? tr("Nusxa oling") : tr("Soğlom"), isBad: h.warns))
        }
        if pile > 0 { out.append(BarCell(name: tr("Nusxalar"), value: Format.size(pile), kind: .go, help: tr("Keraksiz loyiha nusxalari")) { BarControl.openMain("check") }) }
        out.append(BarCell(name: tr("Disk tarixi"), value: tr("Oçiş"), kind: .deed) { BarControl.openMain("history") })
        return out
    }

    // MARK: Everybody at work

    private func closing(_ p: Program?) -> (@MainActor () -> Void)? {
        guard let p else { return nil }
        return { [weak self] in self?.quit(p) }
    }

    var rows: [BarRow] {
        guard let v = vitals else { return [] }
        if page == .projects { return projects(v) }
        guard isAll else { return [] }
        if stretch == .week, page == .disk {
            let top = growers.prefix(4), most = Double(max(1, top.map(\.net).max() ?? 1))
            return top.map { g in BarRow(id: g.owner.word, icon: .symbol(BarText.symbol(g.owner)), name: HistoryText.name(g.owner), value: HistoryText.added(g.net), share: Double(g.net) / most, open: { BarControl.openMain("history") }) }
        }
        let m = measure, room = pin == nil ? 4 : 5
        var out: [BarRow] = []
        if pin == nil, page == .battery {
            out = wakers.prefix(2).map { w in
                let p = program(w)
                return BarRow(id: "waker-\(w.pid)", icon: p.map(BarRow.Icon.program) ?? .symbol("moon.zzz"), name: p.map(BarText.name) ?? w.name, detail: w.keepsScreen ? tr("ekranni ham öçirmayapti") : tr("uxlatmayapti"), value: BarText.span(-w.since.timeIntervalSinceNow),
                              close: closing(p))
            }
        }
        let isPower = m == .power && pin == nil && v.programs.contains { $0.power > 0.05 }
        let all = isPower ? v.programs.filter { $0.power > 0.05 }.sorted { $0.power > $1.power } : ((pin == nil ? lately : past)?.busiest(by: m.weight) ?? []).filter { pin != nil || !$0.canClose || running($0) != nil }
        let list = all.prefix(room - out.count), first = list.first.map { isPower ? $0.power : m.weight($0) } ?? 0, scale = max(isPower ? 4 : m.scale, first)
        out += list.map { p in
            let now = running(p)
            var detail = p.inside
            if m == .memory, p.grown > 200_000_000 { detail.append(tr("bir daqiqada +\(Format.memory(p.grown))")) }
            if pin != nil, now == nil, p.canClose { detail.append(tr("hozir yopiq")) }
            return BarRow(id: "program-\(p.id.pid)", icon: .program(p), name: BarText.name(p), detail: detail.joined(separator: ", "), value: isPower ? BarText.watts(p.power) : m.text(p), share: (isPower ? p.power : m.weight(p)) / scale,
                          close: closing(now))
        }
        return out
    }

    /// Every project with what runs in it, and the ports that stand open.
    private func projects(_ v: Vitals) -> [BarRow] {
        var out: [BarRow] = []
        for b in v.benches {
            let isOpen = opened.contains(b.id)
            var row = BarRow(id: "bench-" + b.id, icon: .symbol(b.tools.isEmpty ? "shippingbox" : isOpen ? "chevron.down" : "chevron.right"), name: BarText.name(b), detail: BarText.detail(b) ?? "", value: Format.memory(b.memory))
            if !b.tools.isEmpty { row.open = { [weak self] in if isOpen { self?.opened.remove(b.id) } else { self?.opened.insert(b.id) } } }
            out.append(row)
            guard isOpen else { continue }
            out += b.tools.map { part in
                let canStop = !part.heads.isEmpty && ![.shell, .other, .docker].contains(part.tool)
                var row = BarRow(id: "part-\(b.id)-\(part.tool.rawValue)", icon: .none, name: BarText.name(part), value: Format.memory(part.memory), isInside: true, word: tr("Töxtatiş"))
                if canStop { row.close = { [weak self] in self?.ask(end: part, of: b) } }
                return row
            }
        }
        out += v.listeners.map { l in
            var row = BarRow(id: "port-" + l.id, icon: .port(l.port), name: [BarText.name(l), l.project].compactMap(\.self).joined(separator: ", "), detail: BarText.detail(l), value: "", isWarning: l.isForgotten(), word: tr("Töxtatiş"))
            if l.tool != .docker { row.close = { [weak self] in self?.ask(stop: [l]) } }
            if l.tool != .docker, l.tool != .database { row.open = { NSWorkspace.shared.open(URL(string: "http://localhost:\(l.port)")!) } }
            return row
        }
        return out
    }
}

extension Matter {
    /// The part of the Mac it is about.
    var page: BarModel.Page? {
        switch self {
        case .busy: .processor
        case .froze(let f): Measure(f.moment).page
        case .idle: .memory
        case .low: .battery
        case .fine: nil
        case .ill(let d):
            switch d.cause {
            case .fine: nil
            case .memory: .memory
            case .disk, .filling: .disk
            case .heat, .processor, .housekeeping: .processor
            case .lowPower: .battery
            }
        }
    }
}
