import AppKit
import ChinniCore
import SwiftUI

/// The panel under the menu bar: one sentence, one cube, one button. Everything keeps its place on every page.
struct BarRoot: View {
    @Environment(BarModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let words = model.words
        ZStack(alignment: .topLeading) {
            ground
            BarCubeStage().opacity(isCubeShown ? 1 : 0).allowsHitTesting(isCubeShown)
            if model.page == nil { TimeLine(isThin: true).offset(x: 50, y: 440).transition(.opacity) }
            if model.isAll, model.page != .projects { past.transition(.opacity) }
            if model.page == .projects { Projects().transition(.opacity) }
            if model.page == .settings { BarSettings().padding(.top, 112).transition(.opacity) }
            facts(hasDeeds: !words.deeds.isEmpty)
            head(words)
            edges
            deeds(words.deeds)
            foot
        }
        .frame(width: BarFrame.size.width, height: BarFrame.size.height, alignment: .topLeading)
        .environment(\.isByTheCube, true)
        .foregroundStyle(CubeInk.strong)
        .font(.ui(.body))
        .clipShape(RoundedRectangle(cornerRadius: BarFrame.corner, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: BarFrame.corner, style: .continuous).strokeBorder(Color(hex: 0x788cbe, 0.45), lineWidth: 0.5) }
        .coordinateSpace(.named("panel"))
        .animation(.easeOut(duration: 0.2), value: model.page)
        .animation(.easeOut(duration: 0.2), value: model.isAll)
    }
    private var isCubeShown: Bool { !model.isAll && model.page != .settings }

    private var ground: some View {
        let isDark = scheme == .dark
        return LinearGradient(colors: isDark ? [Color(hex: 0x121c38), Color(hex: 0x070c1c)] : [Color(hex: 0xc6d4f1), Color(hex: 0x8ea9e0)], startPoint: .top, endPoint: .bottom)
            .overlay { RadialGradient(colors: isDark ? [Color(hex: 0x3454a0, 0.55), Color(hex: 0x3454a0, 0)] : [Color(hex: 0xe2ebfc, 0.95), Color(hex: 0xe2ebfc, 0)], center: .center, startRadius: 0, endRadius: 330) }
            .accessibilityHidden(true)
    }

    // MARK: Words

