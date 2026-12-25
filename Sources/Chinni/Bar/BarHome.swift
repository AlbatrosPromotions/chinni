import ChinniCore
import SwiftUI

struct BarRoot: View {
    @Environment(BarModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHome = model.page == nil
        ZStack(alignment: .topLeading) {
            BarRoom()
            BarHome()
                .opacity(isHome ? 1 : 0)
                .allowsHitTesting(isHome)
                .accessibilityHidden(!isHome)
            if let page = model.page {
                BarPage(page: page).id(page)
                    .transition(reduceMotion ? .opacity : .unfold(from: model.origin))
            }
        }
        .coordinateSpace(.named("panel"))
        .frame(width: BarFrame.size.width, height: BarFrame.size.height, alignment: .topLeading)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(duration: 0.4, bounce: 0.06), value: model.page)
        .clipShape(RoundedRectangle(cornerRadius: BarFrame.corner, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: BarFrame.corner, style: .continuous).strokeBorder(.primary.opacity(0.10), lineWidth: 0.5) }
        .font(.ui(.note))
        .environment(\.locale, Format.locale)
    }
}

/// A tile grows into its page, and the page goes back into its tile.
private struct Opening: Shape {
    let origin: CGRect
    var share: Double
    var animatableData: Double { get { share } set { share = newValue } }
    func path(in full: CGRect) -> Path {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * share }
        let r = CGRect(x: mix(origin.minX, full.minX), y: mix(origin.minY, full.minY), width: max(1, mix(origin.width, full.width)), height: max(1, mix(origin.height, full.height)))
        return Path(roundedRect: r, cornerRadius: mix(10, BarFrame.corner), style: .continuous)
    }
}
private struct Unfold: ViewModifier {
    let origin: CGRect
    let share: Double
    func body(content: Content) -> some View { content.clipShape(Opening(origin: origin, share: share)).opacity(share) }
}
private extension AnyTransition {
    @MainActor static func unfold(from origin: CGRect?) -> AnyTransition {
        let at = origin ?? CGRect(x: 0, y: 0, width: BarFrame.size.width, height: BarFrame.head)
        return .modifier(active: Unfold(origin: at, share: 0), identity: Unfold(origin: at, share: 1))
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
            VStack(spacing: 0) { ForEach(model.shownLines, id: \.self) { line($0) } }
                .padding(.vertical, 6)
            Spacer(minLength: 0)
            footer
        }
        .animation(.snappy(duration: 0.3), value: model.shownTiles)
        .animation(.snappy(duration: 0.3), value: model.shownLines)
    }

    // MARK: The rows

    @ViewBuilder private func line(_ l: BarModel.Line) -> some View {
        let v = model.vitals
        switch l {
        case .awake:
            BarRow(line: l, symbol: BarText.symbol(l), value: BarText.awake(model),
                   deed: model.awakeUntil == nil ? Deed(tr("1 soat uxlatma")) { model.stayAwake(1) } : Deed(tr("Endi uxlasin")) { model.letSleep() }) { model.go(.awake, from: "line-awake") }
        case .ports:
            let idle = model.forgotten
            BarRow(line: l, symbol: BarText.symbol(l), value: BarText.ports(v, idle: idle.count), isWarning: !idle.isEmpty,
                   deed: idle.isEmpty ? nil : Deed(tr("Töxtatiş")) { model.ask(stop: idle, id: "forgotten") }) { model.go(.work, from: "line-ports") }
        case .gadgets:
            let disk = model.slow?.gadgets.first { $0.volume != nil }
            BarRow(line: l, symbol: BarText.symbol(l), value: BarText.gadgets(model.slow?.gadgets),
                   deed: disk.map { d in Deed(tr("Diskni uziş")) { model.eject(d) } }) { model.go(.gadgets, from: "line-gadgets") }
        case .trash:
            BarRow(line: l, symbol: BarText.symbol(l), value: model.trash.map { $0 > 0 ? Format.size($0) : tr("Böş") } ?? BarText.none, deed: nil) { BarControl.openTrash() }
        }
    }

    // MARK: The foot

    private var footer: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 6) {
                if model.asksAboutLogin {
                    Text(tr("Mac yonganda ham çiqib tursinmi?")).font(.ui(.note)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    SmallButton(title: tr("Ha"), isStrong: true) { model.setLogin(true) }
                    SmallButton(title: BarText.no) { model.setLogin(false) }
                } else {
                    Button { BarControl.openMain("open") } label: { Text(tr("Çinnini oçiş")).font(.ui(.body, .medium)) }.buttonStyle(.words)
                    Spacer(minLength: 0)
                    FootButton(symbol: "moon", label: tr("Uxlatiş")) { model.askSleep() }
                    FootButton(symbol: "slider.horizontal.3", label: BarText.title(BarModel.Page.settings)) { model.go(.settings, from: "foot") }
                }
            }
            .padding(.horizontal, BarFrame.gutter)
            .frame(height: 48)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("panel")) } action: { model.frames["foot"] = $0 }
    }
}

