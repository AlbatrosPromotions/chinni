import ChinniCore
import SwiftUI

struct BarRoot: View {
    @Environment(BarModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            BarRoom(used: model.disk.map { Double($0.used) / Double(max(1, $0.total)) } ?? 0)
            if let page = model.page {
                BarPage(page: page)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 26)), removal: .opacity.combined(with: .offset(x: 26))))
            } else {
                BarHome()
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: -26)), removal: .opacity.combined(with: .offset(x: -26))))
            }
        }
        .frame(width: BarFrame.size.width, height: BarFrame.size.height, alignment: .topLeading)
        .animation(.snappy(duration: 0.28), value: model.page)
        .clipShape(RoundedRectangle(cornerRadius: BarFrame.corner, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: BarFrame.corner, style: .continuous).strokeBorder(.primary.opacity(0.10), lineWidth: 0.5) }
        .font(.ui(13))
        .environment(\.palette, Palette(.home))
        .environment(\.locale, Format.locale)
    }
}

struct BarHome: View {
    @Environment(BarModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BarHeadline()
                .padding(.horizontal, BarFrame.gutter)
                .frame(height: BarFrame.head, alignment: .topLeading)
            Hairline()
            BarTiles()
            Hairline()
            VStack(spacing: 0) { rows }
                .padding(.vertical, 6)
            Spacer(minLength: 0)
            footer
        }
    }

    @ViewBuilder private var rows: some View {
        let v = model.vitals
        BarRow(symbol: "moon.zzz", title: "Uxlatmayotganlar", value: awake(v)) { model.page = .awake }
        BarRow(symbol: "point.3.connected.trianglepath.dotted", title: "Oçiq portlar", value: ports(v).text, isWarning: ports(v).isWarning) { model.page = .work }
        BarRow(symbol: "headphones", title: "Ulangan qurilmalar", value: gadgets) { model.page = .gadgets }
        if let trash = model.trash, trash > 0 {
            BarRow(symbol: "trash", title: "Savat", value: Format.size(trash)) { NSWorkspace.shared.open(.homeDirectory.appending(path: ".Trash")) }
        }
    }

    private func awake(_ v: Vitals?) -> String {
        guard let v else { return BarText.none }
        guard let first = v.wakers.first else { return "Heç kim" }
        return v.wakers.count == 1 ? first.name : "\(first.name) va yana \(v.wakers.count - 1) ta"
    }
    private func ports(_ v: Vitals?) -> (text: String, isWarning: Bool) {
        guard let v else { return (BarText.none, false) }
        let idle = v.listeners.filter { $0.isIdle() && $0.tool != .database }.count
        if v.listeners.isEmpty { return ("Yöq", false) }
        return idle > 0 ? ("\(v.listeners.count) ta, \(idle) tasi bekor", true) : ("\(v.listeners.count) ta", false)
    }
    private var gadgets: String {
        guard let g = model.slow?.gadgets else { return BarText.none }
        guard let first = g.first else { return "Yöq" }
        let low = g.filter { $0.charge != nil }.min { $0.charge! < $1.charge! }
        if let low, let c = low.charge { return "\(low.name), \(c)%" }
        return g.count == 1 ? first.name : "\(g.count) ta"
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 8) {
                if model.asksAboutLogin {
                    Text("Mac yonganda ham çiqib tursinmi?").font(.ui(12.5)).lineLimit(1).minimumScaleFactor(0.9)
                    Spacer(minLength: 0)
                    SmallButton(title: BarText.yes, isStrong: true) { model.setLogin(true) }
                    SmallButton(title: BarText.no) { model.setLogin(false) }
                } else {
                    Button { BarControl.openMain("open") } label: { Text("Çinnini oçiş").font(.ui(13, .medium)).contentShape(Rectangle()) }.buttonStyle(.plain)
                    Spacer(minLength: 0)
                    IconButton(symbol: "gearshape", label: "Sozlamalar") { model.page = .settings }
                }
            }
            .padding(.horizontal, BarFrame.gutter)
            .frame(height: 46)
        }
    }
}

/// The one sentence, and the one thing to do about it.
private struct BarHeadline: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        let v = model.isWhole ? model.vitals : nil, d = v?.diagnosis
        VStack(alignment: .leading, spacing: 0) {
            Text(BarText.title(d))
                .display(25)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 190, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 9)
            if case .program(let p) = model.question {
                Text(BarText.ask(p)).lineSpacing(1).fixedSize(horizontal: false, vertical: true).frame(width: 208, alignment: .leading)
                HStack(spacing: 8) {
                    SmallButton(title: BarText.yes, isStrong: true) { model.answer(true) }
                    SmallButton(title: BarText.no) { model.answer(false) }
                }
                .padding(.top, 11)
            } else {
                Text(model.word ?? BarText.reason(d, v))
                    .lineSpacing(1)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    // As far as the plate lets it.
                    .frame(width: 208, alignment: .leading)
                if let d, model.word == nil, let step = BarText.step(d.step) {
                    SmallButton(title: step, isStrong: true) { model.take(d.step) }.padding(.top, 11)
                }
            }
        }
        .padding(.top, 22)
        .animation(.easeOut(duration: 0.25), value: d?.cause)
        .animation(.easeOut(duration: 0.2), value: model.question)
    }
}