    private func head(_ w: BarWords) -> some View {
        VStack(spacing: 2) {
            ViewThatFits(in: .horizontal) {
                Text(w.title).font(.ui(fitting: 31, .light, digits: true)).tracking(-0.37).lineLimit(1).fixedSize()
                Text(w.title).font(.ui(fitting: 26, .light, digits: true)).lineLimit(1).fixedSize()
                Text(w.title).font(.ui(fitting: 21, .regular, digits: true)).lineLimit(2).multilineTextAlignment(.center)
            }
            .contentTransition(.numericText())
            .accessibilityAddTraits([.isHeader, .updatesFrequently])
            if !w.line.isEmpty { Text(w.line).font(.ui(.strong, digits: true)).foregroundStyle(CubeInk.soft).lineLimit(2).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(width: 368)
        .frame(maxWidth: .infinity)
        .offset(y: 34)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var edges: some View {
        if model.page != nil {
            HStack {
                Button { _ = model.back() } label: { HStack(spacing: 3) { Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)); Text(model.backTitle) }.padding(.leading, 6).padding(.trailing, 12) }
                    .buttonStyle(BarEdgeStyle(isMark: true)).place("back", corner: 15) { _ = model.back() }
                Spacer()
                if !model.isAll, model.page != .settings, model.page != .projects {
                    Button { model.go(model.page, all: true) } label: { Text(tr("Hammasi")).padding(.horizontal, 12) }
                        .buttonStyle(BarEdgeStyle()).place("all", corner: 15) { model.go(model.page, all: true) }
                }
            }
            .padding(8)
        }
    }

    private func deeds(_ all: [BarDeed]) -> some View {
        HStack(spacing: 8) {
            ForEach(all.indices, id: \.self) { i in deed(all[i], "deed-\(i)") }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .offset(y: BarFrame.size.height - 50 - 42)
    }

    private func deed(_ d: BarDeed, _ id: String) -> some View {
        Button { d.run() } label: { Text(d.title) }.buttonStyle(BarDeedStyle(isSoft: d.isSoft)).disabled(d.isOff).help(d.help).place(id, corner: 22, run: d.isOff ? nil : d.run)
    }

    private var foot: some View {
        HStack(spacing: 2) {
            Button(action: open) { Text(tr("Cubeamʼni oçiş")).padding(.horizontal, 10) }.buttonStyle(BarEdgeStyle()).place("open", corner: 15, run: open).padding(.leading, -8)
            Spacer()
            sign("moon", tr("Macʼni hozir uxlatiş"), "sleep") { model.askSleep() }
            sign("slider.horizontal.3", tr("Sozlamalar"), "settings") { model.go(model.page == .settings ? nil : .settings) }
        }
        .padding(.leading, 14).padding(.trailing, 8)
        .frame(height: 32)
        .offset(y: BarFrame.size.height - 40)
    }
    private func open() { BarControl.openMain("") }
    private func sign(_ symbol: String, _ title: String, _ id: String, run: @escaping @MainActor () -> Void) -> some View {
        Button(action: run) { Image(systemName: symbol).font(.system(size: 14)).frame(width: 34) }
            .buttonStyle(BarEdgeStyle()).place(id, corner: 15, run: run).help(title).accessibilityLabel(title)
    }

    // MARK: Time, everybody at work, small facts

    private var past: some View {
        let rows = model.rows
        return VStack(spacing: 6) {
            if model.stretch == .week { WeekLine() } else { TimeLine() }
            BarChoice(all: model.page == .disk ? [.minutes, .hour, .week] : [BarModel.Stretch.minutes, .hour], on: model.stretch, id: "span") { BarText.title($0) } choose: { model.stretch = $0 }
        }
        .frame(maxWidth: .infinity)
        .offset(y: 104)
        .overlay(alignment: .topLeading) {
            VStack(spacing: 2) { ForEach(rows) { BarRowView(row: $0).transition(.opacity) } }
                .padding(.horizontal, 14)
                .animation(.snappy(duration: 0.32), value: rows.map(\.id))
                .offset(y: 286)
            if rows.isEmpty, model.page == .network, model.vitals != nil {
                Text(tr("Internetni hozir heç kim köp işlatmayapti")).font(.ui(.body)).foregroundStyle(CubeInk.soft).frame(maxWidth: .infinity).offset(y: 300)
            }
        }
    }

    @ViewBuilder private func facts(hasDeeds: Bool) -> some View {
        let isLow = model.isAll && !hasDeeds, columns = model.isAll ? 3 : 2, cells = model.cells, all = model.isAll && hasDeeds ? Array(cells.prefix(3)) : cells
        if !all.isEmpty {
            VStack(spacing: 6) {
                ForEach(Array(stride(from: 0, to: all.count, by: columns)), id: \.self) { at in
                    HStack(spacing: 6) { ForEach(all[at..<min(all.count, at + columns)]) { BarCellView(cell: $0) } }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: BarFrame.size.height - (isLow ? 60 : 108), alignment: .bottom)
        }
    }
}

// MARK: The cube and the names beside it

private struct BarCubeStage: View {
    @Environment(BarModel.self) private var model
    @State private var hand = BarCubeHand()
    @State private var isNamed = true

    var body: some View {
        let cube = model.cube, place = BarFrame.cube
        ZStack(alignment: .topLeading) {
            BarCubeView(facts: cube, hover: model.over, hand: hand, isCovered: model.isAll || model.page == .settings)
                .frame(width: place.width, height: place.height)
                .contentShape(Rectangle())
                .pointed { p in
                    let s = hand.point(at: p).flatMap { model.name(of: $0)?.run == nil ? nil : $0 }
                    if model.over != s { model.over = s }
                }
                .onTapGesture { model.over.flatMap(model.name)?.run?() }
                .offset(y: place.minY)
                .accessibilityHidden(true)
            // The names of the cube before are gone at once; the new ones come when it has nearly opened.
            Names(cube: cube).animation(nil, value: cube.key).opacity(isNamed ? 1 : 0)
        }
        .onChange(of: cube.key) {
            isNamed = false
            withAnimation(.easeOut(duration: 0.22).delay(0.25)) { isNamed = true }
        }
    }
}

private struct Names: View {
    let cube: BarCube
    @Environment(BarModel.self) private var model
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(BarBody.labels(cube, size: BarFrame.cube.size), id: \.spot) { l in
                if let n = model.name(of: l.spot) { one(l, n) }
            }
        }
        .frame(width: BarFrame.cube.width, height: BarFrame.size.height)
    }

    private func one(_ l: InsideBody.Label, _ n: BarName) -> some View {
        let side = l.side, x = l.at.x, y = l.at.y + BarFrame.cube.minY, isLit = n.isLit || model.over == l.spot
        // From the piece to the edge of the panel, and not a point further.
        let room = side == .left ? x - 8 : side == .right ? BarFrame.size.width - x - 8 : side == .upon || side == .clear ? 98 : 170
        let words = VStack(alignment: side == .left ? .trailing : side == .right ? .leading : .center, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                Text(n.title).font(.ui(fitting: 14.5, isLit ? .semibold : .medium)).lineLimit(1).fixedSize()
                Text(n.title).font(.ui(fitting: 13, .medium)).lineLimit(1).fixedSize()
                Text(n.title).font(.ui(fitting: 13, .medium)).lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(side == .left ? .trailing : side == .right ? .leading : .center)
            }
            Text(n.value).font(.ui(.body, digits: true)).foregroundStyle(side == .upon ? AnyShapeStyle(.white) : AnyShapeStyle(isLit || side == .clear ? CubeInk.strong : CubeInk.soft)).lineLimit(n.isFigure || side == .upon || side == .clear ? 1 : 2).minimumScaleFactor(0.75)
                .multilineTextAlignment(side == .left ? .trailing : side == .right ? .leading : .center)
                .contentTransition(.numericText())
        }
        .foregroundStyle(side == .upon ? AnyShapeStyle(.white) : AnyShapeStyle(CubeInk.strong))
        return Group {
            if let run = n.run {
                Button(action: run) {
                    HStack(spacing: 8) {
                        if let t = n.tick, side != .left { Ticked(isOn: t) }
                        words
                        if let t = n.tick, side == .left { Ticked(isOn: t) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .place("name-\(l.spot)", gap: 6, run: run)
                .pointed { p in if p != nil { model.over = l.spot } else if model.over == l.spot { model.over = nil } }
                .accessibilityAddTraits(n.tick == true ? .isSelected : [])
            } else { words.allowsHitTesting(false) }
        }
        .frame(maxWidth: room, alignment: side == .left ? .trailing : side == .right ? .leading : .center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .modifier(Stands(side: side, x: x, y: y))
    }

    /// Puts it beside its piece, whatever size it has.
    private struct Stands: ViewModifier {
        let side: InsideBody.Label.Side, x: CGFloat, y: CGFloat
        func body(content: Content) -> some View {
            let to: Alignment = switch side { case .left: .trailing; case .right: .leading; case .above: .bottom; case .below: .top; case .upon, .clear: .center }
            Color.clear.frame(width: 1, height: 1).overlay(alignment: to) { content.frame(width: 190, alignment: Alignment(horizontal: to.horizontal, vertical: .center)) }.offset(x: x, y: y)
        }
    }
}

private struct Ticked: View {
    let isOn: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(isOn ? Color(hex: 0x1c4fd6) : scheme == .dark ? Color(hex: 0x0a1432, 0.35) : .white.opacity(0.6))
            .strokeBorder(isOn ? .clear : scheme == .dark ? Color(hex: 0x5b6c9c) : Color(hex: 0x8499cc), lineWidth: 1.6)
            .frame(width: 20, height: 20)
            .overlay { if isOn { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white) } }
            .accessibilityHidden(true)
    }
}

// MARK: Rows and cells

struct BarRowView: View {
    let row: BarRow
    @Environment(BarModel.self) private var model
    @State private var hovering = false
    @State private var hoversDeed = false

    var body: some View {
        HStack(spacing: 10) {
            face.allowsHitTesting(false)
            ZStack {
                if let close = row.close {
                    Button(action: close) {
                        Group { if row.word.isEmpty { Image(systemName: "xmark").font(.system(size: 11, weight: .medium)).frame(width: 28) } else { Text(row.word).font(.ui(.note, .medium)).padding(.horizontal, 9) } }
                            .foregroundStyle(hoversDeed ? AnyShapeStyle(BarInk.onButton) : AnyShapeStyle(row.word.isEmpty ? CubeInk.soft : CubeInk.mark))
                            .frame(height: 28)
                            .background(hoversDeed ? BarInk.button : BarInk(light: .clear, dark: .clear), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .pointed($hoversDeed)
                    .place("row-\(row.id)", corner: 16, run: close)
                    .accessibilityLabel("\(row.name): \(row.word.isEmpty ? tr("Yopiş") : row.word)")
                }
            }
            .frame(minWidth: 28)
        }
        .padding(.leading, row.isInside ? 40 : 6).padding(.trailing, 6)
        .frame(height: 39)
        // Beneath everything, but above the ground of the row, which would take the press.
        .background { if let open = row.open { Button(action: open) { Color.clear.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHidden(true) } else { Color.clear.contentShape(Rectangle()) } }
        .background(hovering ? BarInk.cell : BarInk(light: .clear, dark: .clear), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .modifier(Opens(id: "open-\(row.id)", run: row.open))
        .pointed { p in
            hovering = p != nil
            if p != nil { model.chosen = row.id } else if model.chosen == row.id { model.chosen = nil }
        }
        .help(row.detail)
        .accessibilityElement(children: .contain)
    }
    /// Everything but the button at its end.
    @ViewBuilder private var face: some View {
        icon
        VStack(alignment: .leading, spacing: 0) {
            Text(row.name).font(.ui(fitting: 14.5, .medium)).lineLimit(1).truncationMode(.middle)
            if !row.detail.isEmpty { Text(row.detail).font(.ui(.small)).foregroundStyle(row.isWarning ? AnyShapeStyle(BarInk.bad) : AnyShapeStyle(CubeInk.soft)).lineLimit(1).minimumScaleFactor(0.85).truncationMode(.tail) }
        }
        .frame(width: row.share == nil ? nil : 112, alignment: .leading)
        if let share = row.share {
            Capsule().fill(BarInk.track).frame(height: 7)
                .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(BarInk.bar).frame(width: g.size.width * min(1, max(0.03, share))) } }
                .animation(.snappy(duration: 0.45), value: share)
                .accessibilityHidden(true)
        } else { Spacer(minLength: 0) }
        if !row.value.isEmpty { Text(row.value).font(.ui(.body, digits: true)).lineLimit(1).fixedSize().frame(minWidth: row.share == nil ? 0 : 62, alignment: .trailing) }
    }

    private struct Opens: ViewModifier {
        let id: String, run: (@MainActor () -> Void)?
        func body(content: Content) -> some View { if let run { content.place(id, corner: 12, run: run).accessibilityAction { run() } } else { content } }
    }

    @ViewBuilder private var icon: some View {
        switch row.icon {
        case .program(let p): ProgramIcon(program: p)
        case .symbol(let s): Image(systemName: s).font(.system(size: 12, weight: .medium)).foregroundStyle(CubeInk.soft).frame(width: 26, height: 26).background(BarInk.cell, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        case .port(let n): Text(String(n)).font(.ui(.note, .medium, digits: true)).foregroundStyle(CubeInk.mark).frame(width: 46, height: 26).background(BarInk.cell, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        case .none: EmptyView()
        }
    }
}

private struct BarCellView: View {
    let cell: BarCell
    @Environment(BarModel.self) private var model
    @State private var hovering = false

    var body: some View {
        let isCopied = cell.kind == .copy && model.copied == cell.value
        Group {
            if cell.kind == .awake { awake } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text(cell.name).font(.ui(.small)).foregroundStyle(CubeInk.soft).lineLimit(1).minimumScaleFactor(0.8).padding(.trailing, cell.run == nil || cell.kind == .deed ? 0 : 16)
                    if cell.kind == .cores { CoreBars(cores: model.vitals?.load.cores ?? []) } else {
                        Text(isCopied ? tr("Nusxalandi") : cell.value).font(.ui(.body, .semibold, digits: true)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(cell.isBad ? AnyShapeStyle(BarInk.bad) : cell.kind == .deed ? AnyShapeStyle(CubeInk.mark) : AnyShapeStyle(CubeInk.strong))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .overlay(alignment: .topTrailing) { sign(isCopied).foregroundStyle(CubeInk.mark).opacity(0.75).padding(.top, 1).padding(.trailing, 8) }
            }
        }
        .frame(height: 45)
        .background(hovering && cell.run != nil ? BarInk.lit : BarInk.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .pointed($hovering)
        .onTapGesture { cell.run?() }
        .modifier(Reached(id: "cell-\(cell.name)", run: cell.run))
        .help(cell.help)
        .contextMenu { ForEach(Array(cell.also.enumerated()), id: \.offset) { Button($1.title, action: $1.run) } }
        .accessibilityElement(children: cell.kind == .awake ? .contain : .combine)
        .accessibilityAddTraits(cell.run == nil ? [] : .isButton)
        .accessibilityHint(cell.kind == .copy ? tr("Nusxa oliş") : cell.help)
    }
    private struct Reached: ViewModifier {
        let id: String, run: (@MainActor () -> Void)?
        func body(content: Content) -> some View { if let run { content.place(id, corner: 14, run: run) } else { content } }
    }
    @ViewBuilder private func sign(_ isCopied: Bool) -> some View {
        switch cell.kind {
        case .copy: Image(systemName: isCopied ? "checkmark" : "square.on.square").font(.system(size: 10.5, weight: .medium))
        case .go: Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
        case .again: Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .medium)).symbolEffect(.rotate, isActive: model.isJoining)
        case .fact, .deed, .cores, .awake: EmptyView()
        }
    }

    private var awake: some View {
        HStack(spacing: 6) {
            Text(cell.name).font(.ui(.body)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            BarChoice(all: [0, 1, 4, -1], on: hours, id: "awake", title: Self.name, choose: choose)
        }
        .padding(.leading, 12).padding(.trailing, 8)
    }
    private static func name(_ hours: Int) -> String { hours == 0 ? BarText.no : hours < 0 ? tr("Doim") : tr("\(hours) soat") }
    private func choose(_ hours: Int) { if hours == 0 { model.letSleep() } else { model.stayAwake(hours < 0 ? nil : Double(hours)) } }
    private var hours: Int { model.awakeUntil.map { $0 == .distantFuture ? -1 : $0.timeIntervalSinceNow > 3600 ? 4 : 1 } ?? 0 }
}

/// Every project that runs something, and the ports that stand open.
private struct Projects: View {
    @Environment(BarModel.self) private var model
    var body: some View {
        let rows = model.rows, height: CGFloat = model.words.deeds.isEmpty ? 440 : 386
        Group {
            if CGFloat(rows.count) * 41 + 8 <= height { list(rows) } else {
                ScrollViewReader { reader in
                    ScrollView { list(rows) }
                        .scrollIndicators(.never)
                        .onChange(of: model.cursor) { _, c in if let c { reader.scrollTo(c) } }
                }
            }
        }
        .frame(height: height, alignment: .top)
        .offset(y: 116)
    }
    private func list(_ rows: [BarRow]) -> some View {
        VStack(spacing: 2) { ForEach(rows) { BarRowView(row: $0) } }.padding(.horizontal, 14).padding(.vertical, 4)
            .animation(.snappy(duration: 0.28), value: rows.map(\.id))
    }
}
