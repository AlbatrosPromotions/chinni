import ChinniCore
import SwiftUI

/// One subject in full. The way back is always in the same corner.
struct BarPage: View {
    let page: BarModel.Page
    @Environment(BarModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                IconButton(symbol: "chevron.left", label: "Orqaga") { model.question = nil; model.page = nil }.padding(.leading, -8)
                Text(BarText.title(page)).display(20).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, BarFrame.gutter)
            .frame(height: 58)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let word = model.word { Text(word).font(.ui(13, .medium)).fixedSize(horizontal: false, vertical: true) }
                    content
                }
                .padding(.horizontal, BarFrame.gutter)
                .padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background { room }
    }

    /// The plate steps back while there is something to read.
    private var room: some View {
        (scheme == .dark ? Color(red: 0.045, green: 0.058, blue: 0.108) : Color(red: 0.938, green: 0.944, blue: 0.950)).opacity(0.955)
    }

    @ViewBuilder private var content: some View {
        if let v = model.vitals {
            switch page {
            case .disk: DiskPage()
            case .memory: MemoryPage(v: v)
            case .processor: ProcessorPage(v: v)
            case .battery: BatteryPage(v: v)
            case .network: NetworkPage(v: v)
            case .work: WorkPage(v: v)
            case .awake: AwakePage(v: v)
            case .gadgets: GadgetPage()
            case .settings: SettingsPage()
            }
        }
    }
}

private struct Lead: View {
    let number: String, unit: String, note: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(number).display(40, digits: true).contentTransition(.numericText())
                Text(unit).display(20).foregroundStyle(.secondary)
            }
            .animation(.snappy(duration: 0.3), value: number)
            Text(note).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ProgramList: View {
    let programs: [Program]
    let value: (Program) -> String
    let note: (Program) -> String?
    @Environment(BarModel.self) private var model
    var body: some View {
        VStack(spacing: 4) {
            ForEach(programs) { p in
                RunRow(name: BarText.name(p), detail: p.project, value: value(p), note: note(p),
                       stop: canClose(p) ? ("Yopiş", { model.question = .program(p) }) : nil,
                       question: model.question == .program(p) || isAsked(p) ? BarText.ask(p) : nil, answer: { model.answer($0) }) { ProgramIcon(program: p) }
            }
        }
    }
    /// The figures change under the question, the program does not.
    private func isAsked(_ p: Program) -> Bool { if case .program(let q) = model.question { q.id == p.id } else { false } }
    /// Tools may hold unfinished work and system services are not ours to end.
    private func canClose(_ p: Program) -> Bool { !p.isSystem && p.tool == nil && !p.bundle.isEmpty }
}

private struct DiskPage: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        if let d = model.disk {
            let p = Format.parts(d.free)
            Lead(number: p.number, unit: p.unit, note: "böş, jami \(Format.size(d.total))")
            Meter(share: Double(d.used) / Double(max(1, d.total)), isWarning: d.free < max(5_000_000_000, d.total / 50), height: 6)
            HStack(spacing: 8) {
                SmallButton(title: "Joy böşatiş", isStrong: true) { BarControl.openMain("check") }
                SmallButton(title: "Disk xaritasi") { BarControl.openMain("map") }
            }
            Caption("Qaçon töladi")
            Text(BarText.story(model.forecast)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            if model.history.days.count > 2 {
                Curve(values: model.history.days.suffix(30).map { Double(d.total - $0.free) }, ceiling: Double(d.total), room: 30).frame(height: 54)
            }
        }
        Caption("Nima joy olyapti")
        Facts {
            if model.store.pile > 0 { Fact(name: "Keraksiz worktreeʼlar", value: Format.size(model.store.pile)) }
            Fact(name: "Savat", value: model.trash.map(Format.size) ?? "Körişga ruxsat yöq")
        }
        if let h = model.slow?.drive {
            Caption("SSD holati")
            Facts {
                Fact(name: "Yeyilgani", value: "\(h.worn)%", isWarning: h.worn >= 90)
                Fact(name: "Şu paytgaça yozilgan", value: Format.size(h.written))
                if let t = model.vitals?.sensors.drive { Fact(name: "Harorati", value: BarText.degrees(t)) }
                Fact(name: "Özi haqida xabari", value: h.warns ? "Muammo bor, nusxa oling" : "Soğlom", isWarning: h.warns)
            }
        }
    }
}

