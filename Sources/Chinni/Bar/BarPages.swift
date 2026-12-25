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
                IconButton(symbol: "chevron.left", label: tr("Orqaga")) { model.back() }.padding(.leading, -8)
                Text(BarText.title(page)).display(.small).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, BarFrame.gutter)
            .frame(height: 58)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let word = model.word {
                            VStack(alignment: .leading, spacing: 10) {
                                Said(word: word)
                                if let q = word.harsher {
                                    if model.question != q { SmallButton(title: BarText.brief(q)) { model.ask(q) } }
                                    Asking(id: q.id)
                                }
                            }
                            .id("word")
                            .transition(.opacity.combined(with: .offset(y: -6)))
                        }
                        content
                    }
                    .font(.ui(.body))
                    .padding(.horizontal, BarFrame.gutter)
                    .padding(.bottom, 22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .animation(.snappy(duration: 0.28), value: model.word)
                }
                .scrollBounceBehavior(.basedOnSize)
                // The bar of a mouse would push everything to the left. What goes on below fades out instead.
                .scrollIndicators(.never)
                .overlay(alignment: .bottom) { LinearGradient(colors: [room.opacity(0), room], startPoint: .top, endPoint: .bottom).frame(height: 24).allowsHitTesting(false) }
                .onPreferenceChange(Reach.self) { ids in MainActor.assumeIsolated { model.rows = ids } }
                // It is said at the top, wherever the row was that it is about.
                .onChange(of: model.word) { if model.word != nil { withAnimation(.easeOut(duration: 0.25)) { reader.scrollTo("word", anchor: .top) } } }
                .onChange(of: model.cursor) { _, id in
                    if let id, model.rows.contains(id) { withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo(id) } }
                }
            }
        }
        .frame(width: BarFrame.size.width, height: BarFrame.size.height, alignment: .topLeading)
        .background { room }
    }

    /// The plate steps back while there is something to read.
    private var room: Color {
        scheme == .dark ? Color(red: 0.080, green: 0.086, blue: 0.100) : Color(red: 0.958, green: 0.961, blue: 0.967)
    }

    @ViewBuilder private var content: some View {
        if page == .settings {
            SettingsPage()
        } else if let v = model.vitals {
            switch page {
            case .disk: DiskPage()
            case .memory: MemoryPage(v: v)
            case .processor: ProcessorPage(v: v)
            case .battery: BatteryPage(v: v)
            case .network: NetworkPage(v: v)
            case .work: WorkPage(v: v, opened: model.opened)
            case .awake: AwakePage(v: v)
            case .gadgets: GadgetPage()
            case .settings: EmptyView()
            }
        }
    }
}

private struct Lead: View {
    let number: String, unit: String, note: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(number).display(.giant, digits: true).contentTransition(.numericText())
                Text(unit).display(.small).foregroundStyle(.soft)
            }
            .animation(.snappy(duration: 0.3), value: number)
            Text(note).foregroundStyle(.soft).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Plain: View {
    let text: String
    var isQuiet = false
    init(_ text: String, isQuiet: Bool = false) { self.text = text; self.isQuiet = isQuiet }
    var body: some View {
        Text(text).foregroundStyle(isQuiet ? AnyShapeStyle(.soft) : AnyShapeStyle(.primary)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }
}

/// A chart, and under it what the pointer is at. Without a pointer the line says where the chart begins and ends.
private struct Told: View {
    let values: [Double]
    var ceiling: Double? = 1
    var floor = 0.0
    var room = 180
    var height: CGFloat = 60
    let from: String, to: String
    let say: (Int) -> String
    @State private var at: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Curve(values: values, ceiling: ceiling, floor: floor, room: room, probe: $at).frame(height: height)
            ZStack(alignment: .leading) {
                if let at, values.indices.contains(at) {
                    Text(say(at)).font(.ui(.note, .medium, digits: true)).lineLimit(1).truncationMode(.middle)
                } else {
                    HStack { Text(from); Spacer(); Text(to) }.font(.ui(.small, digits: true)).foregroundStyle(.soft)
                }
            }
            .frame(height: 16)
        }
    }
}

