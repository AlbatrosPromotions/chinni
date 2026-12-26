import ChinniCore
import SwiftUI

/// The cards of the first page, two in a row. Every chart covers the same five minutes, so a peak in one stands right above the peak it caused in another.
struct BarCards: View {
    @Environment(BarModel.self) private var model

    var body: some View {
        let all = model.shownTiles, seconds = model.seconds(BarModel.reach)
        VStack(spacing: BarFrame.gap) {
            ForEach(Array(stride(from: 0, to: all.count, by: 2)), id: \.self) { i in
                HStack(spacing: BarFrame.gap) {
                    card(all[i], seconds).id(all[i])
                    if i + 1 < all.count { card(all[i + 1], seconds).id(all[i + 1]) }
                }
                .frame(minHeight: BarFrame.card.lowerBound, maxHeight: BarFrame.card.upperBound)
            }
        }
        .padding(.horizontal, BarFrame.edge)
    }

    @ViewBuilder private func card(_ page: BarModel.Page, _ seconds: [Second]) -> some View {
        let measure: Measure = switch page { case .disk: .disk; case .memory: .memory; case .battery: .power; case .network: .network; case .work: .work; default: .processor }
        BarCard(page: page, strip: Strip(seconds, measure, over: BarModel.reach, now: model.now), last: seconds.last, deed: deed(page)) { read(page, measure, $0, $1, isPast: $2) }
    }

    /// What a card says about a second. `isPast` is false for the present, which knows more than the figures that were written down.
    private func read(_ page: BarModel.Page, _ measure: Measure, _ s: Second?, _ m: Moment?, isPast: Bool) -> BarCard.Said {
        let v = model.vitals
        /// Whoever is behind it, after a warning in fewer words.
        func top(_ alert: String?) -> String? { BarText.top(m, measure).map { alert == nil ? tr("eng köpi \(BarText.name($0))") : tr("köpi \(BarText.name($0))") } }
        switch page {
        case .disk:
            let alert = isPast ? nil : BarText.alert(disk: model.disk, model.forecast), speed = s.map { BarText.speed($0.disk) }
            return .init(figure: model.disk.map { let p = Format.parts($0.free); return (p.number, BarText.free(p.unit)) }, alert: alert, note: alert == nil ? speed.map { tr("öqiş va yoziş \($0)") } : speed)
        case .memory:
            let alert = isPast ? nil : v.flatMap { BarText.alert($0.memory) }
            return .init(figure: (isPast ? s?.memory : v?.memory.used).map { let p = Format.memoryParts($0); return (p.number, BarText.used(p.unit)) }, alert: alert, note: top(alert))
        case .battery:
            let alert = isPast ? nil : v?.battery.flatMap(BarText.alert)
            return .init(figure: v?.battery.map { ("\($0.charge)", "%") }, alert: alert, note: BarText.battery(v?.battery, watts: s?.watts, isPast: isPast || alert != nil))
        case .network:
            let alert = isPast || v?.network.security != .open ? nil : tr("himoyasiz")
            return .init(figure: (isPast ? s?.network : model.isWhole ? v.map { $0.network.down + $0.network.up } : nil).map(BarText.speedParts), alert: alert,
                         note: !isPast && model.isMeasuring ? tr("tezlik ölçanmoqda") : top(alert) ?? (isPast ? tr("heç kim band qilmagan") : v.map { BarText.link($0.network) }))
        case .work:
            let idle = model.forgotten.count
            return .init(figure: v.map { ("\($0.benches.count)", Language.current == .uz ? "ta" : "") }, alert: isPast || idle == 0 ? nil : tr("\(idle) tasi bekor"),
                         note: isPast ? top(nil) ?? tr("heç kim band qilmagan") : idle == 0 ? v.map(BarText.work) : nil)
        default:
            let alert = isPast ? nil : v.flatMap(BarText.alert(processor:))
            return .init(figure: ("\(Int(((isPast ? s?.load : nil) ?? model.load) * 100 + 0.5))", "%"), alert: alert, note: top(alert) ?? tr("heç kim band qilmagan"))
        }
    }

