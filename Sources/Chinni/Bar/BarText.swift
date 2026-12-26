import ChinniCore
import Foundation

/// Every word the menu bar puts together from figures, in one place.
@MainActor enum BarText {
    nonisolated static let none = "–"
    static var no: String { tr("Yöq") }

    // MARK: Figures

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
    static func degrees(_ t: Double) -> String { "\(Int(t.rounded()))°" }
    static func watts(_ w: Double) -> String { abs(w).formatted(.number.precision(.fractionLength(0...1)).locale(Format.locale)) + "\u{00A0}" + tr("W") }
    static func speedParts(_ bytes: Double) -> (number: String, unit: String) {
        let p = Format.parts(bytes < 1000 ? 0 : Int64(bytes))
        return bytes < 1000 ? ("0", tr("\(Language.current.sizeUnits[1])/s")) : (p.number, tr("\(p.unit)/s"))
    }
    static func speed(_ bytes: Double) -> String { let p = speedParts(bytes); return "\(p.number)\u{00A0}\(p.unit)" }
    static func bits(_ b: Double) -> (number: String, unit: String) {
        ((b / 1e6).formatted(.number.precision(.fractionLength(0...(b < 10e6 ? 1 : 0))).locale(Format.locale)), tr("Mbit/s"))
    }
    static func cores(_ cpu: Double) -> String { cpu.formatted(.number.precision(.fractionLength(cpu < 10 ? 1 : 0)).locale(Format.locale)) }

    /// "3 kun", "5 soat", "12 daqiqa".
    static func span(_ seconds: TimeInterval) -> String {
        let m = Int(max(0, seconds) / 60)
        if m < 1 { return tr("1 daqiqadan kam") }
        if m < 60 { return tr("\(m) daqiqa") }
        return m < 48 * 60 ? tr("\(m / 60) soat") : tr("\(m / 1440) kun")
    }
    static func clock(_ minutes: Int) -> String {
        minutes < 60 ? tr("\(minutes) daqiqa") : minutes % 60 == 0 ? tr("\(minutes / 60) soat") : tr("\(minutes / 60) soat \(minutes % 60) daqiqa")
    }
    private static func inDays(_ d: Int) -> String {
        d < 1 ? tr("bugun töladi") : d < 14 ? tr("\(d) kunda töladi") : d < 60 ? tr("\(d / 7) haftada töladi") : tr("\(d / 30) oyda töladi")
    }

    // MARK: Names

    static func name(_ p: Program) -> String {
        if p.name == "claude" { return Tool.claude.title }
        switch p.name {
        case "limactl", "com.docker.backend", "com.apple.Virtualization.VirtualMachine": return "Docker"
        case "WindowServer": return tr("Ekran xizmati")
        case "kernel_task": return tr("macOS özi")
        case "launchd": return tr("macOS xizmatlari")
        default: break
        }
        switch Diagnosis.chore(p.name) {
        case .spotlight: return "Spotlight"
        case .backup: return "Time Machine"
        case .photos: return tr("Suratlar tahlili")
        case .update: return tr("macOS yangilanişi")
        case .cloud: return "iCloud"
        case nil: break
        }
        if let tool = p.tool, tool != .other, p.bundle.isEmpty { return name(tool) }
        return p.name
    }
    static func name(_ t: Tool) -> String { t == .database ? tr("Baza") : t.title }
    static func name(_ part: Bench.Part) -> String {
        let n = part.tool == .other ? tr("Boşqalar") : name(part.tool)
        return part.count > 1 ? "\(n) × \(part.count)" : n
    }
    static func name(_ b: Bench) -> String {
        switch b.folder {
        case Bench.simulators: tr("Simulyatorlar")
        case Bench.containers: "Docker"
        default: b.name
        }
    }
    static func name(_ l: Listener) -> String { l.tool == .other ? l.name : name(l.tool) }