private struct ProgramList: View {
    let programs: [Program]
    let value: (Program) -> String
    @Environment(BarModel.self) private var model
    var body: some View {
        // Tools and apps have different words, and services none.
        let words = Set(programs.flatMap { deeds($0).map(\.label) }).sorted()
        VStack(spacing: 2) {
            ForEach(programs) { p in
                RunRow(id: "program-\(p.id.pid)", name: BarText.name(p), detail: p.project, value: value(p), deeds: deeds(p), others: words) { ProgramIcon(program: p) }
            }
        }
        .animation(.snappy(duration: 0.35), value: programs.map(\.id))
    }
    /// Tools may hold unfinished work, so they are stopped by project; system services are not ours to end.
    private func deeds(_ p: Program) -> [Deed] {
        if p.isSystem { return [] }
        if p.tool != nil { return model.vitals?.benches.isEmpty == false ? [Deed(tr("Köriş")) { model.go(.work) }] : [] }
        return p.bundle.isEmpty ? [] : [Deed(tr("Yopiş")) { model.ask(quit: p) }]
    }
}

/// The one step that helps here, with its question right below it.
private struct Relief: View {
    let step: Diagnosis.Step
    @Environment(BarModel.self) private var model
    var body: some View {
        if case .stop(let l) = step, let label = BarText.step(step) {
            VStack(alignment: .leading, spacing: 10) {
                if model.question?.id != "forgotten" { SmallButton(title: label, isStrong: true) { model.ask(stop: l, id: "forgotten") } }
                Asking(id: "forgotten")
            }
        }
    }
}

// MARK: Pages

private struct DiskPage: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        if let d = model.disk {
            let p = Format.parts(d.free)
            Lead(number: p.number, unit: p.unit, note: tr("böş, jami \(Format.size(d.total))"))
            Meter(share: model.used, isWarning: d.isTight, height: 6)
            HStack(spacing: 8) {
                SmallButton(title: tr("Joy böşatiş"), isStrong: true) { BarControl.openMain("check") }
                SmallButton(title: tr("Disk xaritasi")) { BarControl.openMain("map") }
            }
            Caption(tr("Disk qançalik işlayapti"))
            LookBack(measure: .disk)
        }
        if let past = model.past { Then(moment: past, measure: .disk) } else { present }
    }

    @ViewBuilder private var present: some View {
        if let d = model.disk {
            let days = Array(model.history.days.suffix(30)), today = DiskHistory.day()
            Caption(tr("Qaçon töladi"))
            Plain(BarText.story(model.forecast))
            if days.count > 2, let first = days.first, let low = days.map(\.free).min(), let high = days.map(\.free).max() {
                let air = Double(max(high - low, d.total / 100)) * 0.15
                Told(values: days.map { Double($0.free) }, ceiling: Double(high) + air, floor: max(0, Double(low) - air * 2), room: days.count,
                     from: BarText.daysAgo(today - first.day), to: BarText.daysAgo(0)) { BarText.moment(days[$0], today: today) }
            }
        }
        if !model.growers.isEmpty {
            Caption(tr("Oxirgi haftada kim qöşdi"))
            VStack(spacing: 2) {
                ForEach(model.growers.prefix(3)) { g in
                    RunRow(id: "grower-\(g.owner.word)", name: HistoryText.name(g.owner), value: HistoryText.added(g.net), open: { BarControl.openMain("history") }, leads: true) { Tag(symbol: symbol(g.owner)) }
                }
            }
        }
        Caption(tr("Nima joy olyapti"))
        VStack(spacing: 2) {
            if model.store.pile > 0 {
                RunRow(id: "pile", name: tr("Keraksiz loyiha nusxalari"), value: Format.size(model.store.pile), open: { BarControl.openMain("check") }, leads: true) { Tag(symbol: "arrow.triangle.branch") }
            }
            RunRow(id: "trash", name: tr("Savat"), value: model.trash.map(Format.size) ?? tr("Körişga ruxsat yöq"), deeds: [BarText.erase(model)].compactMap(\.self), open: { BarControl.openTrash() }, leads: true) { Tag(symbol: "trash") }
        }
        if let h = model.slow?.drive {
            Caption(tr("SSD holati"))
            Facts {
                Fact(name: tr("Umridan işlatilgani"), value: "\(h.worn)%", isWarning: h.worn >= 90)
                Fact(name: tr("Şu paytgaça yozilgan"), value: Format.size(h.written))
                if let t = model.vitals?.sensors.drive { Fact(name: tr("Harorati"), value: BarText.degrees(t)) }
                Fact(name: tr("Umumiy holati"), value: h.warns ? tr("Muammo bor, nusxa oling") : tr("Soğlom"), isWarning: h.warns)
            }
        }
    }
}

