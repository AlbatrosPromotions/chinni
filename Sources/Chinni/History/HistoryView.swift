import ChinniCore
import SwiftUI

/// Why the disk filled up: the answer in words, a tower for every day of the last month, and who brought what.
struct HistoryView: View {
    let at: CubeLayout
    @Environment(AppModel.self) private var app

    var body: some View {
        let m = app[.history], h = app.history
        ZStack {
            if m.phase == .results {
                HistoryDays(model: h, frame: DaysFrame(h.days, size: at.size)).transition(.opacity)
                HistoryList(model: h, at: at).transition(.opacity)
                CubeHeading(text: HistoryText.headline(h.answer, isTraced: isTraced(h))) {
                    Text(HistoryText.story(h.forecast)).foregroundStyle(isNear(h.forecast) ? AnyShapeStyle(Warn()) : AnyShapeStyle(CubeInk.soft))
                }
                .frame(width: at.size.width - 150)
                .position(x: at.middle, y: at.title)
            } else {
                HistoryStart(model: m, at: at).transition(.opacity)
            }
            CubeBar(title: Section.map.rowTitle) { withAnimation(.easeInOut(duration: 0.35)) { app.current = .map } } words: {
                if m.phase == .results {
                    HistoryBell().padding(.horizontal, 10)
                    if h.isRefreshing {
                        HStack(spacing: 7) {
                            ProgressView().controlSize(.mini)
                            Text(tr("Bugungi holat ölçanyapti")).font(.ui(.body)).foregroundStyle(.soft)
                        }
                        .padding(.horizontal, 10)
                        .transition(.opacity)
                    } else { CubeWord(title: tr("Qayta tekşiriş")) { app.refreshHistory(always: true) } }
                }
            }
            .animation(.easeOut(duration: 0.2), value: h.isRefreshing)
        }
        .environment(\.isByTheCube, true)
        .foregroundStyle(CubeInk.strong)
        .animation(.easeInOut(duration: 0.3), value: m.phase)
        .background {
            Group {
                Button("") {
                    if h.picked == nil { withAnimation(.easeInOut(duration: 0.35)) { app.current = .map } } else { withAnimation(.snappy(duration: 0.25)) { h.picked = nil } }
                }
                .keyboardShortcut(.cancelAction).disabled(m.phase == .scanning)
                Button("") { h.step(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("") { h.step(1) }.keyboardShortcut(.rightArrow, modifiers: [])
            }
            .opacity(0).accessibilityHidden(true)
        }
        .task { app.refreshHistory() }
        .onDisappear { h.hovered = nil; h.lit = nil }
    }

    private func isTraced(_ h: HistoryModel) -> Bool {
        if case .day(let day, _, _) = h.answer { h.ribbon[day]?.isTraced ?? false } else { false }
    }
    private func isNear(_ f: DiskHistory.Forecast) -> Bool { if case .fills(let days, _) = f { days <= Ribbon.sight } else { false } }
}

/// Before the first look, and while it goes on: the cube itself, with what the history will tell.
private struct HistoryStart: View {
    let model: SectionModel
    let at: CubeLayout
    @Environment(AppModel.self) private var app

    var body: some View {
        let isLooking = model.phase == .scanning
        CubeHeading(text: isLooking ? tr("Tekşirilmoqda") : tr("Disk nega tölib qoldi?")) {
            if isLooking { Text(model.progress.path.isEmpty ? tr("Boşlanmoqda") : model.progress.path.replacingOccurrences(of: app.workspace.home.path, with: "~")).truncationMode(.middle) }
            else { Text(model.notice?.text ?? tr("Kim, qaysi kuni, qança joy olganini körasiz")) }
        }
        .frame(width: min(620, at.size.width - 150))
        .position(x: at.middle, y: at.title)
        if !isLooking {
            Text(tr("Oxirgi 30 kun fayllardan tiklanadi, keyin har kun yozib boriladi. Heç narsa öçmaydi."))
                .font(.ui(.body)).foregroundStyle(.soft).multilineTextAlignment(.center).frame(width: 520).position(x: at.middle, y: at.line)
        }
        Group {
            if isLooking { Button(tr("Töxtatiş")) { app.cancel(.history) }.keyboardShortcut(.cancelAction) }
            else { Button(tr("Tekşiriş")) { app.scan(.history) }.keyboardShortcut(.defaultAction).disabled(app.isLooking(.history)) }
        }
        .buttonStyle(CubeButtonStyle())
        .position(x: at.middle, y: at.button)
    }
}

// MARK: The words of the days

/// What stands around the towers, and what the pointer does to them.
private struct HistoryDays: View {
    let model: HistoryModel
    let frame: DaysFrame

    var body: some View {
        let ribbon = model.ribbon, shown = model.hovered ?? model.picked
        ZStack(alignment: .topLeading) {
            Color.clear
            dates(ribbon)
            if let column = shown.flatMap({ ribbon[$0] }) ?? ribbon.peak, let i = ribbon.columns.firstIndex(of: column) {
                let top = frame.top(Float(column.came.last?.to ?? 0)) - (shown == nil ? 0 : 5), line = frame.room.lowerBound - 12
                Group {
                    // From the words down to the tower they are about.
                    Rectangle().fill(CubeInk.soft).opacity(0.35).frame(width: 1, height: max(0, top - line - 7)).offset(x: frame.x(i) - 0.5, y: line + 2)
                    DayTag(column: column)
                        .modifier(Centered(x: frame.x(i), from: DaysFrame.side, to: frame.size.width - DaysFrame.side))
                        .frame(height: 18)
                        .offset(y: line - 19)
                }
                .animation(.snappy(duration: 0.22), value: i)
                // Named once its tower stands there.
                .modifier(Settled(after: shown == nil ? 1.4 : 0))
                .id(model.weaving)
            }
        }
        .contentShape(Path(CGRect(x: 0, y: frame.room.lowerBound - 32, width: frame.size.width, height: frame.room.upperBound - frame.room.lowerBound + 60)))
        .onContinuousHover { phase in
            let day: Int? = if case .active(let p) = phase, p.y > frame.room.lowerBound - 32, p.y < frame.room.upperBound + 28 { frame.day(at: p.x).map { ribbon.columns[$0].day } } else { nil }
            if model.hovered != day { model.hovered = day }
        }
        .pointerStyle(model.hovered == nil ? nil : .link)
        .gesture(SpatialTapGesture().onEnded { tap in
            let day = frame.day(at: tap.location.x).map { ribbon.columns[$0].day }
            withAnimation(.snappy(duration: 0.25)) { model.picked = model.picked == day ? nil : day }
        })
        .accessibilityElement()
        .accessibilityLabel(tr("Diskning oxirgi \(Ribbon.days) kuni"))
        .accessibilityValue((model.picked.flatMap { ribbon[$0] } ?? ribbon.peak).map { "\(HistoryText.name($0.day)): \(HistoryText.added($0.added)), \(HistoryText.removed($0.removed))" } ?? "")
        .accessibilityAdjustableAction { model.step($0 == .increment ? 1 : -1) }
    }

    /// Every Monday, today, and the day the disk is full.
    @ViewBuilder private func dates(_ ribbon: Ribbon) -> some View {
        let last = ribbon.columns.count - 1, today = ribbon.columns[last].day
        ZStack(alignment: .topLeading) {
            ForEach(Array(ribbon.columns.enumerated()).filter { ($0.element.day + 3) % 7 == 0 && $0.offset > 0 && $0.offset < last - 2 }, id: \.element.day) { i, column in
                label(HistoryText.short(column.day), at: frame.x(i))
            }
            label(tr("bugun"), at: frame.x(last), isStrong: true)
            if let ahead = frame.ahead {
                Text(HistoryText.beam(today + ahead))
                    .font(.ui(.small, .semibold))
                    .foregroundStyle(Warn())
                    .fixedSize()
                    .modifier(Centered(x: frame.x(last + ahead), from: frame.x(last) + 34, to: frame.size.width - 16))
            }
        }
        .offset(y: frame.room.upperBound + 10)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    private func label(_ s: String, at x: CGFloat, isStrong: Bool = false) -> some View {
        Text(s)
            .font(.ui(.small, isStrong ? .semibold : .regular))
            .foregroundStyle(isStrong ? CubeInk.strong : CubeInk.soft)
            .fixedSize()
            .modifier(Centered(x: x, from: 12, to: frame.size.width))
    }
}

/// The day and what it brought.
private struct DayTag: View {
    let column: Ribbon.Column
    var body: some View {
        HStack(spacing: 8) {
            Text(HistoryText.name(column.day)).foregroundStyle(.soft)
            if column.added > 0 || column.removed == 0 { Text(HistoryText.added(column.added)).fontWeight(.semibold) }
            if column.removed > 0 { Text(HistoryText.removed(column.removed)).foregroundStyle(.soft) }
        }
        .font(.ui(.note, .medium, digits: true))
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

// MARK: Who brought it

private struct HistoryList: View {
    let model: HistoryModel
    let at: CubeLayout

    var body: some View {
        let rows = model.rows, top = DaysFrame(model.days, size: at.size).room.upperBound + 42
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(model.picked.map { HistoryText.name($0).capitalizedFirst } ?? HistoryText.lastMonth).font(.ui(.body, .semibold)).contentTransition(.opacity)
                if let seam = traced, model.picked == nil {
                    Text(HistoryText.restored(until: seam)).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).help(HistoryText.traced(until: seam))
                }
                if model.picked != nil {
                    Button(HistoryText.all) { withAnimation(.snappy(duration: 0.25)) { model.picked = nil } }.buttonStyle(CubeLinkStyle()).font(.ui(.note))
                }
                Spacer(minLength: 8)
                let added = rows.reduce(0) { $0 + $1.added }, removed = rows.reduce(0) { $0 + $1.removed }
                if added > 0 { Text(HistoryText.added(added)).font(.ui(.body, .semibold, digits: true)) }
                if removed > 0 { Text(HistoryText.removed(removed)).font(.ui(.body, digits: true)).foregroundStyle(.soft) }
            }
            .padding(.horizontal, 20)
            .frame(height: 38)
            Rectangle().fill(CubeInk.soft).opacity(0.18).frame(height: 1).padding(.horizontal, 8)
            if rows.isEmpty {
                Text(HistoryText.nothing).font(.ui(.body)).foregroundStyle(.soft).padding(.top, 34).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { HistoryRow(model: model, sum: $0) }
                        if let seam = traced {
                            Text(HistoryText.traced(until: seam))
                                .font(.ui(.note))
                                .lineSpacing(2)
                                .foregroundStyle(.soft)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                        }
                    }
                    .padding(.top, 6)
                    .padding(.bottom, 26)
                    .background(ThinScroller())
                }
                .mask(ListFade(foot: 26))
                .id(model.picked)
                .transition(.opacity)
            }
        }
        .frame(width: min(860, at.size.width - 2 * DaysFrame.side), height: at.size.height - top)
        .position(x: at.middle, y: (at.size.height + top) / 2)
    }

