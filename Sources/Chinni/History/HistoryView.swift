import ChinniCore
import SwiftUI

/// Why the disk filled up: the answer in words, the last month as a woven ribbon, and who brought what.
struct HistoryView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HistoryHeader()
                RibbonStage(model: app.history)
                    .frame(height: min(290, max(218, geo.size.height * 0.36)))
                    // The cloth may reach a little past the panel under it, never past the window.
                    .padding(.horizontal, -RibbonFrame.side)
                    .padding(.top, 8)
                    .zIndex(1)
                HistoryList(model: app.history)
                    .padding(.top, 10)
            }
            .padding(.leading, 20)
            .padding(.trailing, 28)
            .padding(.bottom, 20)
        }
        .background {
            Group {
                Button("") { withAnimation(.snappy(duration: 0.25)) { app.history.picked = nil } }.keyboardShortcut(.cancelAction)
                Button("") { app.history.step(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { app.history.step(1) }.keyboardShortcut(.rightArrow, modifiers: [])
            }
            .opacity(0).accessibilityHidden(true)
        }
        .task { app.refreshHistory() }
    }
}

private struct HistoryHeader: View {
    private static let height: CGFloat = 180
    @Environment(AppModel.self) private var app

    var body: some View {
        let h = app.history
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: DisplayType.lineGap(31)) {
                ForEach(HistoryText.headline(h.answer, isTraced: isTraced(h)), id: \.self) { line in
                    Text(line).display(31).lineLimit(1).minimumScaleFactor(0.55)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(HistoryText.story(h.forecast))
                .font(.ui(13))
                .lineSpacing(2)
                .foregroundStyle(isNear(h.forecast) ? AnyShapeStyle(Warn()) : AnyShapeStyle(.secondary))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 9)
            HStack(spacing: 14) {
                if h.isRefreshing {
                    HStack(spacing: 7) {
                        ProgressView().controlSize(.mini)
                        Text(tr("Bugungi holat ölçanyapti"))
                    }
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
                } else {
                    Button(tr("Qayta tekşiriş")) { app.refreshHistory(always: true) }.buttonStyle(.link).foregroundStyle(.primary)
                }
                HistoryBell()
            }
            .font(.ui(13))
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 44)
        // Room for the plate resting in the corner.
        .padding(.trailing, 232)
        // Even with short words the name of a day must stay clear of the plate's lower rim.
        .frame(minHeight: Self.height, alignment: .top)
        .animation(.easeOut(duration: 0.2), value: h.isRefreshing)
    }

    private func isTraced(_ h: HistoryModel) -> Bool {
        if case .day(let day, _, _) = h.answer { h.ribbon[day]?.isTraced ?? false } else { false }
    }
    private func isNear(_ f: DiskHistory.Forecast) -> Bool { if case .fills(let days, _) = f { days <= Ribbon.sight } else { false } }
}

// MARK: The ribbon with its words

private struct RibbonStage: View {
    let model: HistoryModel
    @State private var pointer: CGPoint?
    @State private var isPressed = false

    var body: some View {
        GeometryReader { geo in
            let f = RibbonFrame(geo.size, ahead: model.ribbon.ahead), shown = model.hovered ?? model.picked
            ZStack(alignment: .topLeading) {
                RibbonCloth(target: RibbonTarget(ribbon: model.ribbon, weaving: model.weaving, pick: shown, lit: model.lit.map(model.ink)), pointer: pointer)
                    .accessibilityHidden(true)
                RibbonDates(ribbon: model.ribbon, frame: f, shown: shown)
                if let column = shown.flatMap({ model.ribbon[$0] }) ?? model.ribbon.peak, let i = model.ribbon.columns.firstIndex(of: column) {
                    DayTag(column: column)
                        .modifier(Centered(x: f.x(i), from: f.left, to: geo.size.width))
                        .frame(height: RibbonFrame.above - 6, alignment: .bottom)
                        .animation(.snappy(duration: 0.22), value: i)
                        // Named once its motif stands there.
                        .modifier(Settled(after: shown == nil ? RibbonWeaver.duration * 0.85 : 0))
                        .id(model.weaving)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let p) = phase {
                    pointer = p
                    let day = p.y < f.bottom + 20 ? f.column(at: p.x).map { model.ribbon.columns[$0].day } : nil
                    if model.hovered != day { model.hovered = day }
                } else {
                    pointer = nil
                    model.hovered = nil
                }
            }
            .pointerStyle(model.hovered == nil ? nil : .link)
            .gesture(SpatialTapGesture().onEnded { tap in
                let day = f.column(at: tap.location.x).map { model.ribbon.columns[$0].day }
                withAnimation(.snappy(duration: 0.25)) { model.picked = model.picked == day ? nil : day }
            })
        }
        .accessibilityElement()
        .accessibilityLabel(tr("Diskning oxirgi \(Ribbon.days) kuni"))
        .accessibilityValue((model.picked.flatMap { model.ribbon[$0] } ?? model.ribbon.peak).map { "\(HistoryText.name($0.day)): \(HistoryText.added($0.added)), \(HistoryText.removed($0.removed))" } ?? "")
        .accessibilityAdjustableAction { model.step($0 == .increment ? 1 : -1) }
    }
}