private func symbol(_ o: DiskOwner) -> String {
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

private struct Tag: View {
    let symbol: String
    var body: some View {
        Image(systemName: symbol).font(.system(size: 11, weight: .medium)).foregroundStyle(.soft)
            .frame(width: 22, height: 22).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }
}

private struct MemoryPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        let m = v.memory, p = Format.memoryParts(model.pin?.memory ?? m.used)
        Lead(number: p.number, unit: p.unit, note: model.pin.map(BarText.held) ?? tr("band, jami \(Format.memory(m.total)). \(BarText.pressure(m.strain))."))
        LookBack(measure: .memory)
        if let past = model.past {
            Then(moment: past, measure: .memory)
        } else {
            Relief(step: Diagnosis.relief(v.signs))
            Shares(parts: [
                .init(id: tr("Ilovalar"), bytes: m.apps),
                .init(id: tr("macOS özi"), bytes: m.wired),
                .init(id: tr("Siqib saqlangani"), bytes: m.compressed),
                .init(id: tr("Kerak bölsa böşaydigani"), bytes: m.cached),
            ], total: m.total)
            Facts { Fact(name: tr("Siğmay, diskka ötgani"), value: Format.memory(m.swap), isWarning: m.swap > m.total / 2) }
            Caption(tr("Eng köp olganlar"))
            ProgramList(programs: Array(v.programs.prefix(8))) { Format.memory($0.memory) }
        }
    }
}

private struct ProcessorPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        Lead(number: "\(Int(((model.pin?.load ?? v.load.total) * 100).rounded()))", unit: "%", note: model.pin.map(BarText.held) ?? heat)
        LookBack(measure: .processor)
        if let past = model.past {
            Then(moment: past, measure: .processor)
        } else {
            CoreBars(cores: v.load.cores)
            Facts {
                if let t = v.sensors.chip { Fact(name: tr("Çip harorati"), value: BarText.degrees(t), isWarning: v.thermal.rawValue >= ProcessInfo.ThermalState.serious.rawValue) }
                if !v.sensors.fans.isEmpty { Fact(name: tr("Ventilyator"), value: fans) }
                if let w = v.sensors.watts { Fact(name: tr("Mac yeyayotgan quvvat"), value: BarText.watts(w)) }
                if let b = v.booted { Fact(name: tr("Öçmay işlagani"), value: BarText.span(-b.timeIntervalSinceNow)) }
            }
            Caption(tr("Eng köp işlatayotganlar"))
            ProgramList(programs: Array(v.programs.filter { $0.cpu >= 0.005 }.sorted { $0.cpu > $1.cpu }.prefix(8))) { BarText.percent($0.cpu / Double(max(1, v.load.cores.count))) }
        }
    }
    private var heat: String {
        switch v.thermal {
        case .fair: tr("band. Mac biroz iliq.")
        case .serious, .critical: tr("band. Mac qizigan, özini sekinlaştirdi.")
        default: tr("band")
        }
    }
    private var fans: String {
        guard let top = v.sensors.fans.max(), top > 0 else { return tr("Jim turibdi") }
        return tr("\(Int(top.rounded()).formatted(.number.locale(Format.locale))) ayl/daq")
    }
}