/// The one sentence, and the one thing to do about it. Questions and answers appear here too.
private struct BarHeadline: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        let v = model.isWhole ? model.vitals : nil, d = v?.diagnosis, freeze = model.freeze
        VStack(alignment: .leading, spacing: 0) {
            Text(freeze.map { BarText.froze($0.length) } ?? BarText.title(d))
                .display(.medium)
                .contentTransition(.opacity)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 194, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
            Group {
                if let q = model.question {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(q.text).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                        Answers(yes: q.yes)
                    }
                    .transition(.opacity.combined(with: .offset(y: -6)))
                } else if let word = model.word {
                    VStack(alignment: .leading, spacing: 11) {
                        Said(word: word)
                        if let step = word.step, let label = BarText.step(step) { SmallButton(title: label, isStrong: true) { model.take(step) } }
                    }
                    .transition(.opacity.combined(with: .offset(y: -6)))
                } else if let freeze {
                    // Whoever opens the panel now most likely wants to know this.
                    VStack(alignment: .leading, spacing: 11) {
                        Text(BarText.ago(freeze.moment.second.at) + ". " + BarText.reason(freeze.moment)).lineSpacing(1).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
                        SmallButton(title: tr("Oşa paytni köriş"), isStrong: true) { model.go(BarText.page(freeze.moment), at: freeze.moment.second) }
                    }
                    .transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 11) {
                        Text(BarText.reason(d, v, grower: model.growers.first)).lineSpacing(1).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
                        if let d, let step = BarText.step(d.step) { SmallButton(title: step, isStrong: true) { model.take(d.step) } }
                    }
                    .transition(.opacity)
                }
            }
            // As far as the plate lets it.
            .frame(width: 208, alignment: .leading)
        }
        .padding(.top, 20)
        .animation(.easeOut(duration: 0.25), value: d?.cause)
        .animation(.easeOut(duration: 0.25), value: freeze?.length)
        .animation(.snappy(duration: 0.28), value: model.question)
        .animation(.snappy(duration: 0.28), value: model.word)
    }
}

// MARK: Tiles

private struct BarTiles: View {
    @Environment(BarModel.self) private var model
    @State private var load: Int?
    @State private var flow: Int?

    /// A press close to a peak means the peak, as on the page it leads to.
    private func meant(_ i: Int?, _ all: [Second], _ m: Measure) -> Second? {
        let columns = all.map(Optional.some)
        return i.flatMap { columns.meant(at: $0, within: 5, by: m.value) }.map { all[$0] }
    }
    /// Two seconds to a point.
    private func points(_ m: Measure) -> [Second] { Second.columns(model.seconds(300), width: 2, count: 150, now: model.now, by: m.value).compactMap(\.self) }

    var body: some View {
        let all = model.shownTiles
        VStack(spacing: 0) {
            ForEach(Array(stride(from: 0, to: all.count, by: 2)), id: \.self) { i in
                HStack(spacing: 0) {
                    tile(all[i]).id(all[i])
                    if i + 1 < all.count {
                        Rectangle().fill(.primary.opacity(0.08)).frame(width: 1).accessibilityHidden(true)
                        tile(all[i + 1]).id(all[i + 1])
                    }
                }
                .frame(height: BarFrame.tile)
                Hairline()
            }
        }
    }