    static func title(_ p: BarModel.Page) -> String {
        switch p {
        case .disk: tr("Disk")
        case .memory: tr("Xotira")
        case .processor: tr("Protsessor")
        case .battery: tr("Batareya")
        case .network: tr("Tarmoq")
        case .work: tr("Loyihalar")
        case .awake: tr("Mac uxlaşiga xalaqit")
        case .gadgets: tr("Ulangan qurilmalar")
        case .settings: tr("Sozlamalar")
        }
    }
    static func symbol(_ p: BarModel.Page) -> String {
        switch p {
        case .disk: "internaldrive"
        case .memory: "memorychip"
        case .processor: "cpu"
        case .battery: "battery.75percent"
        case .network: "wifi"
        case .work: "folder"
        case .awake: "moon.zzz"
        case .gadgets: "headphones"
        case .settings: "slider.horizontal.3"
        }
    }
    static func symbol(_ l: BarModel.Line) -> String {
        switch l {
        case .awake: symbol(BarModel.Page.awake)
        case .ports: "point.3.connected.trianglepath.dotted"
        case .gadgets: symbol(BarModel.Page.gadgets)
        case .trash: "trash"
        }
    }
    static func title(_ l: BarModel.Line) -> String {
        switch l {
        case .awake: title(BarModel.Page.awake)
        case .ports: tr("Oçiq portlar")
        case .gadgets: title(BarModel.Page.gadgets)
        case .trash: tr("Savat")
        }
    }
    static func short(_ b: BarModel.Beside) -> String {
        switch b {
        case .space: tr("Böş joy")
        case .load: tr("Protsessor")
        case .heat: tr("Harorat")
        case .none: tr("Faqat lagan")
        }
    }
    static func title(_ b: BarModel.Beside) -> String {
        switch b {
        case .space: tr("Diskdagi böş joy")
        case .load: tr("Protsessor yuklamasi")
        case .heat: tr("Çip harorati")
        case .none: tr("Heç narsa, faqat lagan")
        }
    }

    // MARK: The one sentence

    /// `m` as the card shows it, so that both use the same word.
    static func title(_ d: Diagnosis?, _ m: MemoryState?) -> String {
        switch d?.cause {
        case nil: tr("Qarayapman")
        case .fine: tr("Hammasi joyida")
        case .memory: m?.strain == .critical ? tr("Xotira yetişmayapti") : tr("Xotira kam qoldi")
        case .heat: tr("Mac qizib ketgan")
        case .disk: tr("Diskda joy qolmadi")
        case .processor: tr("Protsessor töla band")
        case .housekeeping: tr("macOS özi işlayapti")
        case .lowPower: tr("Quvvat tejalyapti")
        case .filling(let days, _): Watch.title(filling: days)
        }
    }
    static func reason(_ d: Diagnosis?, _ v: Vitals?, grower: DiskSum? = nil) -> String {
        guard let d, let v else { return tr("Bir soniya.") }
        let who: String? = switch d.step {
        case .stop(let l): tr("\(l.count) ta unutilgan server")
        case .look(let b): b.folder.hasPrefix("/") ? tr("\(b.name) loyihasi") : name(b)
        default: d.culprit.map(name)
        }
        switch d.cause {
        case .fine: return tr("Mac yengil işlayapti, heç narsa qiliş şart emas.")
        case .memory:
            let moved = v.memory.swap > 1_000_000_000 ? tr("\(Format.memory(v.memory.swap)) sekin diskka köçirilgan.") : tr("Ilovalar joy talaşyapti.")
            guard let who else { return moved }
            if case .stop = d.step { return tr("\(moved) \(who) joyni bekorga band qilib turibdi.") }
            return tr("\(moved) Eng köp olgani: \(who).")
        case .heat: return who.map { tr("Sovuş uçun sekinlaşdi. Eng band qilgani: \($0).") } ?? tr("Sovuş uçun sekinlaşdi.")
        case .disk: return tr("Atigi \(Format.size(v.disk?.free ?? 0)) böş. macOSʼning öziga ham joy yetmayapti.")
        case .processor:
            guard let who else { return tr("Boşqa işlar navbat kutib turibdi.") }
            let load: Double = if case .look(let b) = d.step { b.cpu } else { d.culprit?.cpu ?? 0 }
            return tr("Eng köp olgani: \(who), \(percent(load / Double(max(1, v.load.cores.count)))).")
        case .housekeeping(let c):
            return switch c {
            case .spotlight: tr("Spotlight fayllarni qidiruvga tayyorlayapti. Özi tugaydi, kutiş kifoya.")
            case .backup: tr("Time Machine zaxira nusxa olyapti. Özi tugaydi, kutiş kifoya.")
            case .photos: tr("Suratlar tahlil qilinyapti. Özi tugaydi, kutiş kifoya.")
            case .update: tr("macOS yangilaniş ustida işlayapti. Özi tugaydi, kutiş kifoya.")
            case .cloud: tr("iCloud fayllarni moslayapti. Özi tugaydi, kutiş kifoya.")
            }
        case .filling(_, let perDay): return Watch.text(perDay: perDay, who: grower)
        case .lowPower: return tr("Batareya uzoqroq yetsin deb Mac sekinroq işlayapti.")
        }
    }
    static func step(_ s: Diagnosis.Step) -> String? {
        switch s {
        case .none, .wait: nil
        case .clean: tr("Joy böşatiş")
        case .history: tr("Kim qöşganini köriş")
        case .close(let p): tr("\(name(p))ni yopiş")
        case .stop(let l): l.count == 1 ? tr("Unutilgan dasturni töxtatiş") : tr("\(l.count) ta unutilgan dasturni töxtatiş")
        case .look(let b): b.folder.hasPrefix("/") ? tr("Loyihani köriş") : tr("\(name(b))ni köriş")
        }
    }
    /// The same in one word, for a card. The dots say that a question comes first. Uzbek has room for two where the others do not.
    static func brief(_ s: Diagnosis.Step) -> String? {
        switch s {
        case .none, .wait: nil
        case .clean: Language.current == .uz ? tr("Joy böşatiş") : tr("Böşatiş")
        case .close: tr("Yopiş…")
        case .stop: tr("Töxtatiş…")
        case .history, .look: Language.current == .uz ? tr("Köriş") : tr("Körsatiş")
        }
    }
    static var measureSpeed: String { Language.current == .uz ? tr("Tezlikni ölçaş") : tr("Ölçaş") }

