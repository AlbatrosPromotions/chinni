import ChinniCore
import SwiftUI

struct BarRoot: View {
    @Environment(BarModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isHome = model.page == nil
        ZStack(alignment: .topLeading) {
            BarRoom()
            BarCube().frame(maxWidth: .infinity, alignment: .topTrailing)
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
        .foregroundStyle(CubeInk.strong)
        .environment(\.isByTheCube, true)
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
                // A long question may take a little more. The cards below give way.
                .frame(minHeight: BarFrame.head, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
            BarCards()
            VStack(spacing: 0) { ForEach(model.shownLines, id: \.self) { line($0) } }
                .padding(.vertical, 5)
            Spacer(minLength: 0)
            foot
        }
        .animation(.snappy(duration: 0.3), value: model.shownTiles)
        .animation(.snappy(duration: 0.3), value: model.shownLines)
    }

    // MARK: The rows

    @ViewBuilder private func line(_ l: BarModel.Line) -> some View {
        switch l {
        case .awake:
            BarRow(line: l, value: BarText.awake(model),
                   deed: model.awakeUntil == nil ? Deed(tr("1 soat uxlatma")) { model.stayAwake(1) } : Deed(tr("Endi uxlasin")) { model.letSleep() }) { model.go(.awake, from: "line-awake") }
        case .ports:
            let idle = model.forgotten
            BarRow(line: l, value: BarText.ports(model.vitals, idle: idle.count), isWarning: !idle.isEmpty,
                   deed: idle.isEmpty ? nil : Deed(tr("Töxtatiş…")) { model.ask(stop: idle, id: "forgotten") }) { model.go(.work, from: "line-ports") }
        case .gadgets:
            let disk = model.slow?.gadgets.first { $0.volume != nil }
            let isLeaving = !model.leaving.isEmpty
            BarRow(line: l, value: isLeaving ? tr("Uzilmoqda") : BarText.gadgets(model.slow?.gadgets), isWarning: !isLeaving && (model.slow?.gadgets.contains(where: \.isLow) ?? false),
                   deed: isLeaving ? nil : disk.map { d in Deed(tr("Diskni uziş")) { model.eject(d) } }) { model.go(.gadgets, from: "line-gadgets") }
        case .trash:
            BarRow(line: l, value: model.trash.map { $0 > 0 ? Format.size($0) : tr("Böş") } ?? BarText.none, deed: BarText.erase(model), shows: true) { BarControl.openTrash() }
        }
    }

    // MARK: The foot

    /// Always the same three words in the same places.
    private var foot: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 20) {
                word(tr("Çinnini oçiş")) { BarControl.openMain("open") }
                Spacer(minLength: 0)
                word(tr("Uxlatiş")) { model.askSleep() }
                word(BarText.title(BarModel.Page.settings)) { model.go(.settings, from: "foot") }
            }
            .padding(.horizontal, BarFrame.gutter)
            .frame(height: BarFrame.foot - 1)
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("panel")) } action: { model.frames["foot"] = $0 }
    }
    private func word(_ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Text(label).font(.ui(.body, .medium)).lineLimit(1).padding(.vertical, 8).padding(.horizontal, 6) }
            .buttonStyle(.words)
            .padding(.horizontal, -6)
    }
}

/// The one sentence, and the one thing to do about it. Questions, answers and a second that has passed appear here too.
private struct BarHeadline: View {
    @Environment(BarModel.self) private var model
    /// As far as the cube lets it.
    private static let width: CGFloat = 194

    var body: some View {
        let v = model.isWhole ? model.vitals : nil, d = v?.diagnosis, freeze = model.freeze
        ZStack(alignment: .topLeading) {
            if let q = model.question {
                block(title(d, freeze), q.text, isSoft: false) { Answers(yes: q.yes) }
            } else if let word = model.word {
                VStack(alignment: .leading, spacing: 0) {
                    heading(title(d, freeze))
                    Said(word: word).padding(.top, 7)
                    if let step = word.step, let label = BarText.step(step) { SmallButton(title: label, isStrong: true) { model.take(step) }.padding(.top, 12) }
                    if let q = word.harsher { SmallButton(title: BarText.brief(q)) { model.ask(q) }.padding(.top, 12) }
                }
                .transition(.opacity.combined(with: .offset(y: -6)))
            } else if let part = model.part {
                block(part.section?.rowTitle ?? "", BarText.about(part, model)) {}
            } else if let pin = model.pin {
                PastHead(second: pin, moment: model.past, measure: model.by).transition(.opacity)
            } else if let freeze {
                // Whoever opens the panel now most likely wants to know this.
                block(title(d, freeze), BarText.ago(freeze.moment.second.at) + ". " + BarText.reason(freeze.moment)) {
                    SmallButton(title: tr("Oşa paytni köriş"), isStrong: true) { see(freeze.moment) }
                }
            } else if model.asksAboutLogin, d?.cause == .fine {
                // Asked while there is nothing else to say.
                block(title(d, nil), tr("Mac yonganda ham çiqib tursinmi?")) {
                    HStack(spacing: 8) {
                        SmallButton(title: tr("Ha"), isStrong: true) { model.setLogin(true) }
                        SmallButton(title: BarText.no) { model.setLogin(false) }
                    }
                }
            } else {
                block(title(d, nil), BarText.reason(d, v, grower: model.growers.first)) {
                    if let d, let step = BarText.step(d.step) { SmallButton(title: step, isStrong: true) { model.take(d.step) } }
                }
            }
        }
        .frame(width: Self.width, alignment: .topLeading)
        .padding(.top, 19)
        .padding(.bottom, 12)
        .animation(.easeOut(duration: 0.2), value: d?.cause)
        .animation(.easeOut(duration: 0.2), value: freeze?.length)
        .animation(.easeOut(duration: 0.15), value: model.pin == nil)
        .animation(.easeOut(duration: 0.12), value: model.part)
        .animation(.snappy(duration: 0.28), value: model.question)
        .animation(.snappy(duration: 0.28), value: model.word)
    }