private struct MemoryPage: View {
    let v: Vitals
    var body: some View {
        let m = v.memory, p = Format.memoryParts(m.used)
        Lead(number: p.number, unit: p.unit, note: "band, jami \(Format.memory(m.total)). \(BarText.pressure(m.pressure)).")
        Shares(parts: [
            .init(id: "Ilovalar", bytes: m.apps, color: Shares.color(0)),
            .init(id: "macOS özi", bytes: m.wired, color: Shares.color(1)),
            .init(id: "Siqib qöyilgan", bytes: m.compressed, color: Shares.color(2)),
            .init(id: "Keş, kerak bölsa böşaydi", bytes: m.cached, color: Shares.color(4)),
        ], total: m.total)
        Facts { Fact(name: "Diskka köçirilgan", value: Format.memory(m.swap), isWarning: m.swap > m.total / 2) }
        Caption("Eng köp olganlar")
        ProgramList(programs: Array(v.programs.prefix(8)), value: { Format.memory($0.memory) }, note: { _ in nil })
    }
}

private struct ProcessorPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        Lead(number: "\(Int((v.load.total * 100).rounded()))", unit: "%", note: heat)
        VStack(alignment: .leading, spacing: 5) {
            Curve(values: model.loads).frame(height: 64)
            HStack { Text("1 soat oldin"); Spacer(); Text("hozir") }.font(.ui(11)).foregroundStyle(.tertiary)
        }
        CoreBars(cores: v.load.cores)
        Facts {
            if let t = v.sensors.chip { Fact(name: "Çip harorati", value: BarText.degrees(t), isWarning: v.thermal.rawValue >= ProcessInfo.ThermalState.serious.rawValue) }
            if !v.sensors.fans.isEmpty { Fact(name: "Ventilyator", value: fans) }
            if let w = v.sensors.watts { Fact(name: "Mac yeyayotgan quvvat", value: BarText.watts(w)) }
            if let b = v.booted { Fact(name: "Öçmay işlagani", value: BarText.span(-b.timeIntervalSinceNow)) }
        }
        Caption("Eng köp işlatayotganlar")
        ProgramList(programs: Array(v.programs.filter { $0.cpu >= 0.005 }.sorted { $0.cpu > $1.cpu }.prefix(8)), value: { BarText.percent($0.cpu / Double(max(1, v.load.cores.count))) }, note: { _ in nil })
    }
    private var heat: String {
        switch v.thermal {
        case .fair: "band. Mac biroz iliq."
        case .serious, .critical: "band. Mac qizigan, özini sekinlaştirdi."
        default: "band"
        }
    }
    private var fans: String {
        let turning = v.sensors.fans.filter { $0 > 0 }
        guard let top = turning.max() else { return "Jim turibdi" }
        return "\(Int(top.rounded()).formatted(.number.locale(Format.locale))) ayl/daq"
    }
}

/// Every core as a small column.
private struct CoreBars: View {
    let cores: [Double]
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("Yadrolar").foregroundStyle(.secondary)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(cores.indices, id: \.self) { i in
                    Capsule().fill(.primary.opacity(0.10))
                        .overlay(alignment: .bottom) { Capsule().fill(palette.mark(scheme)).frame(height: max(5, 24 * cores[i])) }
                        .clipShape(Capsule())
                        .frame(width: 5, height: 24)
                }
            }
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 6 }
        }
        .animation(.spring(duration: 0.6), value: cores)
        .accessibilityHidden(true)
    }
}