private struct BarTiles: View {
    @Environment(BarModel.self) private var model

    var body: some View {
        let v = model.vitals, disk = model.disk
        VStack(spacing: 0) {
            pair {
                tile(.disk, disk.map { Format.parts($0.free) }, BarText.forecast(model.forecast)) {
                    Meter(share: disk.map { Double($0.used) / Double(max(1, $0.total)) } ?? 0, isWarning: disk.map { $0.free < max(5_000_000_000, $0.total / 50) } ?? false)
                }
                tile(.memory, v.map { Format.memoryParts($0.memory.used) }, v.map { "band, " + BarText.pressure($0.memory.pressure).lowercased() } ?? BarText.none) {
                    Meter(share: v.map { Double($0.memory.used) / Double(max(1, $0.memory.total)) } ?? 0, isWarning: v?.memory.pressure == .critical)
                }
            }
            Hairline()
            pair {
                tile(.processor, ("\(Int(((model.isWhole ? v?.load.total : nil) ?? model.glance.load) * 100))", "%"), processor(v)) { Curve(values: model.loads) }
                if let b = v?.battery {
                    tile(.battery, ("\(b.charge)", "%"), BarText.battery(b)) { Meter(share: Double(b.charge) / 100, isWarning: b.charge <= 15 && !b.isPluggedIn) }
                } else {
                    tile(.battery, nil, v == nil ? BarText.none : "Bu Macʼda yöq") { Meter(share: 0) }.disabled(true)
                }
            }
            Hairline()
            pair {
                tile(.network, (model.isWhole ? v : nil).map { BarText.speedParts($0.network.down) }, v.map { BarText.link($0.network) } ?? BarText.none,
                     isWarning: v?.network.security == .open) { Curve(values: model.downs, ceiling: nil, room: 90) }
                tile(.work, v.map { ("\($0.benches.count)", "ta") }, v.map(BarText.work) ?? BarText.none) {
                    Meter(share: v.map { Double($0.benches.reduce(0) { $0 + $1.memory }) / Double(max(1, $0.memory.total)) } ?? 0)
                }
            }
        }
    }

    private func pair(@ViewBuilder _ tiles: () -> some View) -> some View {
        HStack(spacing: 0) { tiles() }
            .frame(height: BarFrame.tile)
            .overlay { Rectangle().fill(.primary.opacity(0.08)).frame(width: 1).accessibilityHidden(true) }
    }

    private func processor(_ v: Vitals?) -> String {
        guard let v else { return BarText.none }
        return [v.sensors.chip.map(BarText.degrees), v.sensors.fans.isEmpty ? nil : v.sensors.fans.contains { $0 > 0 } ? "ventilyator aylanyapti" : "ventilyator jim"]
            .compactMap(\.self).joined(separator: ", ")
    }

    private func tile(_ page: BarModel.Page, _ figure: (number: String, unit: String)?, _ note: String, isWarning: Bool = false,
                      @ViewBuilder mark: () -> some View) -> some View {
        BarTile(title: BarText.title(page), number: figure?.number ?? BarText.none, unit: figure?.unit ?? "", note: note, isWarning: isWarning, mark: mark()) { model.page = page }
    }
}

private struct BarTile<Mark: View>: View {
    let title: String, number: String, unit: String, note: String, isWarning: Bool
    let mark: Mark
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(title).font(.ui(12)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary).opacity(hovering ? 1 : 0)
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(number).display(23, digits: true).contentTransition(.numericText())
                    Text(unit).font(.ui(12.5, .medium)).foregroundStyle(.secondary)
                }
                .padding(.top, 1)
                mark.frame(height: 18, alignment: .center).padding(.top, 2)
                Text(note).font(.ui(11.5)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.secondary)).lineLimit(1).padding(.top, 3)
            }
            .padding(.horizontal, 22)
            .padding(.top, 11)
            .padding(.bottom, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.primary.opacity(hovering ? 0.04 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.snappy(duration: 0.3), value: number)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private struct BarRow: View {
    let symbol: String, title: String, value: String
    var isWarning = false
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(width: 18)
                Text(title).font(.ui(13)).fixedSize()
                Spacer(minLength: 10)
                Text(value).font(.ui(12.5, digits: true)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.secondary)).lineLimit(1).truncationMode(.middle)
            }
            .padding(.horizontal, BarFrame.gutter)
            .frame(height: 31)
            .background(.primary.opacity(hovering ? 0.04 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

struct IconButton: View {
    let symbol: String, label: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(.primary.opacity(hovering ? 1 : 0.65))
                .frame(width: 28, height: 28)
                .background(.primary.opacity(hovering ? 0.08 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(label)
    }
}
