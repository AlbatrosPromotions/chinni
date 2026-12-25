import ChinniCore
import SwiftUI

/// The three parts of the plate that carry a motif of their own.
enum PlateRing: Int, CaseIterable {
    case rim, wall, well
    var span: ClosedRange<Float> {
        switch self {
        case .rim: 0.708...0.962
        case .wall: 0.500...0.706
        case .well: 0.0...0.496
        }
    }
    static func at(_ r: Double) -> PlateRing? { allCases.first { $0.span.contains(Float(r)) } }

    func words(_ n: Naqsh) -> (name: Phrase, meaning: Phrase) {
        switch self {
        case .rim: (n.rim.name, n.rim.meaning)
        case .wall: (n.wall.name, n.wall.meaning)
        case .well: (n.well.name, n.well.meaning)
        }
    }
}

/// Lies over the plate in "Umumiy": a click on it opens its own page, and there the pointer picks out its parts.
struct PlateDoor: View {
    let place: PlateTarget
    let size: CGSize
    let pointer: CGPoint?
    @Environment(AppModel.self) private var model
    @State private var hovering = false

    var body: some View {
        let isIntro = model.current == .home && model[.home].phase == .intro && !model.isPlateOpen, isOpen = model.current == .home && model.isPlateOpen
        let at = CGPoint(x: place.center.x * size.width, y: place.center.y * size.height), r = place.radius
        ZStack {
            if isIntro {
                Button(action: open) { Circle().fill(.clear).contentShape(Circle()) }
                    .buttonStyle(.plain)
                    .frame(width: r * 2, height: r * 2)
                    .onHover { hovering = $0 }
                    .position(at)
                    .accessibilityHidden(true)
                Button(action: open) { PlateCaption(isLit: hovering) }
                    .buttonStyle(.plain)
                    .onHover { hovering = $0 }
                    .position(x: at.x, y: at.y + r + 34)
                    .transition(.opacity.animation(.easeOut(duration: 0.3)))
            } else if isOpen {
                Circle().fill(.clear).contentShape(Circle())
                    .frame(width: r * 2, height: r * 2)
                    .onContinuousHover { phase in
                        if case .active(let p) = phase { model.plateRing = PlateRing.at(hypot(p.x - r, p.y - r) / r) } else { model.plateRing = nil }
                    }
                    .position(at)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height)
        .onChange(of: isIntro) { hovering = false }
    }

    private func open() { model.showPlate() }
}

private struct PlateCaption: View {
    let isLit: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let life = model.own.life
        HStack(spacing: 6) {
            Text(life.isWiped ? model.own.naqsh.name.text : tr("Öz naqşingiz çang ostida")).font(.ui(13, .medium))
            if let word = life.isWiped ? PlateText.brief(life) : nil { Text(word).font(.ui(13)).foregroundStyle(.secondary) }
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(isLit ? AnyShapeStyle(palette.mark(scheme)) : AnyShapeStyle(.tertiary))
                .offset(x: isLit ? 2 : 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 30)
        .background(.primary.opacity(isLit ? 0.07 : 0), in: Capsule())
        .contentShape(Capsule())
        .animation(.easeOut(duration: 0.18), value: isLit)
        .fixedSize()
    }
}

enum PlateText {
    static func days(_ life: PlateLife) -> Int { Int(life.days + 0.001) }