private struct BatteryPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        if let b = v.battery {
            Lead(number: "\(b.charge)", unit: "%", note: BarText.battery(b))
            Meter(share: Double(b.charge) / 100, isWarning: b.charge <= 15 && !b.isPluggedIn, height: 6)
            Facts {
                if let h = model.slow?.health {
                    if let c = h.capacity { Fact(name: "Siğimi, yangisiga nisbatan", value: "\(c)%", isWarning: h.needsService) }
                    if h.needsService { Fact(name: "macOS maslahati", value: "Almaştiriş kerak", isWarning: true) }
                }
                if let c = b.cycles { Fact(name: "Zaryad sikllari", value: "\(c)") }
                if let t = v.sensors.battery { Fact(name: "Harorati", value: BarText.degrees(t), isWarning: t >= 45) }
                if let w = b.watts { Fact(name: w > 0 ? "Kirayotgan quvvat" : "Sarflanayotgan quvvat", value: BarText.watts(w)) }
                if let a = b.adapterWatts { Fact(name: "Zaryadlagiç", value: "\(a)\u{00A0}W") }
            }
            let hungry = v.programs.filter { $0.power > 0.05 }.sorted { $0.power > $1.power }.prefix(6)
            if !hungry.isEmpty {
                Caption("Quvvatni köp yeyayotganlar")
                ProgramList(programs: Array(hungry), value: { BarText.watts($0.power) }, note: { _ in nil })
            }
        }
    }
}

private struct NetworkPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        let n = v.network, p = BarText.speedParts(n.down)
        Lead(number: p.number, unit: p.unit, note: "yuklab olinyapti, \(BarText.speed(n.up)) yuborilyapti")
        Curve(values: model.downs, ceiling: nil, room: 90).frame(height: 54)
        if n.link == .wifi {
            Text(BarText.protection(n)).lineSpacing(2)
                .foregroundStyle(n.security == .open || n.security == .old ? AnyShapeStyle(Warn()) : AnyShapeStyle(.primary))
                .fixedSize(horizontal: false, vertical: true)
        }
        Facts {
            Fact(name: "Ulaniş", value: BarText.link(n))
            if let s = n.signal { Fact(name: "Signal", value: s > 0.66 ? "Kuçli" : s > 0.33 ? "Örtaça" : "Kuçsiz", isWarning: s <= 0.33) }
            if let r = n.rate { Fact(name: "Router bilan tezlik", value: "\(Int(r)) Mbit/s") }
            if let a = n.address { Fact(name: "Ulaniş manzili", value: a) }
            Fact(name: "VPN", value: n.hasTunnel ? "Yoqilgan" : "Yöq")
            if let on = model.slow?.firewall { Fact(name: "macOS himoya devori", value: on ? "Yoqilgan" : "Öçiq") }
        }
        if model.slow?.firewall == false {
            VStack(alignment: .leading, spacing: 9) {
                Text("Himoya devori begona kompyuterlardan keladigan ulanişlarni tösadi. Kafe yoki aeroport Wi‑Fi tarmoğida foydali.")
                    .font(.ui(12.5)).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                SmallButton(title: "Sozlamani oçiş") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall")!) }
            }
        }
    }
}