/// Every core as a small column.
private struct CoreBars: View {
    let cores: [Double]
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(tr("Yadrolar")).foregroundStyle(.soft)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(cores.indices, id: \.self) { i in
                    Capsule().fill(.primary.opacity(0.10))
                        .overlay(alignment: .bottom) { Capsule().fill(Palette.mark(scheme)).frame(height: max(5, 24 * cores[i])) }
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
            Caption(tr("Mac yeyayotgan quvvat"))
            LookBack(measure: .power)
            if let past = model.past { Then(moment: past, measure: .power) } else { present(b) }
        }
    }

    @ViewBuilder private func present(_ b: BatteryState) -> some View {
        SmallButton(title: tr("Quvvatni tejaş sozlamasi")) { BarControl.openSettings(.battery) }
        Facts {
            if let h = model.slow?.health {
                if let c = h.capacity { Fact(name: tr("Siğimi, yangisiga nisbatan"), value: "\(c)%", isWarning: h.needsService) }
                if h.needsService { Fact(name: tr("macOS maslahati"), value: tr("Almaştiriş kerak"), isWarning: true) }
            }
            if let c = b.cycles { Fact(name: tr("Zaryad sikllari"), value: "\(c)") }
            if let t = v.sensors.battery { Fact(name: tr("Harorati"), value: BarText.degrees(t), isWarning: t >= 45) }
            if let w = b.watts { Fact(name: w > 0 ? tr("Kirayotgan quvvat") : tr("Sarflanayotgan quvvat"), value: BarText.watts(w)) }
            if let a = b.adapterWatts { Fact(name: tr("Zaryadlagiç"), value: BarText.watts(Double(a))) }
        }
        let hungry = v.programs.filter { $0.power > 0.05 }.sorted { $0.power > $1.power }.prefix(6)
        if !hungry.isEmpty {
            Caption(tr("Quvvatni köp yeyayotganlar"))
            ProgramList(programs: Array(hungry)) { BarText.watts($0.power) }
        }
    }
}

private struct NetworkPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        let n = v.network, p = BarText.speedParts(model.pin?.network ?? n.down)
        Lead(number: p.number, unit: p.unit, note: model.pin.map(BarText.held) ?? tr("yuklab olinyapti, \(BarText.speed(n.up)) yuborilyapti"))
        LookBack(measure: .network)
        if let past = model.past { Then(moment: past, measure: .network) } else { present(n) }
    }

    @ViewBuilder private func present(_ n: NetworkState) -> some View {
        SpeedCard()
        if n.link == .wifi {
            Text(BarText.protection(n)).lineSpacing(2)
                .foregroundStyle(n.security == .open || n.security == .old ? AnyShapeStyle(Warn()) : AnyShapeStyle(.primary))
                .fixedSize(horizontal: false, vertical: true)
        }
        Facts {
            Fact(name: tr("Ulaniş"), value: BarText.link(n))
            if let s = n.signal { Fact(name: tr("Signal"), value: s > 0.66 ? tr("Kuçli") : s > 0.33 ? tr("Örtaça") : tr("Kuçsiz"), isWarning: s <= 0.33) }
            if let r = n.rate { Fact(name: tr("Router bilan tezlik"), value: tr("\(String(Int(r))) Mbit/s")) }
            if let a = n.address { Fact(name: tr("Ulaniş manzili"), value: a, copies: true) }
            Fact(name: "VPN", value: n.hasTunnel ? tr("Yoqilgan") : tr("Yöq"))
            if let on = model.slow?.firewall { Fact(name: tr("macOS himoya devori"), value: on ? tr("Yoqilgan") : tr("Öçiq")) }
        }
        if model.slow?.firewall == false {
            VStack(alignment: .leading, spacing: 9) {
                Text(tr("Himoya devori begona kompyuterlardan keladigan ulanişlarni tösadi. Kafe yoki aeroport Wi‑Fi tarmoğida foydali."))
                    .font(.ui(.note)).foregroundStyle(.soft).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                SmallButton(title: tr("Sozlamani oçiş")) { BarControl.openSettings(.firewall) }
            }
        }
    }
}