    @ViewBuilder private func tile(_ page: BarModel.Page) -> some View {
        let v = model.vitals
        switch page {
        case .disk:
            BarTile(page: page, alert: BarText.alert(disk: model.disk, model.forecast), figure: model.disk.map { let p = Format.parts($0.free); return (p.number, BarText.free(p.unit)) },
                    deed: Deed(tr("Joy böşatiş")) { model.take(.clean) }) {
                Meter(share: model.used, isWarning: model.disk.map(\.isTight) ?? false)
            }
        case .memory:
            BarTile(page: page, alert: v.flatMap { BarText.alert($0.memory) }, figure: v.map { let p = Format.memoryParts($0.memory.used); return (p.number, BarText.used(p.unit)) },
                    deed: deed(v.map { Diagnosis.relief($0.signs) })) {
                Meter(share: v.map { Double($0.memory.used) / Double(max(1, $0.memory.total)) } ?? 0, isWarning: v?.memory.pressure == .critical)
            }
        case .processor:
            let all = points(.processor), then = load.flatMap { all.indices.contains($0) ? all[$0] : nil }
            BarTile(page: page, title: then.map { BarText.ago($0.at) }, second: meant(load, all, .processor), alert: v.flatMap(BarText.alert(processor:)), figure: ("\(Int(((then?.load ?? model.load) * 100).rounded()))", "%"),
                    note: then.map { BarText.who(model.moment(of: $0)) } ?? BarText.processor(v), deed: then == nil ? deed(v.map { Diagnosis.calm($0.signs) }) : nil) {
                Curve(values: all.map(\.load), room: 150, probe: $load)
            }
        case .battery:
            BarTile(page: page, alert: v?.battery.flatMap(BarText.alert), figure: v?.battery.map { ("\($0.charge)", "%") }, deed: Deed(tr("Quvvatni tejaş")) { BarControl.openSettings(.battery) }) {
                Meter(share: Double(v?.battery?.charge ?? 0) / 100, isWarning: v?.battery.map { $0.charge <= 15 && !$0.isPluggedIn } ?? false)
            }
        case .network:
            let all = points(.network), then = flow.flatMap { all.indices.contains($0) ? all[$0] : nil }
            BarTile(page: page, title: then.map { BarText.ago($0.at) }, second: meant(flow, all, .network), alert: v?.network.security == .open ? tr("himoyasiz") : nil, figure: (then?.down ?? (model.isWhole ? v?.network.down : nil)).map(BarText.speedParts),
                    note: v.map { BarText.link($0.network) } ?? BarText.none,
                    deed: then == nil ? Deed(tr("Tezlikni ölçaş")) { model.go(.network); model.measureSpeed() } : nil, helpsAlert: false) {
                Curve(values: all.map(\.down), ceiling: nil, room: 150, probe: $flow)
            }
        default:
            let idle = model.forgotten
            BarTile(page: .work, alert: idle.isEmpty ? nil : tr("\(idle.count) tasi bekor"), figure: v.map { ("\($0.benches.count)", Language.current == .uz ? "ta" : "") },
                    note: v.map(BarText.work) ?? BarText.none, deed: idle.isEmpty ? nil : Deed(tr("Töxtatiş")) { model.ask(stop: idle, id: "forgotten") }) {
                Meter(share: v.map { Double($0.benches.reduce(0) { $0 + $1.memory }) / Double(max(1, $0.memory.total)) } ?? 0)
            }
        }
    }

    private func deed(_ step: Diagnosis.Step?) -> Deed? {
        guard let step, let label = BarText.step(step) else { return nil }
        return Deed(label) { model.take(step) }
    }
}

/// Quiet while all is well: a name, a number and a line. The rest comes under the pointer, or by itself when something is wrong.
private struct BarTile<Mark: View>: View {
    let page: BarModel.Page
    var title: String?
    /// The past second the pointer is at in the chart. A click there leads to that second.
    var second: Second?
    /// What is wrong, in two or three words. With it the way out is shown at once.
    var alert: String?
    let figure: (number: String, unit: String)?
    var note = ""
    /// Takes the place of the note.
    var deed: Deed?
    /// Whether the deed is the way out of the alert.
    var helpsAlert = true
    @ViewBuilder let mark: Mark
    @Environment(BarModel.self) private var model
    @State private var hovering = false

