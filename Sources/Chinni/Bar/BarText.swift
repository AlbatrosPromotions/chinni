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
    static func name(_ way: SpeedTest.Way) -> String { way == .down ? tr("Yuklab oliş") : tr("Jönatiş") }
    /// The sign of its piece of the cube, before its number.
    static func arrow(_ way: SpeedTest.Way) -> String { way == .down ? "↓\u{2009}" : "↑\u{2009}" }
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
        case .processor: tr("Protsessor")
        case .memory: tr("Xotira")
        case .network: tr("Internet")
        case .disk: tr("Disk")
        case .battery: tr("Batareya")
        case .projects: tr("Loyihalar")
        case .settings: tr("Sozlamalar")
        }
    }
    static func name(_ i: Idler) -> String { switch i { case .app(let p): name(p); case .server(let l): l.project ?? name(l) } }

    /// There is little room beside a piece, so a long name gives way to what the thing is.
    static func short(_ g: Gadget) -> String {
        let kind: String? = switch g.kind {
        case .headphones: tr("Quloqçin")
        case .mouse: tr("Siçqonça")
        case .keyboard: tr("Klaviatura")
        case .trackpad: tr("Trekpad")
        case .phone: tr("Telefon")
        case .disk: tr("Disk")
        case .other: nil
        }
        return g.name.count <= 12 && ![.mouse, .keyboard, .trackpad].contains(g.kind) ? g.name : kind ?? g.name
    }
    static func charge(_ g: Gadget) -> String {
        guard let c = g.charge else { return tr("Ulangan") }
        if let box = g.caseCharge { return "\(c)%\n" + tr("ğilofi \(box)%") }
        return g.isCharging ? "\(c)%\n" + tr("tokda") : "\(c)%"
    }
    static func sign(_ k: Gadget.Kind) -> CubeSign? {
        switch k { case .headphones: .headphones; case .mouse, .trackpad: .mouse; case .keyboard: .keyboard; case .phone: .phone; case .disk, .other: nil }
    }
    static func symbol(_ o: DiskOwner) -> String {
        switch o {
        case .program: "app.dashed"
        case .worktrees: "arrow.triangle.branch"
        case .backups: "iphone"
        case .photos: "photo"
        case .mail: "envelope"
        case .messages: "message"
        case .trash: "trash"
        case .swap: "memorychip"
        case .place, .shared, .system, .small: "folder"
        }
    }
    static func symbol(_ p: BarModel.Page) -> String {
        switch p {
        case .processor: "cpu"
        case .memory: "memorychip"
        case .network: "wifi"
        case .disk: "internaldrive"
        case .battery: "battery.75percent"
        case .projects: "hammer"
        case .settings: "slider.horizontal.3"
        }
    }
    static func title(_ s: BarModel.Stretch) -> String { switch s { case .minutes: tr("5 daqiqa"); case .hour: tr("1 soat"); case .week: tr("1 hafta") } }
    static func fans(_ all: [Double]) -> String {
        guard let top = all.max(), top > 0 else { return tr("Jim") }
        return tr("\(Int(top.rounded()).formatted(.number.locale(Format.locale))) ayl/daq")
    }

    static func short(_ b: BarModel.Beside) -> String {
        switch b {
        case .space: tr("Böş joy")
        case .load: tr("Protsessor")
        case .heat: tr("Harorat")
        case .none: tr("Faqat belgi")
        }
    }
    static func title(_ b: BarModel.Beside) -> String {
        switch b {
        case .space: tr("Diskdagi böş joy")
        case .load: tr("Protsessor yuklamasi")
        case .heat: tr("Çip harorati")
        case .none: tr("Heç narsa, faqat belgi")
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
    /// One short line under the sentence.
    static func line(_ d: Diagnosis, _ v: Vitals?, grower: DiskSum? = nil) -> String {
        let cores = Double(max(1, v?.load.cores.count ?? 1))
        switch d.cause {
        case .fine: return ""
        case .lowPower: return tr("Mac sekinroq işlayapti")
        case .memory:
            switch d.step {
            case .stop(let l): return tr("\(l.count) ta unutilgan server band qilib turibdi")
            case .look(let b): return tr("Eng köpi: \(name(b)), \(Format.memory(b.memory))")
            default: return d.culprit.map { tr("Eng köpi: \(name($0)), \(Format.memory($0.memory))") } ?? ""
            }
        case .heat, .processor:
            if case .look(let b) = d.step { return tr("Eng köpi: \(name(b)), \(percent(b.cpu / cores))") }
            return d.culprit.map { tr("Eng köpi: \(name($0)), \(percent($0.cpu / cores))") } ?? tr("Boşqa işlar navbat kutyapti")
        case .disk: return tr("Atigi \(Format.size(v?.disk?.free ?? 0)) böş")
        case .housekeeping(let c):
            let who = switch c { case .spotlight: "Spotlight"; case .backup: "Time Machine"; case .photos: tr("Suratlar tahlili"); case .update: tr("macOS yangilanişi"); case .cloud: "iCloud" }
            return tr("\(who), özi tugaydi")
        case .filling(_, let perDay): return grower.map { tr("Eng köpi: \(HistoryText.name($0.owner)), haftada \(Format.size($0.net))") } ?? tr("Kuniga örtaça \(Format.size(perDay)) qöşilyapti")
        }
    }
    /// "41 kunda töladi".
    static func fills(_ f: DiskHistory.Forecast) -> String {
        switch f {
        case .learning(let d): tr("Qaçon tölişini \(max(1, d)) kundan keyin aytaman")
        case .steady: tr("Oxirgi kunlarda tölmayapti")
        case .fills(let days, _): { $0.prefix(1).uppercased() + $0.dropFirst() }(inDays(days))
        }
    }
    /// A question and what it would cost, apart.
    static func split(_ text: String) -> (String, String) {
        guard let q = text.firstIndex(of: "?") else { return (text, "") }
        return (String(text[...q]), String(text[text.index(after: q)...]).trimmingCharacters(in: .whitespaces))
    }
    static var measureSpeed: String { Language.current == .uz ? tr("Tezlikni ölçaş") : tr("Ölçaş") }

    // MARK: Parts and rows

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
    static func holding(_ until: Date) -> String { until == .distantFuture ? tr("Mac siz aytgunça uxlamaydi") : tr("Mac \(time(until)) gaça uxlamaydi") }
    private static func time(_ d: Date) -> String { d.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).locale(Format.locale)) }
    // MARK: Questions before something is stopped

    static func ask(_ p: Program) -> String { tr("\(name(p)) yopilsinmi? Saqlanmagan iş bölsa, ilova özi söraydi.") }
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
    // MARK: Charts under the pointer

    static func ago(_ d: Date) -> String { secondsAgo(Int(-d.timeIntervalSinceNow)) }
    /// The one who took most of it. Nil when nobody took anything worth naming.
    static func top(_ m: Moment?, _ measure: Measure) -> Program? {
        let least: Double = switch measure { case .processor, .power: 0.05; case .memory: 0; case .disk: 500_000; case .network: 10_000 }
        return m?.busiest(by: measure.weight).first { measure.weight($0) > least }
    }
    static func froze(_ length: Double) -> String { tr("Mac \(max(1, Int(length.rounded()))) soniya qotdi") }

    static func daysAgo(_ n: Int) -> String { n <= 0 ? tr("Bugun") : n == 1 ? tr("Keça") : tr("\(n) kun oldin") }
    static func secondsAgo(_ s: Int) -> String { s < 2 ? tr("Hozir") : s < 60 ? tr("\(s) soniya oldin") : tr("\(span(Double(s))) oldin") }
}