/// The day and what it brought, standing over its column.
private struct DayTag: View {
    let column: Ribbon.Column
    var body: some View {
        HStack(spacing: 8) {
            Text(HistoryText.name(column.day)).foregroundStyle(.secondary)
            if column.added > 0 || column.removed == 0 { Text(HistoryText.added(column.added)).fontWeight(.semibold) }
            if column.removed > 0 { Text(HistoryText.removed(column.removed)).foregroundStyle(.secondary) }
        }
        .font(.ui(12, .medium, digits: true))
        .lineLimit(1)
        .fixedSize()
        .contentTransition(.numericText())
    }
}

/// Centres something over a point, but never lets it leave the stage.
private struct Centered: ViewModifier {
    let x: CGFloat, from: CGFloat, to: CGFloat
    @State private var width: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .offset(x: min(max(from, x - width / 2), max(from, to - width)))
    }
}

/// Dates under the cloth: every Monday, today, and the day the disk is full.
private struct RibbonDates: View {
    let ribbon: Ribbon
    let frame: RibbonFrame
    let shown: Int?

    var body: some View {
        let last = ribbon.columns.count - 1, today = ribbon.columns[last].day
        ZStack(alignment: .topLeading) {
            ForEach(Array(ribbon.columns.enumerated()).filter { ($0.element.day + 3) % 7 == 0 && $0.offset > 0 && $0.offset < last - 3 }, id: \.element.day) { i, column in
                label(HistoryText.short(column.day), at: frame.x(i))
            }
            label(tr("bugun"), at: frame.x(last), isStrong: true)
            if let beam = frame.beam, let ahead = frame.ahead {
                Text(HistoryText.beam(today + ahead))
                    .font(.ui(11, .semibold))
                    .foregroundStyle(Warn())
                    .fixedSize()
                    .modifier(Centered(x: beam, from: frame.right + 30, to: frame.size.width - RibbonFrame.side + 6))
            }
        }
        .offset(y: frame.bottom + 9)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    private func label(_ s: String, at x: CGFloat, isStrong: Bool = false) -> some View {
        Text(s)
            .font(.ui(11, isStrong ? .semibold : .regular))
            .foregroundStyle(isStrong ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .fixedSize()
            .modifier(Centered(x: x, from: 0, to: frame.size.width))
    }
}

// MARK: Who brought it

private struct HistoryList: View {
    let model: HistoryModel
    @Environment(AppModel.self) private var app

    var body: some View {
        let rows = model.rows, most = max(1, rows.first?.added ?? 1)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(model.picked.map { HistoryText.name($0).capitalizedFirst } ?? HistoryText.lastMonth).font(.ui(13, .semibold)).contentTransition(.opacity)
                if let seam = traced, model.picked == nil {
                    Text(HistoryText.restored(until: seam)).font(.ui(12)).foregroundStyle(.secondary).lineLimit(1).help(HistoryText.traced(until: seam))
                }
                if model.picked != nil {
                    Button(HistoryText.all) { withAnimation(.snappy(duration: 0.25)) { model.picked = nil } }.buttonStyle(.link).font(.ui(12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                let added = rows.reduce(0) { $0 + $1.added }, removed = rows.reduce(0) { $0 + $1.removed }
                if added > 0 { Text(HistoryText.added(added)).font(.ui(13, .semibold, digits: true)) }
                if removed > 0 { Text(HistoryText.removed(removed)).font(.ui(13, digits: true)).foregroundStyle(.secondary) }
            }
            .padding(.horizontal, 20)
            .frame(height: 42)
            Divider().opacity(0.6)
            if rows.isEmpty {
                Text(HistoryText.nothing).font(.ui(13)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { HistoryRow(model: model, sum: $0, most: most) }
                        if let seam = traced {
                            Text(HistoryText.traced(until: seam))
                                .font(.ui(12))
                                .lineSpacing(2)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .id(model.picked)
                .transition(.opacity)
            }
        }
        .modifier(Panel())
    }

    /// The first measured day, as long as traced ones are still on the screen.
    private var traced: Int? {
        if let picked = model.picked { return model.ribbon[picked]?.isTraced == true ? model.diary.started : nil }
        return model.ribbon.columns.contains { $0.isTraced && $0.added > 0 } ? model.diary.started : nil
    }
}

private struct HistoryRow: View {
    let model: HistoryModel
    let sum: DiskSum
    let most: Int64
    @Environment(AppModel.self) private var app
    @State private var hovering = false

    var body: some View {
        let place = sum.place, cleaner = place.flatMap { MapModel.cleaner($0.home(app.workspace), home: app.workspace.home.path, isOwn: sum.owner.isPlace) }
        HStack(spacing: 12) {
            Cypress().fill(color).frame(width: 11, height: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(HistoryText.name(sum.owner)).font(.ui(13, .medium)).lineLimit(1).truncationMode(.middle)
                Text(detail).font(.ui(11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if hovering {
                if let place, !place.isEmpty { RevealButton(url: URL(filePath: place.home(app.workspace))) }
                if let cleaner {
                    Button { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { app.current = cleaner } } label: {
                        HStack(spacing: 5) {
                            Text(cleaner.title)
                            Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold))
                        }
                        .font(.ui(12, .medium))
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.primary.opacity(0.07), in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(MapText.cleanIn(cleaner.title))
                }
            }
            VStack(alignment: .trailing, spacing: 1) {
                if sum.added > 0 { Text(HistoryText.added(sum.added)).font(.ui(13, .medium, digits: true)) }
                if sum.removed > 0 {
                    Text(HistoryText.removed(sum.removed)).font(.ui(sum.added > 0 ? 11 : 13, digits: true)).foregroundStyle(.secondary)
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .contentShape(Rectangle())
        .modifier(RowBackground(hovering: hovering))
        .onHover { inside in
            hovering = inside
            if inside { model.lit = sum.owner } else if model.lit == sum.owner { model.lit = nil }
        }
        .onDisappear { if model.lit == sum.owner { model.lit = nil } }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: cleaner?.title ?? tr("Finderʼda körsatiş")) {
            if let cleaner { app.current = cleaner } else if let place { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: place.home(app.workspace))]) }
        }
    }

    private var color: Color {
        let c = HistoryModel.inks[model.ink(of: sum.owner)]
        return Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }
    private var detail: String {
        let when = model.picked == nil && sum.added > 0 && sum.owner != .small ? HistoryText.most(on: sum.peak) : nil
        return [HistoryText.about(sum.owner) ?? (sum.place == "~" ? nil : sum.place), when].compactMap(\.self).joined(separator: ", ")
    }
}

private extension String {
    /// "~" back to the real home folder.
    func home(_ w: Workspace) -> String { hasPrefix("~") ? w.home.path + dropFirst() : self }
}

/// The same motif that stands on the cloth.
struct Cypress: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let steps = 24
        func half(_ t: CGFloat) -> CGFloat { sqrt(max(0, 1 - t)) * (0.80 + 0.34 * t) * (0.72 + 0.28 * min(1, max(0, (t + 0.1) / 0.2))) * r.width / 2 }
        p.move(to: CGPoint(x: r.midX - half(0), y: r.maxY))
        for i in 1...steps { let t = CGFloat(i) / CGFloat(steps); p.addLine(to: CGPoint(x: r.midX - half(t), y: r.maxY - t * r.height)) }
        for i in (0..<steps).reversed() { let t = CGFloat(i) / CGFloat(steps); p.addLine(to: CGPoint(x: r.midX + half(t), y: r.maxY - t * r.height)) }
        p.closeSubpath()
        return p
    }
}

// MARK: Keeping it up

/// What goes on by itself: the page of each day, and the word before the disk is full.
private struct HistoryBell: View {
    @Environment(Watch.self) private var watch
    @State private var shown = false
    var body: some View {
        Button { shown.toggle() } label: {
            HStack(spacing: 5) {
                Image(systemName: watch.warns ? "bell.fill" : "bell").font(.system(size: 11, weight: .medium))
                Text(tr("Ogohlantiriş"))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $shown, arrowEdge: .bottom) { FillingSwitch().frame(width: 290, alignment: .leading).padding(20) }
    }
}