private struct WorkPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        if v.benches.isEmpty {
            Text("Hozir heç bir loyihada iş ketmayapti.").foregroundStyle(.secondary)
        } else {
            let total = v.benches.reduce(0) { $0 + $1.memory }, p = Format.memoryParts(total)
            Lead(number: p.number, unit: p.unit, note: "xotira \(v.benches.count) ta loyihada. \(BarText.work(v)).")
            VStack(spacing: 6) {
                ForEach(v.benches) { b in
                    RunRow(name: BarText.name(b), detail: BarText.detail(b), value: Format.memory(b.memory), note: b.cpu >= 0.1 ? "\(BarText.cores(b.cpu)) yadro" : nil) {
                        Image(systemName: b.folder == Bench.simulators ? "iphone" : b.folder == Bench.containers ? "shippingbox" : b.sessions > 0 ? "sparkle" : "folder")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                            .frame(width: 22, height: 22).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        if !v.listeners.isEmpty {
            Caption("Oçiq portlar")
            VStack(spacing: 6) {
                ForEach(v.listeners) { l in
                    RunRow(name: [BarText.name(l), l.project].compactMap(\.self).joined(separator: ", "), detail: BarText.detail(l), value: Format.memory(l.memory),
                           isWarning: l.isIdle() && l.tool != .database,
                           stop: ("Töxtatiş", { model.question = .listener(l) }),
                           open: l.tool == .database || l.tool == .docker ? nil : ("Oçiş", { NSWorkspace.shared.open(URL(string: "http://localhost:\(l.port)")!) }),
                           question: isAsked(l) ? BarText.ask(l) : nil, answer: { model.answer($0) }) {
                        Text(String(l.port)).font(.ui(12, .medium, digits: true)).frame(width: 40, height: 22)
                            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
        }
    }
    private func isAsked(_ l: Listener) -> Bool { if case .listener(let q) = model.question { q.id == l.id } else { false } }
}

private struct AwakePage: View {
    let v: Vitals
    var body: some View {
        if v.wakers.isEmpty {
            Text("Heç kim uxlatmay turgani yöq. Mac tegilmasa, odatdagidek uxlaydi.").lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Bu dasturlar oçiq ekan, Mac özi uxlamaydi. Batareyada bölsa, u tezroq tugaydi.")
                .foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 6) {
                ForEach(v.wakers) { w in
                    RunRow(name: w.name, detail: w.keepsScreen ? "Ekranni ham öçirmayapti" : "Ekran öçadi, Mac uxlamaydi", value: BarText.span(-w.since.timeIntervalSinceNow)) {
                        ProgramIcon(program: v.programs.first { $0.id.pid == w.pid } ?? Program(id: .init(pid: w.pid, start: 0), name: w.name))
                    }
                }
            }
        }
    }
}

private struct GadgetPage: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        let all = model.slow?.gadgets ?? []
        if all.isEmpty { Text(model.slow == nil ? "Qarayapman." : "Hozir heç narsa ulanmagan.").foregroundStyle(.secondary) }
        VStack(spacing: 8) {
            ForEach(all) { g in
                RunRow(name: g.name, detail: detail(g), value: g.charge.map { "\($0)%" } ?? "", isWarning: (g.charge ?? 100) <= 15,
                       stop: g.volume == nil ? nil : ("Uziş", { model.eject(g) })) {
                    Image(systemName: symbol(g.kind)).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        .frame(width: 24, height: 24).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .accessibilityHidden(true)
                }
            }
        }
    }
    private func detail(_ g: Gadget) -> String? {
        if let s = g.space { return "\(Format.size(s.free)) böş, jami \(Format.size(s.total))" }
        return g.caseCharge.map { "Ğilofida \($0)%" }
    }
    private func symbol(_ k: Gadget.Kind) -> String {
        switch k {
        case .headphones: "headphones"
        case .mouse: "computermouse"
        case .keyboard: "keyboard"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .phone: "iphone"
        case .disk: "externaldrive"
        case .other: "dot.radiowaves.left.and.right"
        }
    }
}

private struct SettingsPage: View {
    @Environment(BarModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        @Bindable var model = model
        Caption("Lagan yonida turadigan son")
        VStack(alignment: .leading, spacing: 2) {
            ForEach(BarModel.Beside.allCases, id: \.self) { b in
                Button { model.beside = b } label: {
                    HStack {
                        Text(name(b)).font(.ui(13, model.beside == b ? .semibold : .regular))
                        Spacer()
                        if model.beside == b { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(palette.mark(scheme)) }
                    }
                    .frame(height: 30).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.beside == b ? .isSelected : [])
            }
        }
        Hairline()
        Toggle(isOn: Binding(get: { model.startsAtLogin }, set: { model.setLogin($0) })) {
            Text("Mac yonganda özi çiqsin").frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch).controlSize(.small).tint(palette.mark(scheme))
        Hairline()
        VStack(alignment: .leading, spacing: 9) {
            SmallButton(title: "Menyu qatoridan olib taşlaş") { BarControl.remove() }
            Text("Keyin Çinni menyusidan qaytarsa böladi.").font(.ui(12)).foregroundStyle(.secondary)
        }
    }
    private func name(_ b: BarModel.Beside) -> String {
        switch b {
        case .space: "Diskdagi böş joy"
        case .load: "Protsessor yuklamasi"
        case .heat: "Çip harorati"
        case .none: "Heç narsa, faqat lagan"
        }
    }
}