    /// For the menu bar.
    @MainActor static func line(_ own: OwnPlate) -> String {
        own.life.isWiped ? [own.naqsh.name.text, brief(own.life)].compactMap(\.self).joined(separator: ", ") : tr("Öz naqşingiz çang ostida")
    }
    static func brief(_ life: PlateLife) -> String? {
        if !life.isFresh { return tr("çang bosyapti") }
        return days(life) > 0 ? tr("\(days(life)) toza kun") : tr("kurtak çiqardi")
    }
    static func whole(_ life: PlateLife) -> String {
        guard life.isFresh else { return tr("Disk tölgani sari laganni çang bosyapti, gullari yumildi. Tozalansa, yana oçiladi.") }
        guard let next = life.next else { return tr("\(days(life)) toza kun yiğildi. Lagan töliq gulladi va zarhal bilan bezaldi.") }
        return days(life) == 0 ? tr("Kurtaklar çiqdi. Disk toza tursa, naqş kundan kunga ösadi.")
            : tr("\(days(life)) toza kun yiğildi. Yana \(next.days) kundan keyin: \(next.stage.name).")
    }
}

/// The page of this Mac's own plate.
struct OwnPlateView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let own = model.own, life = own.life
        GeometryReader { geo in
            let big = min(42, geo.size.width * 0.046)
            VStack(alignment: .leading, spacing: 0) {
                if life.isWiped {
                    Headline(text: "\(own.naqsh.school.name.text)\n\(own.naqsh.rim.ofSchool.text)", size: big)
                    Text(own.naqsh.school.story.text)
                        .font(.ui(14)).lineSpacing(4).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 14)
                    VStack(spacing: 0) { ForEach(PlateRing.allCases, id: \.self) { RingRow(ring: $0, words: $0.words(own.naqsh)) } }
                        .padding(.leading, -10)
                        .padding(.top, 18)
                    GrowthLine(life: life).padding(.top, 22)
                    Text(PlateText.whole(life))
                        .font(.ui(13)).lineSpacing(3).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                    HStack(spacing: 10) {
                        if life.isFresh {
                            Button(tr("Ulaşiş")) { model.isSharingPlate = true }
                                .buttonStyle(GlazeButtonStyle())
                                .popover(isPresented: $model.isSharingPlate, arrowEdge: .trailing) { ShareSheet(own: own).environment(\.palette, Palette(own.style)) }
                        } else {
                            Button(tr("Tekşiriş")) { model.scan(.home) }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
                        }
                        Button(tr("Orqaga")) { model.isPlateOpen = false }
                            .buttonStyle(QuietButtonStyle())
                            .keyboardShortcut(.cancelAction)
                    }
                    .padding(.top, 24)
                } else {
                    Headline(text: tr("Öz naqşingiz\nçang ostida"), size: big)
                    Text(tr("Har bir Macʼning öz lagani bor: \(Naqsh.kinds / 1_000_000) milliondan ortiq naqşdan biri. Sizniki birinçi tozalaşdan keyin yuzaga çiqadi, disk toza turgani sari gullaydi."))
                        .font(.ui(14)).lineSpacing(4).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                    HStack(spacing: 10) {
                        Button(tr("Tekşiriş")) { model.scan(.home) }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
                        Button(tr("Orqaga")) { model.isPlateOpen = false }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                    }
                    .padding(.top, 28)
                }
            }
            .frame(width: max(250, geo.size.width * 0.35), alignment: .leading)
            .padding(.leading, Metrics.gutter)
            .frame(maxHeight: .infinity, alignment: .leading)
        }
        .onDisappear { model.plateRing = nil; model.isSharingPlate = false }
    }
}

