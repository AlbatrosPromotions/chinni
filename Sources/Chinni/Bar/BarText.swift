import ChinniCore
import Foundation

/// Every word the menu bar shows, in one place for the translation.
enum BarText {
    static let none = "–"

    // MARK: Figures

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
    static func degrees(_ t: Double) -> String { "\(Int(t.rounded()))°" }
    static func watts(_ w: Double) -> String { "\(abs(w).formatted(.number.precision(.fractionLength(0...1)).locale(Format.locale)))\u{00A0}W" }
    static func speedParts(_ bytes: Double) -> (number: String, unit: String) {
        let p = Format.parts(bytes < 1000 ? 0 : Int64(bytes))
        return bytes < 1000 ? ("0", "KB/s") : (p.number, p.unit + "/s")
    }
    static func speed(_ bytes: Double) -> String { let p = speedParts(bytes); return "\(p.number)\u{00A0}\(p.unit)" }
    static func cores(_ cpu: Double) -> String { cpu.formatted(.number.precision(.fractionLength(cpu < 10 ? 1 : 0)).locale(Format.locale)) }

    /// "3 kun", "5 soat", "12 daqiqa".
    static func span(_ seconds: TimeInterval) -> String {
        let m = Int(max(0, seconds) / 60)
        if m < 1 { return "1 daqiqadan kam" }
        if m < 60 { return "\(m) daqiqa" }
        if m < 48 * 60 { return "\(m / 60) soat" }
        return "\(m / 1440) kun"
    }
    static func clock(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) daqiqa" : minutes % 60 == 0 ? "\(minutes / 60) soat" : "\(minutes / 60) soat \(minutes % 60) daqiqa"
    }
    static func inDays(_ d: Int) -> String { d < 1 ? "bugun" : d < 14 ? "\(d) kunda" : d < 60 ? "\(d / 7) haftada" : "\(d / 30) oyda" }

    // MARK: Names

    static func name(_ p: Program) -> String {
        if p.tool == .claude, p.name == "claude" { return Tool.claude.title }
        switch p.name {
        case "limactl", "com.docker.backend", "com.apple.Virtualization.VirtualMachine": return "Docker"
        case "WindowServer": return "Ekran xizmati"
        case "kernel_task": return "macOS yadrosi"
        case "launchd": return "macOS xizmatlari"
        default: break
        }
        switch Diagnosis.chore(p.name) {
        case .spotlight: return "Spotlight"
        case .backup: return "Time Machine"
        case .photos: return "Suratlar tahlili"
        case .update: return "macOS yangilanişi"
        case .cloud: return "iCloud"
        case nil: break
        }
        if let tool = p.tool, tool != .other, p.bundle.isEmpty { return tool.title }
        return p.name
    }
    static func name(_ b: Bench) -> String {
        switch b.folder {
        case Bench.simulators: "Simulyatorlar"
        case Bench.containers: "Docker"
        default: b.name
        }
    }
    static func name(_ l: Listener) -> String { l.tool == .other ? l.name : l.tool.title }

    // MARK: The one sentence

    static func title(_ d: Diagnosis?) -> String {
        switch d?.cause {
        case nil: "Qarayapman"
        case .fine: "Hammasi joyida"
        case .memory: "Xotira yetişmayapti"
        case .heat: "Mac qizib ketgan"
        case .disk: "Diskda joy qolmadi"
        case .processor: "Protsessor töla band"
        case .housekeeping: "macOS özi işlayapti"
        case .lowPower: "Quvvat tejalyapti"
        }
    }
    static func reason(_ d: Diagnosis?, _ v: Vitals?) -> String {
        guard let d, let v else { return "Bir soniya." }
        let who: String? = switch d.step {
        case .stop(let l): "unutilgan \(l.count == 1 ? "server" : "\(l.count) ta server")"
        case .look(let b): b.folder.hasPrefix("/") ? "\(b.name) loyihasi" : name(b)
        default: d.culprit.map(name)
        }
        switch d.cause {
        case .fine: return "Mac yengil işlayapti, heç narsa qiliş şart emas."
        case .memory:
            let moved = v.memory.swap > 1_000_000_000 ? "\(Format.memory(v.memory.swap)) sekin diskka köçirilgan." : "Ilovalar joy talaşyapti."
            guard let who else { return moved }
            return "\(moved) Eng köp olgani: \(who)."
        case .heat: return "Sovuş uçun sekinlaşdi." + (who.map { " Eng band qilgani: \($0)." } ?? "")
        case .disk: return "Atigi \(Format.size(v.disk?.free ?? 0)) böş. macOSʼning öziga ham joy yetmayapti."
        case .processor:
            guard let who else { return "Hamma yadro band, şuning uçun boşqa işlar kutib turibdi." }
            let load: Double = if case .look(let b) = d.step { b.cpu } else { d.culprit?.cpu ?? 0 }
            return "\(who) \(max(1, v.load.cores.count)) ta yadrodan \(cores(load)) tasini band qilgan."
        case .housekeeping(let c):
            return switch c {
            case .spotlight: "Spotlight fayllarni qidiruvga tayyorlayapti. Özi tugaydi, kutiş kifoya."
            case .backup: "Time Machine zaxira nusxa olyapti. Özi tugaydi, kutiş kifoya."
            case .photos: "Suratlar tahlil qilinyapti. Özi tugaydi, kutiş kifoya."
            case .update: "macOS yangilaniş ustida işlayapti. Özi tugaydi, kutiş kifoya."
            case .cloud: "iCloud fayllarni moslayapti. Özi tugaydi, kutiş kifoya."
            }
        case .lowPower: return "Batareya uzoqroq yetsin deb Mac sekinroq işlayapti."
        }
    }
    static func step(_ s: Diagnosis.Step) -> String? {
        switch s {
        case .none, .wait: nil
        case .clean: "Joy böşatiş"
        case .close(let p): "\(name(p))ni yopiş"
        case .stop(let l): l.count == 1 ? "\(l[0].port)-portni töxtatiş" : "\(l.count) ta serverni töxtatiş"
        case .look: "Loyihalarni köriş"
        }
    }

    // MARK: Tiles

    static func title(_ p: BarModel.Page) -> String {
        switch p {
        case .disk: "Disk"
        case .memory: "Xotira"
        case .processor: "Protsessor"
        case .battery: "Batareya"
        case .network: "Tarmoq"
        case .work: "Loyihalar"
        case .awake: "Uxlatmayotganlar"
        case .gadgets: "Ulangan qurilmalar"
        case .settings: "Sozlamalar"
        }
    }
    static func forecast(_ f: DiskHistory.Forecast) -> String {
        switch f {
        case .learning: "böş joy"
        case .steady: "böş, tölmayapti"
        case .fills(let days, _): "böş, \(inDays(days)) töladi"
        }
    }
    static func story(_ f: DiskHistory.Forecast) -> String {
        switch f {
        case .learning(let d): "Disk qaçon tölişini aytiş uçun yana \(max(1, d)) kun kuzatişim kerak."
        case .steady: "Oxirgi kunlarda disk sezilarli tölmadi."
        case .fills(let days, let perDay): "Kuniga örtaça \(Format.size(perDay)) qöşilyapti. Şunday ketsa, disk \(inDays(days)) töladi."
        }
    }
    static func pressure(_ p: MemoryState.Pressure) -> String {
        switch p { case .calm: "Yetarli"; case .tight: "Siqilgan"; case .critical: "Yetişmayapti" }
    }
    static func battery(_ b: BatteryState) -> String {
        if b.isCharging { return b.minutes.map { "\(clock($0))da töladi" } ?? "Quvvat olyapti" }
        if b.isPluggedIn { return b.isFull ? "Töla, tokda" : "Tokka ulangan" }
        return b.minutes.map { "Yana \(clock($0))" } ?? "Batareyada"
    }
    static func link(_ n: NetworkState) -> String {
        switch n.link {
        case .none: "Ulanmagan"
        case .wifi: ["Wi‑Fi", n.security == .open ? "himoyasiz" : n.securityName].compactMap(\.self).joined(separator: ", ")
        case .cable: "Kabel"
        case .other: "Ulangan"
        }
    }
    static func protection(_ n: NetworkState) -> String {
        switch n.security {
        case .good: "Bu Wi‑Fi himoyalangan (\(n.securityName ?? "WPA2")). Parolini bilmagan odam yuborgan narsangizni öqiy olmaydi."
        case .old: "Bu Wi‑Fi himoyasi eskirgan (\(n.securityName ?? "WPA")). Router sozlamasidan WPA2 yoki WPA3 ni tanlang."
        case .open: "Bu Wi‑Fi himoyasiz. Parol va töloqlarni VPN orqali yoki telefon internetida qiling."
        case .unknown: "macOS bu Wi‑Fi himoyasi haqida maʼlumot bermadi."
        }
    }
    static func work(_ v: Vitals) -> String {
        let s = v.benches.reduce(0) { $0 + $1.sessions }
        return s > 0 ? "\(s) ta Claude işlayapti" : "Claude işlamayapti"
    }
    static func detail(_ b: Bench) -> String? {
        var out: [String] = []
        if b.sessions > 0 { out.append("\(b.sessions) ta Claude") }
        if b.worktrees > 0 { out.append("\(b.worktrees) ta worktree") }
        // The two heaviest tools say what is going on; a shell or a helper without a name does not.
        out += b.tools.filter { ![.claude, .shell, .other].contains($0.tool) && !(b.folder == Bench.containers && $0.tool == .docker) }.prefix(2).map(\.tool.title)
        return out.isEmpty ? nil : out.joined(separator: ", ")
    }
    static func detail(_ l: Listener) -> String {
        let since = "\(span(-l.started.timeIntervalSinceNow))dan beri oçiq"
        return l.isUsed ? since : since + ", ulangan heç kim yöq"
    }

    // MARK: Questions before something is stopped

    static func ask(_ p: Program) -> String { "\(name(p)) yopilsinmi? Saqlanmagan iş bölsa, ilova özi söraydi." }
    static func ask(_ l: [Listener]) -> String {
        guard l.count == 1, let one = l.first else {
            return "\(l.count) ta unutilgan server töxtatilsinmi? \(Format.memory(l.reduce(0) { $0 + $1.memory })) böşaydi, kodga tegilmaydi."
        }
        return one.tool == .database ? "Baza töxtatilsinmi? Unga ulangan saytlar işlamay qoladi."
            : "\([name(one), one.project].compactMap(\.self).joined(separator: ", ")) töxtatilsinmi? Sayti oçilmay turadi, kodga tegilmaydi."
    }
    static func ask(_ part: Bench.Part, _ b: Bench) -> String {
        switch part.tool {
        case .claude: "\(b.name) loyihasidagi \(part.count > 1 ? "Claude suhbatlari" : "Claude") töxtatilsinmi? Bajarayotgan işi yarmida qoladi, suhbat özi saqlanadi."
        case .database: "Baza töxtatilsinmi? Unga ulangan saytlar işlamay qoladi."
        default: "\(name(b)) loyihasidagi \(part.tool.title) töxtatilsinmi? Bajarayotgan işi yarmida qoladi."
        }
    }
    static func askSleep(_ v: Vitals?) -> String {
        let s = v?.benches.reduce(0) { $0 + $1.sessions } ?? 0
        return s > 0 ? "Mac hozir uxlasinmi? \(s) ta Claude işlayapti, uyğonguniça töxtab turadi." : "Mac hozir uxlasinmi?"
    }
    static func freed(_ memory: Int64) -> String { memory > 50_000_000 ? "Tayyor, \(Format.memory(memory)) böşadi" : "Tayyor" }
    static let no = "Yöq"

    // MARK: Charts under the pointer

    static func moment(_ m: BarModel.Moment) -> String {
        let when = -m.at.timeIntervalSinceNow < 60 ? "Hozir" : "\(span(-m.at.timeIntervalSinceNow)) oldin"
        return ["\(when) \(percent(m.load))", m.busiest.map { "eng köp \(name($0))" }].compactMap(\.self).joined(separator: ", ")
    }
    static func moment(_ d: DiskHistory.Day, today: Int) -> String {
        let ago = today - d.day
        return "\(ago == 0 ? "Bugun" : ago == 1 ? "Keça" : "\(ago) kun oldin") \(Format.size(d.free)) böş edi"
    }
    static func bits(_ b: Double) -> (number: String, unit: String) {
        (b / 1e6).formatted(.number.precision(.fractionLength(b < 10e6 ? 1 : 0)).locale(Format.locale)).pair("Mbit/s")
    }
    static func title(_ l: BarModel.Line) -> String {
        switch l {
        case .awake: "Uxlatmayotganlar"
        case .ports: "Oçiq portlar"
        case .gadgets: "Ulangan qurilmalar"
        case .trash: "Savat"
        }
    }
}

private extension String {
    func pair(_ unit: String) -> (number: String, unit: String) { (self, unit) }
}