    /// The word at the top right. The processor and the projects have one only while there is something to stop.
    private func deed(_ page: BarModel.Page) -> Deed? {
        guard let v = model.vitals else { return page == .disk ? BarText.brief(.clean).map { Deed($0) { model.take(.clean) } } : nil }
        func deed(_ step: Diagnosis.Step, _ word: String? = nil) -> Deed? { BarText.brief(step).map { label in Deed(word ?? label) { model.take(step) } } }
        switch page {
        case .disk: return deed(.clean)
        case .memory: return deed(Diagnosis.relief(v.signs), tr("Böşatiş…"))
        case .battery: return Deed(tr("Tejaş")) { BarControl.openSettings(.battery) }
        case .network where model.isMeasuring: return Deed(tr("Töxtatiş")) { model.stopMeasuring() }
        case .network: return Deed(BarText.measureSpeed) { model.hold(nil); model.go(.network); model.measureSpeed() }
        case .work: return model.forgotten.isEmpty ? nil : deed(.stop(model.forgotten))
        default: return BarText.alert(processor: v) == nil ? nil : deed(Diagnosis.calm(v.signs))
        }
    }
}

/// One subject: its name and what can be done, a figure, the last five minutes, and who is behind it. All of it always stands in the same place.
private struct BarCard: View {
    struct Said { let figure: (number: String, unit: String)?, alert: String?, note: String? }

    let page: BarModel.Page
    let strip: Strip
    let last: Second?
    let deed: Deed?
    let read: (Second?, Moment?, Bool) -> Said
    @Environment(BarModel.self) private var model
    @State private var hovering = false
    /// The column of the chart the pointer is at.
    @State private var under: Int?

    var body: some View {
        let id = page.rawValue, pinned = strip.place(of: model.pin), seen = under.flatMap { strip.columns[$0] }
        // Each card shows its own highest point near the held second, which is where its dot stands.
        let past = seen ?? pinned.flatMap { strip.columns[$0] } ?? model.pin
        let said = read(past ?? last, past.map(model.moment(of:)) ?? model.lately, past != nil)
        ZStack(alignment: .topLeading) {
            Button { model.go(page) } label: { Color.clear.contentShape(Rectangle()) }.buttonStyle(CellStyle())
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(seen.map { BarText.ago($0.at) } ?? BarText.title(page)).font(.ui(.note, digits: true)).foregroundStyle(.soft).lineLimit(1).allowsHitTesting(false)
                    Spacer(minLength: 6)
                    // Over the chart its place goes to the time of the point.
                    if let deed, seen == nil { DeedWord(deed: deed) }
                }
                .frame(height: 16)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    RollingFigure(text: said.figure?.number ?? BarText.none).display(.medium, digits: true)
                    Text(said.figure?.unit ?? "").font(.ui(.note, .medium)).foregroundStyle(.soft).minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    Chevron(isLit: hovering).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 7.5 }
                }
                .lineLimit(1)
                .frame(height: 26)
                .padding(.top, 3)
                .allowsHitTesting(false)
                Spark(strip: strip, pin: pinned, showsFreeze: model.freeze.map { Measure($0.moment) } == strip.measure, under: $under) { s in
                    under = nil
                    model.hold(s, by: strip.measure)
                }
                .frame(minHeight: 14, maxHeight: .infinity)
                .padding(.top, 5)
                // A long warning stands alone.
                ViewThatFits(in: .horizontal) {
                    note(said)
                    if said.alert != nil, said.note != nil { note(Said(figure: nil, alert: said.alert, note: nil)) }
                }
                .minimumScaleFactor(0.85)
                .font(.ui(.small, digits: true)).foregroundStyle(.soft).lineLimit(1)
                .frame(height: 15)
                .padding(.top, 6)
                .allowsHitTesting(false)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: BarFrame.round, style: .continuous))
        .background { RoundedRectangle(cornerRadius: BarFrame.round, style: .continuous).fill(Pane()) }
        .spot(id, hovering: hovering, corner: BarFrame.round, open: { model.go(page) }, deed: deed?.act)
        .pointed($hovering)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("panel")) } action: { model.frames[id] = $0 }
        .animation(.snappy(duration: 0.3), value: past == nil ? said.figure?.number : nil)
        .contextMenu {
            if let deed { Button(deed.label, action: deed.act) }
            Button(tr("Yaşiriş")) { model.setShown(id, false) }
            Button(BarText.title(BarModel.Page.settings)) { model.go(.settings, from: id) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BarText.title(page))
        .accessibilityValue([said.figure.map { "\($0.number) \($0.unit)" }, said.alert, said.note].compactMap(\.self).joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.go(page) }
        .accessibilityActions { if let deed { Button(deed.label, action: deed.act) } }
    }

    private func note(_ said: Said) -> Text {
        let rest = Text(said.note ?? (said.alert == nil ? BarText.none : ""))
        guard let alert = said.alert else { return rest }
        let warning = Text(alert).fontWeight(.semibold).foregroundStyle(Warn())
        return said.note == nil ? warning : Text("\(warning), \(rest)")
    }
}