/// A motif and what it stands for. Under the pointer only its part of the plate keeps its colour.
private struct RingRow: View {
    let ring: PlateRing
    let words: (name: Phrase, meaning: Phrase)
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isLit = model.plateRing == ring
        HStack(alignment: .center, spacing: 12) {
            RingMark(ring: ring, isLit: isLit)
            VStack(alignment: .leading, spacing: 1) {
                Text(words.name.text).font(.ui(13, .semibold))
                Text(words.meaning.text).font(.ui(12)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
        .background(.primary.opacity(isLit ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onHover { model.plateRing = $0 ? ring : model.plateRing == ring ? nil : model.plateRing }
        .animation(.easeOut(duration: 0.16), value: isLit)
        .accessibilityElement(children: .combine)
    }
}

/// A plate drawn in three strokes, one of them painted.
private struct RingMark: View {
    let ring: PlateRing
    let isLit: Bool
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let ink = palette.mark(scheme)
        ZStack {
            Circle().strokeBorder(ink.opacity(ring == .rim ? 1 : 0.22), lineWidth: ring == .rim ? 4.5 : 1)
            Circle().inset(by: 6).strokeBorder(ink.opacity(ring == .wall ? 1 : 0.22), lineWidth: ring == .wall ? 3.5 : 1)
            Circle().inset(by: 9).fill(ink.opacity(ring == .well ? 1 : 0.22))
        }
        .frame(width: 26, height: 26)
        .scaleEffect(isLit ? 1.08 : 1)
        .accessibilityHidden(true)
    }
}

/// From the first bud to the gold: five steps on one stem.
private struct GrowthLine: View {
    let life: PlateLife
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @State private var grown = false

    var body: some View {
        let stages = PlateLife.Stage.allCases, at = life.stage?.rawValue ?? 0, ink = palette.mark(scheme)
        VStack(spacing: 7) {
            GeometryReader { geo in
                let step = (geo.size.width - 22) / CGFloat(stages.count - 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.10)).frame(height: 2).padding(.horizontal, 11)
                    Capsule().fill(ink).frame(width: grown ? step * reached : 0, height: 2).padding(.leading, 11)
                    ForEach(stages, id: \.self) { s in
                        StageMark(stage: s, isReached: s.rawValue <= at && grown, isCurrent: s.rawValue == at)
                            .offset(x: step * CGFloat(s.rawValue))
                            .animation(.spring(duration: 0.5, bounce: 0.3).delay(0.25 + 0.16 * Double(s.rawValue)), value: grown)
                    }
                }
                .frame(height: 22)
            }
            .frame(height: 22)
            GeometryReader { geo in
                // The step reached, and the last one while it is far enough: side by side the two would touch in Russian.
                let step = (geo.size.width - 22) / CGFloat(stages.count - 1), last = stages.count - 1
                ForEach(stages.filter { $0.rawValue == at || $0.rawValue == last && at < last - 1 }, id: \.self) { s in
                    let edge: Alignment = s.rawValue == 0 ? .leading : s.rawValue == last ? .trailing : .center
                    Text(s.name.text).foregroundStyle(s.rawValue == at ? .primary : .secondary).fixedSize()
                        .frame(width: 22, alignment: edge)
                        .offset(x: step * CGFloat(s.rawValue))
                }
            }
            .frame(height: 14)
            .font(.ui(11, .medium))
        }
        .opacity(life.isFresh ? 1 : 0.55)
        .animation(.easeInOut(duration: 1.1).delay(0.25), value: grown)
        .onAppear { grown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stages[at].name.text)
    }

    /// Steps along the stem, with the part of the way to the next one.
    private var reached: CGFloat {
        let stages = PlateLife.Stage.allCases
        guard let s = life.stage else { return 0 }
        guard s.rawValue + 1 < stages.count else { return CGFloat(stages.count - 1) }
        let from = Double(s.day), to = Double(stages[s.rawValue + 1].day)
        return CGFloat(s.rawValue) + CGFloat(min(1, max(0, (life.days - from) / (to - from))))
    }
}

/// The flower at each step, drawn small: more petals, and wider open, with every one.
private struct StageMark: View {
    let stage: PlateLife.Stage
    let isReached: Bool
    let isCurrent: Bool
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let ink = isReached ? palette.mark(scheme) : Color(white: scheme == .dark ? 0.34 : 0.74)
        ZStack {
            Circle().fill(scheme == .dark ? Color(red: 0.07, green: 0.09, blue: 0.14) : Color(red: 0.95, green: 0.955, blue: 0.965))
            Canvas { c, size in
                let m = CGPoint(x: size.width / 2, y: size.height / 2)
                let petals = [1, 2, 3, 6, 8][stage.rawValue], open = [0, 0.55, 0.62, 1.05, 0.79][stage.rawValue], long = [6.4, 7.0, 7.8, 7.8, 8.4][stage.rawValue]
                for i in 0..<petals {
                    let a = petals < 4 ? (Double(i) - Double(petals - 1) / 2) * open * 1.5 : Double(i) / Double(petals) * 2 * .pi
                    let foot = petals < 4 ? CGPoint(x: m.x, y: m.y + 4) : m
                    var p = Path()
                    p.move(to: .zero)
                    p.addQuadCurve(to: CGPoint(x: 0, y: -long), control: CGPoint(x: 3.4, y: -long * 0.5))
                    p.addQuadCurve(to: .zero, control: CGPoint(x: -3.4, y: -long * 0.5))
                    c.fill(p.applying(CGAffineTransform(translationX: foot.x, y: foot.y).rotated(by: a)), with: .color(ink))
                }
                if stage == .gold { c.fill(Path(ellipseIn: CGRect(x: m.x - 2.6, y: m.y - 2.6, width: 5.2, height: 5.2)), with: .color(isReached ? Color(red: 0.90, green: 0.68, blue: 0.27) : ink)) }
            }
        }
        .frame(width: 22, height: 22)
        .overlay { if isCurrent, isReached { Circle().strokeBorder(ink.opacity(0.45), lineWidth: 1).padding(-2.5) } }
        .scaleEffect(isReached ? 1 : 0.86)
    }
}

/// Said once, under the first cleaning.
struct PlateNews: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        HStack(spacing: 8) {
            Text(tr("Laganingizning naqşi çiqdi: \(model.own.naqsh.name).")).foregroundStyle(.secondary)
            Button(tr("Köriş")) {
                model.finish(model.current)
                withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.showPlate() }
            }
            .buttonStyle(.link).foregroundStyle(.primary)
        }
        .font(.ui(13))
    }
}