    /// The first measured day, as long as traced ones are still on the screen.
    private var traced: Int? {
        if let picked = model.picked { return model.ribbon[picked]?.isTraced == true ? model.diary.started : nil }
        return model.ribbon.columns.contains { $0.isTraced && $0.added > 0 } ? model.diary.started : nil
    }
}

private struct HistoryRow: View {
    @Environment(\.colorScheme) private var scheme
    let model: HistoryModel
    let sum: DiskSum
    @Environment(AppModel.self) private var app
    @State private var hovering = false

    var body: some View {
        let place = sum.place, cleaner = place.flatMap { MapModel.cleaner($0.home(app.workspace), home: app.workspace.home.path, isOwn: sum.owner.isPlace) }
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(color).frame(width: 14, height: 14).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(HistoryText.name(sum.owner)).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                Text(detail).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let cleaner {
                Button(cleaner.title) { open(cleaner) }
                    .buttonStyle(CubeLinkStyle()).font(.ui(.note)).fixedSize()
                    .help(MapText.cleanIn(cleaner.title))
            }
            if let place, !place.isEmpty { RevealButton(url: URL(filePath: place.home(app.workspace))) }
            VStack(alignment: .trailing, spacing: 1) {
                if sum.added > 0 { Text(HistoryText.added(sum.added)).font(.ui(.body, .medium, digits: true)) }
                if sum.removed > 0 {
                    Text(HistoryText.removed(sum.removed)).font(.ui(sum.added > 0 ? .small : .body, digits: true)).foregroundStyle(.soft)
                }
            }
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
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
            if let cleaner { open(cleaner) } else if let place { NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: place.home(app.workspace))]) }
        }
    }

    private func open(_ section: Section) {
        if let place = sum.place { app.open(section, at: place.home(app.workspace)) }
    }

    private var color: Color { Color(HistoryModel.inks(scheme == .dark)[model.ink(of: sum.owner)]) }
    private var detail: String {
        let when = model.picked == nil && sum.added > 0 && sum.owner != .small ? HistoryText.most(on: sum.peak) : nil
        return [HistoryText.about(sum.owner) ?? (sum.place == "~" ? nil : sum.place), when].compactMap(\.self).joined(separator: ", ")
    }
}

private extension String {
    /// "~" back to the real home folder.
    func home(_ w: Workspace) -> String { hasPrefix("~") ? w.home.path + dropFirst() : self }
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
        }
        .buttonStyle(CubeLinkStyle())
        .popover(isPresented: $shown, arrowEdge: .bottom) { FillingSwitch().frame(width: 310, alignment: .leading).padding(20) }
    }
}