    private func title(_ d: Diagnosis?, _ freeze: Freeze?) -> String { freeze.map { BarText.froze($0.length) } ?? BarText.title(d, model.vitals?.memory) }
    private func heading(_ text: String) -> some View {
        Text(text).display(.medium).contentTransition(.opacity).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    private func block(_ title: String, _ text: String, isSoft: Bool = true, @ViewBuilder deed: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            heading(title)
            Text(text).lineSpacing(1).foregroundStyle(isSoft ? AnyShapeStyle(.soft) : AnyShapeStyle(.primary)).fixedSize(horizontal: false, vertical: true).padding(.top, 7)
            deed().padding(.top, 12)
        }
        .transition(.opacity)
    }
    /// Here as long as the charts below reach that far, else on the page that goes back an hour.
    private func see(_ m: Moment) {
        let about = Measure(m)
        if model.now.timeIntervalSince(m.second.at) < BarModel.reach { model.hold(m.second, by: about) } else { model.go(about.page, at: m.second) }
    }
}

/// A second that has passed: when it was, and the three who were busiest in it.
private struct PastHead: View {
    let second: Second
    let moment: Moment?
    let measure: Measure
    @Environment(BarModel.self) private var model
    var body: some View {
        let all = moment.map { Array($0.busiest(by: measure.weight).prefix(3)) } ?? []
        VStack(alignment: .leading, spacing: 0) {
            Text(BarText.ago(second.at)).display(.medium, digits: true).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Text(all.isEmpty ? tr("Oşa paytda hamma dastur tinç edi.") : second.isFrozen ? BarText.wasFrozen(second) : BarText.busy(measure))
                .foregroundStyle(second.isFrozen ? AnyShapeStyle(Warn()) : AnyShapeStyle(.soft)).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2).padding(.bottom, 4)
            ForEach(all) { p in PastRow(program: p, value: measure.text(p)) { model.go(measure.page) } }
            DeedWord(deed: Deed(tr("Hozirga qaytiş")) { model.hold(nil) }).padding(.top, 6)
        }
    }
}

/// Leads to the page of that second, where the program can be closed.
private struct PastRow: View {
    let program: Program
    let value: String
    let open: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: open) {
            HStack(spacing: 7) {
                ProgramIcon(program: program)
                Text(BarText.name(program)).font(.ui(.note, .medium)).underline(hovering).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Text(value).font(.ui(.note, digits: true)).foregroundStyle(.soft).fixedSize()
            }
            .frame(height: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointed($hovering)
    }
}

private struct BarRow: View {
    let line: BarModel.Line
    let value: String
    var isWarning = false
    /// For the space bar and the menu. On the page behind the row it is a word like any other.
    let deed: Deed?
    /// There is no page behind this row, so its word stands here.
    var shows = false
    let action: () -> Void
    @Environment(BarModel.self) private var model
    @State private var hovering = false

    var body: some View {
        let id = "line-" + line.rawValue
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: BarText.symbol(line)).font(.system(size: 12, weight: .medium)).foregroundStyle(.soft).frame(width: 18)
                Text(BarText.title(line)).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 10)
                Text(value).font(.ui(.body, digits: true)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.soft)).lineLimit(1).truncationMode(.middle).contentTransition(.numericText())
                if shows, let deed { DeedWord(deed: deed).hidden() }
                Chevron(isLit: hovering)
            }
            .font(.ui(.body))
            .padding(.horizontal, BarFrame.gutter)
            .frame(height: BarFrame.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(CellStyle())
        .overlay(alignment: .trailing) { if shows, let deed { DeedWord(deed: deed).padding(.trailing, BarFrame.gutter + 17) } }
        .spot(id, hovering: hovering, isCell: true, open: action, deed: deed?.act)
        .pointed($hovering)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("panel")) } action: { model.frames[id] = $0 }
        .animation(.snappy(duration: 0.3), value: value)
        .contextMenu {
            if let deed { Button(deed.label, action: deed.act) }
            Button(tr("Yaşiriş")) { model.setShown(id, false) }
            Button(BarText.title(BarModel.Page.settings)) { model.go(.settings, from: id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityActions { if let deed { Button(deed.label, action: deed.act) } }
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
