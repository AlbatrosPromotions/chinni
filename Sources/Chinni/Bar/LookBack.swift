import AppKit
import ChinniCore
import SwiftUI

/// What a chart of the past is about, and by what the programs behind it are put in order.
enum Measure {
    case processor, memory, disk, network, power
    /// Everything at work for a project.
    case work

    /// What the Mac was short of then.
    init(_ m: Moment) { self = switch m.strain { case .memory: .memory; case .disk: .disk; default: .processor } }
    /// Where the whole of it is told. Projects have no page of the past, but their work shows on the processor.
    var page: BarModel.Page {
        switch self { case .processor, .work: .processor; case .memory: .memory; case .disk: .disk; case .network: .network; case .power: .battery }
    }

    func value(_ s: Second) -> Double {
        switch self {
        case .processor: s.load
        case .memory: Double(s.memory)
        case .disk: s.disk
        case .network: s.network
        case .power: s.watts ?? 0
        case .work: s.tools
        }
    }
    /// Power follows the processor, and macOS counts it for this person's own programs only.
    func weight(_ p: Program) -> Double {
        switch self {
        case .processor, .power: p.cpu
        case .memory: Double(p.memory)
        case .disk: p.disk
        case .network: p.network
        case .work: p.isForProjects ? p.cpu : 0
        }
    }
    @MainActor func text(_ value: Double) -> String {
        switch self {
        case .processor, .work: BarText.percent(value)
        case .memory: Format.memory(Int64(value))
        case .disk, .network: BarText.speed(value)
        case .power: BarText.watts(value)
        }
    }
    @MainActor func text(_ p: Program) -> String {
        switch self {
        case .processor, .power, .work: BarText.percent(p.cpu / Double(max(1, ProcessInfo.processInfo.activeProcessorCount)))
        default: text(weight(p))
        }
    }
    /// Height in the chart. Disk and network range from nothing to thousands of megabytes, so their small values are lifted.
    func height(_ v: Double) -> Double { self == .disk || self == .network ? v.squareRoot() : v }
    /// The chart reaches at least this high, so that a quiet hour looks quiet.
    var ceiling: Double {
        switch self {
        case .processor, .work: 1
        case .memory: Double(ProcessInfo.processInfo.physicalMemory)
        case .disk: 50_000_000
        case .network: 2_000_000
        case .power: 20
        }
    }
}

/// The last while in equal columns, ready to be drawn and pressed.
struct Strip {
    let columns: [Second?], measure: Measure
    private let width: Double, now: Date

    init(_ all: [Second], _ measure: Measure, over time: Double, now: Date) {
        let count = 150
        self.measure = measure
        width = time / Double(count)
        // It ends with the last second written down, or its right end would flicker while the next one is awaited.
        self.now = all.last.map { now.timeIntervalSince($0.at) < 3 ? min($0.at, now) : now } ?? now
        columns = Second.columns(all, width: width, count: count, now: self.now, by: measure.value)
    }

    /// The column a second stands in. It wanders to the left as time goes on.
    func place(of s: Second?) -> Int? {
        guard let s else { return nil }
        let end = (now.timeIntervalSinceReferenceDate / width).rounded(.down), i = Int(((s.at.timeIntervalSinceReferenceDate - min(s.span, 1) / 2) / width).rounded(.down) - end) + columns.count - 1
        return columns.indices.contains(i) ? i : nil
    }
    func near(_ i: Int) -> Second? { columns.isEmpty ? nil : columns[min(columns.count - 1, max(0, i))] }
    /// Where a press at this column leads: a peak or a freeze within ten seconds is what was meant.
    func meant(_ i: Int) -> Int? { columns.meant(at: i, within: max(3, Int((10 / width).rounded())), by: measure.value) }
    /// Columns next to each other that are alike in something.
    func runs(_ isIn: (Int) -> Bool) -> [Range<Int>] {
        var out: [Range<Int>] = []
        for i in columns.indices where isIn(i) {
            if let last = out.last, last.upperBound == i { out[out.count - 1] = last.lowerBound..<i + 1 } else { out.append(i..<i + 1) }
        }
        return out
    }
}

/// The last minutes as a chart that can be pressed and dragged. A press holds that second, and the page shows who was at work in it.
struct LookBack: View {
    let measure: Measure
    @Environment(BarModel.self) private var model
    @State private var under: Int?
    @State private var hovering = false