/// How fast the internet really is, measured only when asked.
private struct SpeedCard: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch model.speed {
            case .unknown:
                SmallButton(title: tr("Internet tezligini ölçaş"), isStrong: true) { model.measureSpeed() }
                Text(tr("20 soniyaça oladi va bir neça yuz MB yuklaydi.")).font(.ui(.note)).foregroundStyle(.soft)
            case .measuring(let since):
                TimelineView(.periodic(from: since, by: 0.5)) { t in
                    let gone = max(0, t.date.timeIntervalSince(since)), left = SpeedTest.limit - Int(gone)
                    VStack(alignment: .leading, spacing: 9) {
                        Text(left > 0 ? tr("Tezlik ölçanmoqda, yana \(left) soniya") : tr("Tezlik ölçanmoqda, natija hisoblanyapti")).font(.ui(.note, .medium, digits: true))
                        Meter(share: min(0.96, gone / Double(SpeedTest.limit)))
                    }
                }
                HStack(spacing: 12) {
                    SmallButton(title: tr("Töxtatiş")) { model.stopMeasuring() }
                    Text(tr("Bir neça yuz MB yuklaydi")).font(.ui(.note)).foregroundStyle(.soft)
                }
            case .known(let s):
                HStack(alignment: .top, spacing: 24) {
                    figure(BarText.bits(s.down), tr("yuklab oliş"))
                    figure(BarText.bits(s.up), tr("yuboriş"))
                    if let d = s.delay { figure(("\(Int(d.rounded()))", tr("ms")), tr("keçikiş")) }
                }
                SmallButton(title: tr("Qayta ölçaş")) { model.measureSpeed() }
            case .failed:
                Text(tr("Ölçab bölmadi. Internet ulanganini tekşiring.")).foregroundStyle(Warn())
                SmallButton(title: tr("Qayta ölçaş")) { model.measureSpeed() }
            }
        }
        .animation(.snappy(duration: 0.3), value: model.speed)
    }
    private func figure(_ p: (number: String, unit: String), _ what: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(p.number).display(.medium, digits: true)
                Text(p.unit).font(.ui(.small, .medium)).foregroundStyle(.soft)
            }
            Text(what).font(.ui(.small)).foregroundStyle(.soft)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WorkPage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    @State private var open: Set<String>
    init(v: Vitals, opened: String?) { self.v = v; _open = State(initialValue: opened.map { [$0] } ?? []) }
    var body: some View {
        if v.benches.isEmpty {
            Plain(tr("Hozir heç bir loyihada iş ketmayapti."), isQuiet: true)
        } else {
            let total = v.benches.reduce(0) { $0 + $1.memory }, p = Format.memoryParts(total)
            Lead(number: p.number, unit: p.unit, note: tr("xotira \(v.benches.count) ta loyihada. \(BarText.work(v))."))
            if !model.forgotten.isEmpty { Relief(step: .stop(model.forgotten)) }
            VStack(spacing: 2) {
                ForEach(v.benches) { b in
                    let id = "bench-" + b.id, isOpen = open.contains(b.id)
                    RunRow(id: id, name: BarText.name(b), detail: BarText.detail(b), value: Format.memory(b.memory), note: b.cpu >= 0.1 ? tr("\(BarText.cores(b.cpu)) yadro") : nil,
                           open: b.tools.isEmpty ? nil : { if isOpen { open.remove(b.id) } else { open.insert(b.id) } }) {
                        Tag(symbol: b.folder == Bench.simulators ? "iphone" : b.folder == Bench.containers ? "shippingbox" : b.sessions > 0 ? "sparkle" : "folder")
                            .overlay(alignment: .leading) {
                                if !b.tools.isEmpty { Image(systemName: "chevron.right").font(.system(size: 7, weight: .bold)).foregroundStyle(.faint).rotationEffect(.degrees(isOpen ? 90 : 0)).offset(x: -11) }
                            }
                    }
                    if isOpen {
                        ForEach(b.tools, id: \.tool) { part in
                            RunRow(id: "part-\(b.id)-\(part.tool.rawValue)", name: BarText.name(part), value: Format.memory(part.memory), note: part.cpu >= 0.1 ? tr("\(BarText.cores(part.cpu)) yadro") : nil,
                                   deeds: part.heads.isEmpty || part.tool == .shell || part.tool == .other || part.tool == .docker ? [] : [Deed(tr("Töxtatiş")) { model.ask(end: part, of: b) }]) {
                                Color.clear.frame(width: 22, height: 1)
                            }
                            .transition(.opacity.combined(with: .offset(y: -8)))
                        }
                    }
                }
            }
            .animation(.snappy(duration: 0.28), value: open)
            .animation(.snappy(duration: 0.35), value: v.benches.map(\.id))
        }
        if !v.listeners.isEmpty {
            Caption(tr("Oçiq portlar"))
            VStack(spacing: 2) {
                ForEach(v.listeners) { l in
                    RunRow(id: "port-\(l.id)", name: [BarText.name(l), l.project].compactMap(\.self).joined(separator: ", "), detail: BarText.detail(l), value: Format.memory(l.memory),
                           isWarning: l.isForgotten(), deeds: deeds(l)) {
                        Text(String(l.port)).font(.ui(.note, .medium, digits: true)).frame(width: 40, height: 22)
                            .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
            .animation(.snappy(duration: 0.35), value: v.listeners.map(\.id))
        }
    }
    private func deeds(_ l: Listener) -> [Deed] {
        let stop = Deed(tr("Töxtatiş")) { model.ask(stop: [l]) }
        if l.tool == .docker { return [] }
        return l.tool == .database ? [stop] : [stop, Deed(tr("Oçiş")) { NSWorkspace.shared.open(URL(string: "http://localhost:\(l.port)")!) }]
    }
}

private struct AwakePage: View {
    @Environment(BarModel.self) private var model
    let v: Vitals
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let until = model.awakeUntil {
                Text(BarText.holding(until)).font(.ui(.note, .medium))
                SmallButton(title: tr("Endi uxlasin"), isStrong: true) { model.letSleep() }
            } else {
                Text(tr("Mac uxlamay turişi kerakmi?")).font(.ui(.note, .medium))
                HStack(spacing: 8) {
                    SmallButton(title: tr("1 soat")) { model.stayAwake(1) }
                    SmallButton(title: tr("4 soat")) { model.stayAwake(4) }
                    SmallButton(title: tr("Özim aytgunimça")) { model.stayAwake(nil) }
                }
            }
        }
        .animation(.snappy(duration: 0.28), value: model.awakeUntil)
        Hairline()
        if v.wakers.isEmpty {
            Plain(tr("Dasturlardan heç biri uxlatmay turgani yöq."), isQuiet: true)
        } else {
            Plain(tr("Bu dasturlar oçiq ekan, Mac özi uxlamaydi. Batareyada bölsa, u tezroq tugaydi."), isQuiet: true)
            VStack(spacing: 2) {
                ForEach(v.wakers) { w in
                    let p = v.programs.first { $0.id.pid == w.pid }
                    RunRow(id: p.map { "program-\($0.id.pid)" } ?? "waker-\(w.pid)", name: w.name, detail: w.keepsScreen ? tr("Ekranni ham öçirmayapti") : tr("Ekran öçadi, Mac uxlamaydi"),
                           value: BarText.span(-w.since.timeIntervalSinceNow), deeds: p.map(deeds) ?? []) {
                        ProgramIcon(program: p ?? Program(id: .init(pid: w.pid, start: 0), name: w.name))
                    }
                }
            }
        }
        Hairline()
        VStack(alignment: .leading, spacing: 10) {
            if model.question?.id != "sleep" { SmallButton(title: tr("Macʼni hozir uxlatiş")) { model.askSleep() } }
            Asking(id: "sleep")
        }
    }
    private func deeds(_ p: Program) -> [Deed] {
        p.isSystem || p.tool != nil || p.bundle.isEmpty ? [] : [Deed(tr("Yopiş")) { model.ask(quit: p) }]
    }
}