    var body: some View {
        let id = page.rawValue, isNear = hovering || model.cursor == id
        // Under the pointer a chart speaks of a moment that has passed.
        let alert = title == nil ? alert : nil
        // The sentence at the top may offer the same step already.
        let offered = model.isWhole ? model.vitals.flatMap { BarText.step($0.diagnosis.step) } : nil
        let isLit = deed != nil && (isNear || (alert != nil && helpsAlert && deed?.label != offered))
        Button { model.go(page, at: second) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(title ?? BarText.title(page)).font(.ui(.note, digits: true)).foregroundStyle(.soft).lineLimit(1).layoutPriority(1)
                    Spacer(minLength: 0)
                    if let alert { Text(alert).font(.ui(.small, .semibold)).foregroundStyle(Warn()).lineLimit(1).minimumScaleFactor(0.8) }
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.faint).opacity(hovering ? 1 : 0.7)
                }
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(figure?.number ?? BarText.none).display(.medium, digits: true).contentTransition(.numericText())
                    Text(figure?.unit ?? "").font(.ui(.note, .medium)).foregroundStyle(.soft).lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.top, 1)
                mark.frame(height: 18, alignment: .center).padding(.top, 2)
                Text(note).font(.ui(.small)).foregroundStyle(.soft).lineLimit(1).minimumScaleFactor(0.85)
                    .opacity(isNear && !isLit ? 1 : 0).padding(.top, 3)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottomLeading) {
            if isLit, let deed { DeedLink(deed: deed).padding(.leading, 22).padding(.trailing, 14).padding(.bottom, 6).transition(.opacity.combined(with: .offset(x: -5))) }
        }
        .spot(id, hovering: hovering, corner: 10, inset: CGSize(width: 5, height: 5), open: { model.go(page) }, deed: deed?.act)
        .pointed($hovering)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("panel")) } action: { model.frames[id] = $0 }
        .animation(.easeOut(duration: 0.15), value: isLit)
        .animation(.snappy(duration: 0.3), value: figure?.number)
        .contextMenu {
            if let deed { Button(deed.label, action: deed.act) }
            Button(tr("Yaşiriş")) { model.setShown(id, false) }
            Button(BarText.title(BarModel.Page.settings)) { model.go(.settings, from: id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityActions { if let deed { Button(deed.label, action: deed.act) } }
    }
}

/// The tile's own action, small enough to sit in its last line.
private struct DeedLink: View {
    let deed: Deed
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false
    var body: some View {
        Button(action: deed.act) {
            Text(deed.label)
                .font(.ui(.small, .semibold)).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(hovering ? AnyShapeStyle(.white) : AnyShapeStyle(Palette.mark(scheme)))
                .padding(.horizontal, 8)
                .frame(height: 21)
                .background(Palette.mark(scheme).opacity(hovering ? 0 : 0.13), in: Capsule())
                .background(Palette.glaze.opacity(hovering ? 1 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.leading, -8)
        .pointed($hovering)
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

private struct BarRow: View {
    let line: BarModel.Line
    let symbol: String, value: String
    var isWarning = false
    let deed: Deed?
    let action: () -> Void
    @Environment(BarModel.self) private var model
    @State private var hovering = false

    var body: some View {
        let id = "line-" + line.rawValue, isLit = (hovering || model.cursor == id) && deed != nil
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(.soft).frame(width: 18)
            Text(BarText.title(line)).font(.ui(.body)).lineLimit(1).layoutPriority(1)
            Spacer(minLength: 10)
            if isLit, let deed {
                SmallButton(title: deed.label, action: deed.act).transition(.opacity)
            } else {
                Text(value).font(.ui(.body, digits: true)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.soft)).lineLimit(1).truncationMode(.middle)
                    .contentTransition(.numericText()).transition(.opacity)
            }
        }
        .padding(.horizontal, BarFrame.gutter)
        .frame(height: 34)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .spot(id, hovering: hovering, inset: CGSize(width: 10, height: 0), open: action, deed: deed?.act)
        .pointed($hovering)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("panel")) } action: { model.frames[id] = $0 }
        .animation(.easeOut(duration: 0.12), value: isLit)
        .animation(.snappy(duration: 0.3), value: value)
        .contextMenu {
            if let deed { Button(deed.label, action: deed.act) }
            Button(tr("Yaşiriş")) { model.setShown(id, false) }
            Button(BarText.title(BarModel.Page.settings)) { model.go(.settings, from: id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
        .accessibilityActions { if let deed { Button(deed.label, action: deed.act) } }
    }
}

private struct FootButton: View {
    let symbol: String, label: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium)).accessibilityHidden(true)
                Text(label).font(.ui(.note, .medium)).lineLimit(1).fixedSize()
            }
            .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(.primary.opacity(hovering ? 0.08 : 0), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .pointed($hovering)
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
        .pointed($hovering)
        .help(label)
        .accessibilityLabel(label)
    }
}