    var body: some View {
        let strip = Strip(model.seconds(model.stretch.rawValue), measure, over: model.stretch.rawValue, now: model.now), columns = strip.columns, at = strip.place(of: model.pin)
        VStack(alignment: .leading, spacing: 8) {
            PastChart(strip: strip, pin: at, under: $under) { i, isPress in
                under = nil
                if isPress, let i = strip.meant(i) { hold(columns[i]) } else if !isPress { hold(strip.near(i)) }
            }
            .frame(height: 92)
            .spot("chart", hovering: false, inset: CGSize(width: -7, height: -5), open: { hold(columns.compactMap(\.self).max { rank($0) < rank($1) }) })
            .onChange(of: model.steps) { old, new in
                guard model.cursor == "chart" else { return }
                let from = strip.place(of: model.pin) ?? columns.count
                hold(new > old ? columns[min(from + 1, columns.count)...].compactMap(\.self).first : columns[..<max(0, from)].compactMap(\.self).last)
            }
            .preference(key: Reach.self, value: ["chart"])
            .id("chart")
            .accessibilityElement()
            .accessibilityLabel(tr("\(BarText.span(model.stretch.rawValue)) grafigi"))
            .accessibilityValue(line(model.pin) ?? tr("hozir"))
            .accessibilityAdjustableAction { model.cursor = "chart"; model.steps += $0 == .increment ? 1 : -1 }

            ZStack {
                if let said = line(under.flatMap(strip.near) ?? (measure == .disk || measure == .power ? model.pin : nil)) {
                    Text(said).font(.ui(.note, .medium, digits: true)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack { Text(tr("\(BarText.span(model.stretch.rawValue)) oldin")); Spacer(); Text(tr("hozir")) }.font(.ui(.small, digits: true)).foregroundStyle(.soft)
                }
            }
            .frame(height: 16)
            .accessibilityHidden(true)

            HStack(spacing: 14) {
                ForEach(BarModel.Stretch.allCases, id: \.self) { r in
                    Button { model.stretch = r } label: {
                        Text(BarText.span(r.rawValue)).font(.ui(.note, r == model.stretch ? .semibold : .regular))
                            .foregroundStyle(r == model.stretch ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                            .padding(.vertical, 5).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(r == model.stretch ? .isSelected : [])
                }
                Spacer(minLength: 0)
                if model.pin != nil { SmallButton(title: tr("Hozirga qaytiş")) { model.hold(nil) }.transition(.opacity) }
            }
            .frame(height: 28)
            if model.pin == nil {
                if let f = model.freeze { FreezeRow(freeze: f) } else {
                    Text(tr("Grafikni bosing: oşa paytda kim işlagani çiqadi.")).font(.ui(.note)).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: model.pin == nil)
    }

    private func hold(_ s: Second?) { if let s, s != model.pin { model.hold(s, by: measure) } }
    private func rank(_ s: Second) -> Double { (s.isFrozen ? 1e15 : 0) + measure.value(s) }
    private func line(_ s: Second?) -> String? { s.map { "\(BarText.held($0)): \(measure.text(measure.value($0)))" } }
}

/// Draws the columns as one line with the area under it. Orange is where the Mac did not answer.
private struct PastChart: View {
    let strip: Strip
    let pin: Int?
    @Binding var under: Int?
    /// The column, and whether it was pressed or dragged to.
    let press: (Int, Bool) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var isDragging = false
    private var columns: [Second?] { strip.columns }
    private var measure: Measure { strip.measure }

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in draw(context, size) }
                .contentShape(Rectangle().inset(by: -6))
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    let i = Int(g.location.x / geo.size.width * Double(columns.count))
                    if !isDragging, abs(g.translation.width) < 4 {
                        if g.translation == .zero { press(i, true) }
                    } else {
                        isDragging = true
                        press(min(columns.count - 1, max(0, i)), false)
                    }
                }.onEnded { _ in isDragging = false })
                .pointed { p in under = p.map { min(columns.count - 1, max(0, Int($0.x / geo.size.width * Double(columns.count)))) } }
        }
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let step = size.width / Double(columns.count), ink = Palette.cube(scheme), warn = Warn().resolve(in: { var e = EnvironmentValues(); e.colorScheme = scheme; return e }())
        let values = columns.map { $0.map { measure.height(measure.value($0)) } }, top = max(measure.height(measure.ceiling), (values.compactMap(\.self).max() ?? 0) * 1.08)
        func x(_ i: Int) -> Double { (Double(i) + 0.5) * step }
        func y(_ v: Double) -> Double { 2 + (size.height - 3) * (1 - v / top) }

        context.fill(Path(CGRect(x: 0, y: size.height - 1, width: size.width, height: 1)), with: .color(.primary.opacity(0.10)))
        // Where the Mac stood still, from top to bottom.
        for run in strip.runs({ columns[$0]?.isFrozen == true }) {
            let wide = max(4, Double(run.count) * step), mid = (x(run.lowerBound) + x(run.upperBound - 1)) / 2
            context.fill(Path(CGRect(x: mid - wide / 2, y: 0, width: wide, height: size.height)), with: .color(warn.opacity(0.24)))
        }
        for run in strip.runs({ values[$0] != nil }) {
            var line = Path()
            line.addLines(run.map { CGPoint(x: x($0), y: y(values[$0]!)) })
            if run.count == 1 { line.addLine(to: CGPoint(x: x(run.lowerBound) + 0.5, y: y(values[run.lowerBound]!))) }
            var area = line
            area.addLine(to: CGPoint(x: x(run.upperBound - 1), y: size.height - 1))
            area.addLine(to: CGPoint(x: x(run.lowerBound), y: size.height - 1))
            area.closeSubpath()
            context.fill(area, with: .linearGradient(Gradient(colors: [ink.opacity(0.24), ink.opacity(0.04)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        for run in strip.runs({ columns[$0]?.isFrozen == true }) {
            if let pin, run.contains(pin) { continue }
            let peak = run.max { values[$0]! < values[$1]! }!, at = CGPoint(x: x(peak), y: max(4, y(values[peak]!)))
            context.fill(Path(ellipseIn: CGRect(x: at.x - 3.5, y: at.y - 3.5, width: 7, height: 7)), with: .color(warn))
        }
        if let under, under != pin, columns.indices.contains(under) {
            context.fill(Path(CGRect(x: x(under) - 0.5, y: 0, width: 1, height: size.height)), with: .color(.primary.opacity(0.22)))
        }
        if let pin, let v = values[pin] {
            // A freeze is one moment, however many columns it covers.
            let run = strip.runs { columns[$0]?.isFrozen == true }.first { $0.contains(pin) } ?? pin..<pin + 1
            let at = CGPoint(x: (x(run.lowerBound) + x(run.upperBound - 1)) / 2, y: max(5, y(v))), ground: Color = scheme == .dark ? .black : .white, mark = columns[pin]!.isFrozen ? warn : ink
            context.fill(Path(CGRect(x: at.x - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(mark.opacity(0.8)))
            context.fill(Path(ellipseIn: CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12)), with: .color(ground))
            context.fill(Path(ellipseIn: CGRect(x: at.x - 4.5, y: at.y - 4.5, width: 9, height: 9)), with: .color(mark))
        }
    }
}

/// The Mac stood still a while ago: said without being asked, with the way to that moment.
struct FreezeRow: View {
    let freeze: Freeze
    @Environment(BarModel.self) private var model
    var body: some View {
        HStack(spacing: 9) {
            Circle().fill(Warn()).frame(width: 7, height: 7).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(BarText.froze(freeze.length)).font(.ui(.body, .medium))
                Text(BarText.ago(freeze.moment.second.at)).font(.ui(.note, digits: true)).foregroundStyle(.soft)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 6)
            SmallButton(title: tr("Oşa paytni köriş"), isStrong: true) { model.hold(freeze.moment.second, by: Measure(freeze.moment)) }
        }
        .padding(.vertical, 4)
    }
}

/// Who was at work in the held second.
struct Then: View {
    let moment: Moment
    let measure: Measure
    var body: some View {
        let all = moment.busiest(by: measure.weight).prefix(8)
        if let story = BarText.story(moment, measure) { Text(story).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
        if !all.isEmpty {
            Caption(measure == .memory ? tr("Oşa paytda eng köp olganlar") : measure == .power ? tr("Oşa paytda protsessorni band qilganlar") : tr("Oşa paytda eng köp işlatganlar"))
            VStack(spacing: 2) { ForEach(Array(all)) { ThenRow(program: $0, value: measure.text($0), measure: measure) } }
        }
    }
}

/// Its button always stands in the same place, so that nothing jumps under the pointer.
private struct ThenRow: View {
    let program: Program
    let value: String
    let measure: Measure
    @Environment(BarModel.self) private var model
    @State private var hovering = false
    var body: some View {
        let p = program, now = model.running(p), id = "program-\(p.id.pid)", detail = detail(isOpen: now != nil || p.bundle.isEmpty || p.isSystem)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ProgramIcon(program: p)
                VStack(alignment: .leading, spacing: 1) {
                    Text(BarText.name(p)).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                    if let detail { Text(detail).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).truncationMode(.tail) }
                }
                Spacer(minLength: 6)
                Text(value).font(.ui(.body, digits: true)).layoutPriority(1)
                ZStack(alignment: .trailing) {
                    // Holds the place in every row.
                    Text(tr("Yopiş")).font(.ui(.note, .medium)).hidden()
                    if let now { Button { model.ask(quit: now) } label: { Text(tr("Yopiş")).font(.ui(.note, .medium)) }.buttonStyle(.words) }
                }
                .fixedSize()
            }
            .frame(minHeight: detail == nil ? 36 : 44)
            .contentShape(Rectangle())
            .spot(id, hovering: hovering && now != nil, inset: CGSize(width: -7, height: 0), open: now.map { n in { model.ask(quit: n) } })
            Asking(id: id).padding(.leading, 30)
        }
        .pointed($hovering)
        .preference(key: Reach.self, value: now == nil ? [] : [id])
        .id(id)
        .accessibilityElement(children: model.question?.id == id ? .contain : .combine)
        .accessibilityActions { if let now { Button(tr("Yopiş")) { model.ask(quit: now) } } }
    }
    private func detail(isOpen: Bool) -> String? {
        var out = program.inside
        if measure == .memory, program.grown > 200_000_000 { out.append(tr("bir daqiqada +\(Format.memory(program.grown))")) }
        if !isOpen { out.append(tr("hozir yopiq")) }
        return out.isEmpty ? nil : out.joined(separator: ", ")
    }
}