private struct GadgetPage: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        let all = model.slow?.gadgets ?? []
        if all.isEmpty { Plain(model.slow == nil ? tr("Qarayapman.") : tr("Hozir heç narsa ulanmagan."), isQuiet: true) }
        VStack(spacing: 4) {
            ForEach(all) { g in
                RunRow(id: "gadget-" + g.id, name: g.name, detail: detail(g), value: model.leaving.contains(g.id) ? tr("Uzilmoqda") : g.charge.map { "\($0)%" } ?? "", isWarning: g.isLow, deeds: deeds(g)) { Tag(symbol: symbol(g.kind)) }
            }
        }
        .animation(.snappy(duration: 0.35), value: all.map(\.id))
    }
    private func deeds(_ g: Gadget) -> [Deed] {
        guard let volume = g.volume, !model.leaving.contains(g.id) else { return [] }
        return [Deed(tr("Uziş")) { model.eject(g) }, Deed(tr("Oçiş")) { NSWorkspace.shared.open(volume) }]
    }
    private func detail(_ g: Gadget) -> String? {
        if let s = g.space { return tr("\(Format.size(s.free)) böş, jami \(Format.size(s.total))") }
        if g.isLow { return tr("Quvvati oz qoldi, zaryadlab qöying") }
        if g.isCharging { return tr("Quvvat olyapti") }
        return g.caseCharge.map { tr("Ğilofida \($0)%") }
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

// MARK: Settings

private struct SettingsPage: View {
    @Environment(BarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Caption(tr("Kataklar"))
        OrderList(items: model.knownTiles, title: BarText.title, symbol: BarText.symbol, isOn: { !model.hidden.contains($0.rawValue) },
                  set: { model.setShown($0.rawValue, $1) }, move: { model.move($0, before: $1) })
        Caption(tr("Qatorlar"))
        OrderList(items: model.knownLines, title: BarText.title, symbol: BarText.symbol, isOn: { !model.hidden.contains("line-" + $0.rawValue) },
                  set: { model.setShown("line-" + $0.rawValue, $1) }, move: { model.move($0, before: $1) })
        Caption(tr("Lagan yonida turadigan son"))
        BesidePicker(chosen: model.beside, free: model.disk?.free, isInPanel: true) { model.beside = $0; BarControl.tellChanged() }
        Hairline()
        Toggle(isOn: Binding(get: { model.startsAtLogin }, set: { model.setLogin($0) })) {
            HStack(spacing: 10) {
                SettingTile(symbol: "power", isOn: model.startsAtLogin, size: 26)
                Text(tr("Mac yonganda özi çiqsin")).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .toggleStyle(.switch).controlSize(.small).tint(Palette.mark(scheme))
        Hairline()
        VStack(alignment: .leading, spacing: 9) {
            SmallButton(title: tr("Menyu qatoridan olib taşlaş")) { BarControl.remove() }
            Text(tr("Keyin Çinni sozlamalaridan qaytarsa böladi.")).font(.ui(.note)).foregroundStyle(.soft)
        }
    }
}

/// What is shown and in which order: a switch on the right, a grip on the left.
private struct OrderList<T: Hashable>: View {
    let items: [T]
    let title: (T) -> String
    let symbol: (T) -> String
    let isOn: (T) -> Bool
    let set: (T, Bool) -> Void
    /// Puts the first where the second stands.
    let move: (T, T) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var held: T?
    @State private var pull: CGFloat = 0
    private let step: CGFloat = 36

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                HStack(spacing: 10) {
                    Image(systemName: "line.3.horizontal").font(.system(size: 11, weight: .medium)).foregroundStyle(held == item ? AnyShapeStyle(.primary) : AnyShapeStyle(.faint))
                        .frame(width: 24, height: step).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("order")).onChanged { drag(item, to: $0.location.y) }.onEnded { _ in withAnimation(.snappy(duration: 0.25)) { held = nil; pull = 0 } })
                        .help(tr("Joyini almaştiriş uçun çap çetidan uşlab torting."))
                        .accessibilityHidden(true)
                    SettingTile(symbol: symbol(item), isOn: isOn(item), size: 26)
                    Text(title(item)).opacity(isOn(item) ? 1 : 0.5)
                    Spacer(minLength: 0)
                    Toggle(title(item), isOn: Binding(get: { isOn(item) }, set: { set(item, $0) })).labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(Palette.mark(scheme))
                }
                .frame(height: step)
                .background(.primary.opacity(held == item ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .scaleEffect(held == item ? 1.02 : 1)
                .offset(y: held == item ? pull : 0)
                .zIndex(held == item ? 1 : 0)
                .accessibilityElement(children: .combine)
                .accessibilityActions {
                    if let i = items.firstIndex(of: item) {
                        if i > 0 { Button(tr("Yuqoriga")) { move(item, items[i - 1]) } }
                        if i + 1 < items.count { Button(tr("Pastga")) { move(item, items[i + 1]) } }
                    }
                }
            }
        }
        .coordinateSpace(.named("order"))
        .padding(.leading, -6)
    }

    private func drag(_ item: T, to y: CGFloat) {
        if held == nil { withAnimation(.easeOut(duration: 0.12)) { held = item } }
        guard let at = items.firstIndex(of: item) else { return }
        let to = min(items.count - 1, max(0, Int(y / step)))
        if to != at { withAnimation(.snappy(duration: 0.22)) { move(item, items[to]) } }
        pull = min(step * CGFloat(items.count), max(0, y)) - (CGFloat(to) + 0.5) * step
    }
}