    // MARK: Tiles and rows

    /// A tile says something about itself only when it needs a look; these are the few words for it.
    static func alert(disk d: DiskSpace?, _ f: DiskHistory.Forecast) -> String? {
        if case .fills(let days, _) = f, days < 31 { return days < 1 ? tr("bugun töladi") : days < 14 ? tr("\(days) kun yetadi") : tr("\(days / 7) hafta yetadi") }
        return d?.isTight == true ? tr("joy kam") : nil
    }
    static func alert(_ m: MemoryState) -> String? {
        switch m.strain { case .calm: nil; case .tight: tr("kam qoldi"); case .critical: tr("yetişmayapti") }
    }
    static func alert(processor v: Vitals) -> String? {
        if v.thermal.rawValue >= ProcessInfo.ThermalState.serious.rawValue { return tr("qizigan") }
        return v.load.total >= 0.85 ? tr("töla band") : nil
    }
    static func alert(_ b: BatteryState) -> String? { b.charge <= 15 && !b.isPluggedIn ? tr("tugayapti") : nil }
    static func free(_ unit: String) -> String { tr("\(unit) böş") }
    static func used(_ unit: String) -> String { tr("\(unit) band") }
    static func story(_ f: DiskHistory.Forecast) -> String {
        switch f {
        case .learning(let d): tr("Disk qaçon tölişini aytiş uçun yana \(max(1, d)) kun kuzatişim kerak.")
        case .steady: tr("Oxirgi kunlarda disk sezilarli tölmadi.")
        case .fills(let days, let perDay): tr("Kuniga örtaça \(Format.size(perDay)) qöşilyapti. Şunday ketsa, disk \(inDays(days)).")
        }
    }
    static func pressure(_ p: MemoryState.Pressure) -> String {
        switch p { case .calm: tr("Yetarli"); case .tight: tr("Kam qoldi"); case .critical: tr("Yetişmayapti") }
    }
    static func battery(_ b: BatteryState) -> String {
        if b.isCharging { return b.minutes.map { tr("\(clock($0))da töladi") } ?? tr("Quvvat olyapti") }
        if b.isPluggedIn { return b.isFull ? tr("Töla, tokda") : tr("Tokka ulangan") }
        return b.minutes.map { tr("Yana \(clock($0))") } ?? tr("Batareyada")
    }
    /// "sarfi 11 W, 5 soat yetadi". A second that has passed only knows the first half.
    static func battery(_ b: BatteryState?, watts w: Double?, isPast: Bool) -> String {
        // Whole watts: there is little room, and the tenths change every second.
        let use = w.map { tr("sarfi \(watts($0.rounded()))") }
        guard let b, !isPast else { return use ?? none }
        let rest: String? = b.isCharging ? b.minutes.map { tr("\(span(Double($0) * 60))da töladi") } ?? tr("quvvat olyapti") : b.isPluggedIn ? tr("tokda") : b.minutes.map { tr("\(span(Double($0) * 60)) yetadi") }
        return [use, rest].compactMap(\.self).joined(separator: ", ")
    }
    static func link(_ n: NetworkState) -> String {
        switch n.link {
        case .none: tr("Ulanmagan")
        case .wifi: ["Wi‑Fi", protectionShort(n)].compactMap(\.self).joined(separator: ", ")
        case .cable: tr("Kabel")
        case .other: tr("Ulangan")
        }
    }
    private static func protectionShort(_ n: NetworkState) -> String? {
        switch n.security { case .good: tr("himoyalangan"); case .old: tr("himoyasi eski"); case .open: tr("himoyasiz"); case .unknown: nil }
    }
    static func protection(_ n: NetworkState) -> String {
        switch n.security {
        case .good: tr("Bu Wi‑Fi himoyalangan (\(n.securityName ?? "WPA2")). Parolini bilmagan odam yuborgan narsangizni öqiy olmaydi.")
        case .old: tr("Bu Wi‑Fi himoyasi eskirgan (\(n.securityName ?? "WPA")). Router sozlamasidan WPA2 yoki WPA3 ni tanlang.")
        case .open: tr("Bu Wi‑Fi himoyasiz. Parol va töloqlarni VPN orqali yoki telefon internetida qiling.")
        case .unknown: tr("macOS bu Wi‑Fi himoyasi haqida maʼlumot bermadi.")
        }
    }
    static func work(_ v: Vitals) -> String {
        let s = v.benches.reduce(0) { $0 + $1.sessions }
        return s > 0 ? tr("\(s) ta Claude işlayapti") : tr("Claude işlamayapti")
    }
    static func detail(_ b: Bench) -> String? {
        var out: [String] = []
        if b.sessions > 0 { out.append(tr("\(b.sessions) ta Claude")) }
        if b.worktrees > 0 { out.append(tr("\(b.worktrees) ta nusxa")) }
        // The two heaviest tools say what is going on; a shell or a helper without a name does not.
        out += b.tools.filter { ![.claude, .shell, .other].contains($0.tool) && !(b.folder == Bench.containers && $0.tool == .docker) }.prefix(2).map { name($0.tool) }
        return out.isEmpty ? nil : out.joined(separator: ", ")
    }
    static func detail(_ l: Listener) -> String {
        let open = span(-l.started.timeIntervalSinceNow)
        // What was set up on purpose says so instead of looking abandoned.
        if let site = l.site { return tr("\(site) şu orqali işlaydi") }
        if l.keeper != .nobody { return tr("\(open)dan beri oçiq, Mac bilan yonadi") }
        return l.isUsed ? tr("\(open)dan beri oçiq") : tr("\(open)dan beri oçiq, ulangan heç kim yöq")
    }
    static func awake(_ m: BarModel) -> String {
        if let until = m.awakeUntil { return until == .distantFuture ? tr("Çinni, siz aytgunça") : tr("Çinni, \(time(until)) gaça") }
        guard let all = m.vitals?.wakers else { return none }
        guard let first = all.first else { return tr("Yöq") }
        return all.count == 1 ? first.name : tr("\(all.count) ta ilova")
    }
    static func holding(_ until: Date) -> String { until == .distantFuture ? tr("Mac siz aytgunça uxlamaydi.") : tr("Mac \(time(until)) gaça uxlamaydi.") }
    private static func time(_ d: Date) -> String { d.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).locale(Format.locale)) }
    static func ports(_ v: Vitals?, idle: Int) -> String {
        guard let v else { return none }
        if v.listeners.isEmpty { return tr("Yöq") }
        return idle > 0 ? tr("\(v.listeners.count) ta, \(idle) tasi bekor") : tr("\(v.listeners.count) ta")
    }
    static func gadgets(_ g: [Gadget]?) -> String {
        guard let g else { return none }
        guard let first = g.first else { return tr("Yöq") }
        if let low = g.filter({ $0.charge != nil }).min(by: { $0.charge! < $1.charge! }), let c = low.charge { return "\(low.name), \(c)%" }
        return g.count == 1 ? first.name : tr("\(g.count) ta")
    }

    // MARK: The cube

    /// About the piece of the cube under the pointer: the same figure as in the main window.
    @MainActor static func about(_ p: CubePart, _ model: BarModel) -> String {
        switch p {
        case .disk: return model.disk.map { tr("\(Format.size($0.free)) böş") + ". " + tr("Disk hajmi \(Format.size($0.total))") } ?? none
        case .ice, .back: return p.section?.intro.components(separatedBy: ". ").first ?? ""
        default: break
        }
        guard let note = model.note else { return tr("Hali tekşirilmagan") }
        let figure = p == .apps ? tr("\(note.apps) ta ilova") : note.sizes[p].map { $0 > 0 ? Format.size($0) : tr("toza") } ?? tr("Hali tekşirilmagan")
        return figure + ", " + Format.looked(note.at)
    }

    // MARK: Questions before something is stopped

    static func ask(_ p: Program) -> String { tr("\(name(p)) yopilsinmi? Saqlanmagan iş bölsa, ilova özi söraydi.") }
    /// The harsher step, on its button.
    static func brief(_ q: BarModel.Question) -> String { if case .kill = q.work { tr("Majburan töxtatiş…") } else { tr("Majburan yopiş…") } }
    static func askForce(_ p: Program) -> String { tr("\(name(p)) majburan yopilsinmi? Saqlanmagan iş yöqoladi.") }
    /// Chinni erases for good only what it moved there itself, and asks once more in its own window.
    @MainActor static func erase(_ model: BarModel) -> Deed? { model.waiting > 0 ? Deed(tr("\(Format.size(model.waiting)) böşatiş…")) { BarControl.openMain("trash") } : nil }
    static func ask(_ l: [Listener]) -> String {
        guard l.count == 1, let one = l.first else {
            return tr("\(l.count) ta unutilgan server töxtatilsinmi? \(Format.memory(l.reduce(0) { $0 + $1.memory })) böşaydi, kodga tegilmaydi.")
        }
        let what = [name(one), one.project].compactMap(\.self).joined(separator: ", ")
        let loss = one.tool == .database ? tr("Baza töxtatilsinmi? Unga ulangan saytlar işlamay qoladi.")
            : one.site.map { tr("\(what) töxtatilsinmi? \($0) oçilmay qoladi, kodga tegilmaydi.") } ?? tr("\(what) töxtatilsinmi? Sayti oçilmay turadi, kodga tegilmaydi.")
        return switch one.keeper {
        case .nobody: loss
        case .macOS: tr("\(loss) Mac qayta yonganda özi yana yonadi.")
        case .another: tr("\(loss) Uni boşqa dastur yoqqan, özi yana yonişi mumkin.")
        }
    }
    static func ask(_ part: Bench.Part, _ b: Bench) -> String {
        switch part.tool {
        case .claude: tr("\(name(b)) loyihasida Claude töxtatilsinmi? Bajarayotgan işi yarmida qoladi, suhbat özi saqlanadi.")
        case .database: tr("Baza töxtatilsinmi? Unga ulangan saytlar işlamay qoladi.")
        default: tr("\(name(b)) loyihasida \(name(part.tool)) töxtatilsinmi? Bajarayotgan işi yarmida qoladi.")
        }
    }
    static func askSleep(_ v: Vitals?) -> String {
        let s = v?.benches.reduce(0) { $0 + $1.sessions } ?? 0
        return s > 0 ? tr("Mac hozir uxlasinmi? \(s) ta Claude işlayapti, uyğonguniça töxtab turadi.") : tr("Mac hozir uxlasinmi?")
    }
    static func freed(_ memory: Int64) -> String { memory > 50_000_000 ? tr("Tayyor, \(Format.memory(memory)) xotira böşadi") : tr("Tayyor") }

    // MARK: Charts under the pointer

    static func ago(_ d: Date) -> String { secondsAgo(Int(-d.timeIntervalSinceNow)) }
    static func clock(_ d: Date) -> String { d.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).second(.twoDigits).locale(Format.locale)) }
    /// The one who took most of it. Nil when nobody took anything worth naming.
    static func top(_ m: Moment?, _ measure: Measure) -> Program? {
        let least: Double = switch measure { case .processor, .power, .work: 0.05; case .memory: 0; case .disk: 500_000; case .network: 10_000 }
        return m?.busiest(by: measure.weight).first { measure.weight($0) > least }
    }
    /// Above the three programs at the top of the panel.
    static func busy(_ measure: Measure) -> String {
        switch measure {
        case .processor, .power: tr("Protsessorni band qilganlar:")
        case .memory: tr("Xotirani band qilganlar:")
        case .disk: tr("Diskni band qilganlar:")
        case .network: tr("Internetni işlatganlar:")
        case .work: tr("Loyihalarda işlaganlar:")
        }
    }
    static func wasFrozen(_ s: Second) -> String { tr("Mac \(max(1, Int((s.span - 0.5).rounded()))) soniya qotgan edi:") }
    static func held(_ s: Second) -> String { "\(ago(s.at)), \(clock(s.at))" }
    static func froze(_ length: Double) -> String { tr("Mac \(max(1, Int(length.rounded()))) soniya qotdi") }

    /// What happened in that second, in a sentence or two. Nothing when nothing happened.
    static func story(_ m: Moment, _ measure: Measure) -> String? {
        if m.second.isFrozen { return froze(m.second.span - 0.5) + ". " + reason(m) }
        return blame(m) ?? (m.busiest(by: measure.weight).isEmpty ? tr("Oşa paytda hamma dastur tinç edi.") : nil)
    }
    /// Why the Mac stood still.
    static func reason(_ m: Moment) -> String { blame(m) ?? tr("Sababi bu raqamlarda körinmaydi: protsessor ham, xotira ham yetarli edi.") }
    private static func blame(_ m: Moment) -> String? {
        switch m.strain {
        case .processor: m.culprit.map { tr("Protsessorni \(name($0)) band qilgan edi: \(Measure.processor.text($0)).") }
        case .memory: m.culprit.map { p in
            p.grown > 500_000_000 ? tr("Xotira yetmay qoldi. \(name(p)) bir daqiqada yana \(Format.memory(p.grown)) olib qöydi.") : tr("Xotira yetmay qoldi. Eng köpi \(name(p)) da edi: \(Format.memory(p.memory)).")
        }
        case .disk: m.culprit.map { tr("Diskni eng köp \(name($0)) işlatgan edi: \(speed($0.disk)).") }
        case .none: nil
        }
    }
    static func daysAgo(_ n: Int) -> String { n <= 0 ? tr("Bugun") : n == 1 ? tr("Keça") : tr("\(n) kun oldin") }
    static func moment(_ d: DiskHistory.Day, today: Int) -> String { tr("\(daysAgo(today - d.day)): \(Format.size(d.free)) böş") }
    static func secondsAgo(_ s: Int) -> String { s < 2 ? tr("Hozir") : s < 60 ? tr("\(s) soniya oldin") : tr("\(span(Double(s))) oldin") }
}