/// Digits that roll when they change, as `.numericText` does. That one draws and blurs the text anew for every frame, on the processor, and with six
/// cards it cost twice as much as the rest of the open panel. Here each digit is drawn once and only moved.
private struct RollingFigure: View {
    let text: String
    var body: some View {
        let all = Array(text)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            // Counted from the right, so that ones stay ones when a figure grows longer.
            ForEach(Array(all.indices.reversed()), id: \.self) { place in
                let digit = all[all.count - 1 - place]
                ZStack(alignment: Alignment(horizontal: .center, vertical: .firstTextBaseline)) {
                    Text(String(digit)).fixedSize().id(digit)
                        .transition(.asymmetric(insertion: .offset(y: 9).combined(with: .opacity), removal: .offset(y: -9).combined(with: .opacity)))
                }
            }
        }
    }
}

/// The last five minutes of one figure, small. A press holds that second for the whole panel, and a drag moves it.
private struct Spark: View {
    let strip: Strip
    let pin: Int?
    let showsFreeze: Bool
    @Binding var under: Int?
    let hold: (Second) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var isDragging = false
    /// Room around the line for its dots.
    private static let air: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                context.translateBy(x: Self.air, y: Self.air)
                draw(context, CGSize(width: size.width - Self.air * 2, height: size.height - Self.air * 2))
            }
            .padding(-Self.air)
            .contentShape(Rectangle().inset(by: -4))
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                let i = column(g.location.x, geo.size.width)
                if !isDragging, abs(g.translation.width) < 4 {
                    if g.translation == .zero, let i = strip.meant(i), let s = strip.columns[i] { hold(s) }
                } else {
                    isDragging = true
                    if let s = strip.near(i) { hold(s) }
                }
            }.onEnded { _ in isDragging = false })
            .pointed { at in
                // The pointer shows what a press would hold.
                let i = isDragging ? nil : at.flatMap { strip.meant(column($0.x, geo.size.width)) }
                if under != i { under = i }
            }
        }
        .accessibilityHidden(true)
    }

    private func column(_ x: CGFloat, _ width: CGFloat) -> Int { min(strip.columns.count - 1, max(0, Int((x / width * CGFloat(strip.columns.count - 1)).rounded()))) }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let m = strip.measure, values = strip.columns.map { $0.map { m.height(m.value($0)) } }, top = max(m.height(m.ceiling), (values.compactMap(\.self).max() ?? 0) * 1.06)
        let ink = Palette.cube(scheme), warn = Warn().resolve(in: { var e = EnvironmentValues(); e.colorScheme = scheme; return e }())
        func at(_ i: Int) -> CGPoint { CGPoint(x: CGFloat(i) / CGFloat(values.count - 1) * size.width, y: 1 + (size.height - 2) * (1 - (values[i] ?? 0) / top)) }
        func dot(_ p: CGPoint, _ r: CGFloat, _ color: Color) { context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(color)) }

        for run in strip.runs({ values[$0] != nil }) {
            var line = Path()
            line.addLines(run.map(at))
            if run.count == 1 { line.addLine(to: CGPoint(x: at(run.lowerBound).x + 0.5, y: at(run.lowerBound).y)) }
            var area = line
            area.addLine(to: CGPoint(x: at(run.upperBound - 1).x, y: size.height))
            area.addLine(to: CGPoint(x: at(run.lowerBound).x, y: size.height))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [ink.opacity(0.30), ink.opacity(0.03)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        let frozen = strip.runs { strip.columns[$0]?.isFrozen == true }
        if showsFreeze { for run in frozen where !(pin.map(run.contains) ?? false) { dot(at(run.max { values[$0]! < values[$1]! }!), 3.5, warn) } }
        if let i = under ?? pin, values[i] != nil {
            let p = at(i)
            context.fill(Path(CGRect(x: p.x - 0.5, y: -1, width: 1, height: size.height + 1)), with: .color(.primary.opacity(0.5)))
            dot(p, 3.6, strip.columns[i]!.isFrozen && showsFreeze ? warn : .primary)
        } else if let now = values.lastIndex(where: { $0 != nil }) { dot(at(now), 2.4, ink) }
    }
}
