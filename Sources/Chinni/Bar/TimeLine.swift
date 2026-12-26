import ChinniCore
import SwiftUI

/// The last minutes as a line of light. On every peak stands the app that made it, and a press stops at that second.
/// Thin, it lies under the cube, and a press opens that second on its page.
struct TimeLine: View {
    var isThin = false
    @Environment(BarModel.self) private var model
    /// The share of the row under the pointer.
    @State private var portion: [Double] = []
    @State private var isDragging = false
    @State private var kept = Kept()

    private var size: CGSize { isThin ? CGSize(width: 300, height: 62) : CGSize(width: 372, height: 140) }
    private var icon: CGFloat { isThin ? 18 : 24 }
    nonisolated static let pad: CGFloat = 12

    var body: some View {
        let m = model.measure, time = isThin ? BarModel.Stretch.minutes.rawValue : model.stretch.rawValue
        let line = line(m, time), strip = line.strip, shape = line.shape, at = strip.place(of: model.second)
        ZStack(alignment: .topLeading) {
            LineOfLight(shape: shape, at: at, portion: portion).frame(width: size.width, height: size.height)
            ForEach(line.flags, id: \.at) { f in Flag(program: f.program, isFrozen: f.isFrozen, size: icon).offset(x: f.x - icon / 2, y: f.y) }
                .allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .contentShape(Rectangle())
        .pointed { p in
            guard !isDragging else { return }
            model.point(p.flatMap { strip.near(shape.column($0.x)) })
        }
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            guard !isThin, isDragging || abs(g.translation.width) > 3 else { return }
            isDragging = true
            if let s = strip.near(shape.column(g.location.x)), s != model.pin { model.hold(s) }
        }.onEnded { g in
            defer { isDragging = false }
            guard !isDragging, let i = strip.meant(shape.column(g.location.x)), let s = strip.columns[i] else { return }
            if isThin { model.go(m.page, all: true, at: s) } else { model.hold(i >= strip.columns.count - 2 ? nil : s) }
        })
        .place(isThin ? "thin" : BarModel.line, corner: 12) {
            // Return goes to what stands out most.
            guard let s = strip.columns.compactMap(\.self).max(by: { rank($0, m) < rank($1, m) }) else { return }
            if isThin { model.go(m.page, all: true, at: s) } else { model.hold(s) }
        }
        .onChange(of: model.steps) { old, new in
            guard !isThin, model.cursor == BarModel.line else { return }
            let from = strip.place(of: model.pin) ?? strip.columns.count, columns = strip.columns, by = max(1, abs(new - old))
            let next = new > old ? columns[min(from + by, columns.count)...].compactMap(\.self).first : columns[..<max(0, from - by + 1)].compactMap(\.self).last
            // Past the right end is the present.
            if let next { model.hold(next) } else if new > old { model.hold(nil) }
        }
        .onChange(of: model.chosen) { _, id in
            guard !isThin, let id, id.hasPrefix("program-"), let pid = pid_t(id.dropFirst(8)) else { portion = []; return }
            portion = strip.columns.map { s in
                guard let s, let p = model.moment(of: s)?.programs.first(where: { $0.id.pid == pid }) else { return 0 }
                return m.weight(p) / (m == .processor || m == .power ? Measure.cores : 1)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(tr("\(BarText.span(time)) grafigi"))
        .accessibilityValue(model.second.map { "\(BarText.ago($0.at)), \(m.text(m.value($0)))" } ?? tr("hozir"))
        .accessibilityAdjustableAction { model.cursor = BarModel.line; model.move(by: $0 == .increment ? 1 : -1) }
    }
    /// An hour is 3600 seconds to go through. The pointer moves sixty times in one of them, and nothing in the line changes by that.
    @MainActor private final class Kept { var made: (now: Date, measure: Measure, time: Double, line: Line)? }
    private struct Line { let strip: Strip, shape: Shape, flags: [Mark] }
    private func line(_ m: Measure, _ time: Double) -> Line {
        let now = model.now
        if let k = kept.made, k.now == now, k.measure == m, k.time == time { return k.line }
        let strip = Strip(model.seconds(time), m, over: time, now: now, count: isThin ? 138 : 174), shape = Shape(strip: strip, size: size, head: icon + 8), line = Line(strip: strip, shape: shape, flags: flags(strip, shape))
        kept.made = (now, m, time, line)
        return line
    }
    private func rank(_ s: Second, _ m: Measure) -> Double { (s.isFrozen ? 1e15 : 0) + m.value(s) }

    private struct Mark { let at: Date, program: Program, isFrozen: Bool, x: CGFloat, y: CGFloat }
    /// Two that would touch: the newer one stays.
    private func flags(_ strip: Strip, _ shape: Shape) -> [Mark] {
        var out: [Mark] = [], last = CGFloat.infinity
        for i in strip.peaks.suffix(8).reversed() {
            guard let s = strip.columns[i], let m = model.moment(of: s), let p = s.isFrozen ? m.culprit ?? BarText.top(m, strip.measure) : BarText.top(m, strip.measure) else { continue }
            let x = min(max(shape.x(i), 14), size.width - 14)
            guard last - x >= icon else { continue }
            last = x
            out.append(Mark(at: s.at, program: p, isFrozen: s.isFrozen, x: x, y: max(0, (s.isFrozen ? shape.head - 4 : shape.y(i)) - icon - 5)))
        }
        return out
    }

    /// Where everything lies.
    struct Shape {
        let strip: Strip, size: CGSize, head: CGFloat, top: Double
        init(strip: Strip, size: CGSize, head: CGFloat) {
            (self.strip, self.size, self.head) = (strip, size, head)
            top = max(strip.measure.height(strip.measure.ceiling), (strip.columns.compactMap { $0.map(strip.measure.value) }.max().map(strip.measure.height) ?? 0) * 1.08)
        }
        var base: CGFloat { size.height - 6 }
        var step: CGFloat { (size.width - 2 * TimeLine.pad) / CGFloat(max(1, strip.columns.count - 1)) }
        func x(_ i: Int) -> CGFloat { TimeLine.pad + CGFloat(i) * step }
        func y(value: Double) -> CGFloat { base - (base - head) * CGFloat(min(1, strip.measure.height(value) / top)) }
        func y(_ i: Int) -> CGFloat { y(value: strip.columns[i].map(strip.measure.value) ?? 0) }
        func column(_ x: CGFloat) -> Int { min(strip.columns.count - 1, max(0, Int(((x - TimeLine.pad) / step).rounded()))) }
    }
}

/// The app that made a peak. An orange dot says that the Mac stood still then.
private struct Flag: View {
    let program: Program, isFrozen: Bool, size: CGFloat
    var body: some View {
        ProgramIcon(program: program, size: size)
            .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1.5)
            .overlay(alignment: .topTrailing) { if isFrozen { Circle().fill(BarInk.freeze).stroke(.white, lineWidth: 1.5).frame(width: 8, height: 8).offset(x: 3, y: -3) } }
    }
}

private struct LineOfLight: View {
    let shape: TimeLine.Shape, at: Int?, portion: [Double]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { c, _ in
            let isDark = scheme == .dark, strip = shape.strip, base = shape.base
            let line = isDark ? Color(hex: 0xb9d4ff) : Color(hex: 0x1c5cf0), glow = isDark ? Color(hex: 0x5a96ff, 0.28) : Color(hex: 0x3c78ff, 0.16)
            let high = isDark ? Color(hex: 0x5c92ff, portion.isEmpty ? 0.60 : 0.22) : Color(hex: 0x306cff, portion.isEmpty ? 0.50 : 0.20), low = isDark ? Color(hex: 0x4678ff, 0.03) : Color(hex: 0x306cff, 0.03)
            func path(_ r: Range<Int>, _ y: (Int) -> CGFloat) -> Path {
                var p = Path()
                p.move(to: CGPoint(x: shape.x(r.lowerBound), y: y(r.lowerBound)))
                for i in r.dropFirst() {
                    let a = CGPoint(x: shape.x(i - 1), y: y(i - 1)), b = CGPoint(x: shape.x(i), y: y(i)), m = (a.x + b.x) / 2
                    p.addCurve(to: b, control1: CGPoint(x: m, y: a.y), control2: CGPoint(x: m, y: b.y))
                }
                return p
            }
            func area(_ p: Path, _ r: Range<Int>) -> Path {
                var a = p
                a.addLine(to: CGPoint(x: shape.x(r.upperBound - 1), y: base))
                a.addLine(to: CGPoint(x: shape.x(r.lowerBound), y: base))
                a.closeSubpath()
                return a
            }
            for r in strip.runs({ strip.columns[$0] != nil }) where r.count > 1 {
                let p = path(r) { shape.y($0) }
                c.fill(area(p, r), with: .linearGradient(Gradient(colors: [high, low]), startPoint: CGPoint(x: 0, y: shape.head), endPoint: CGPoint(x: 0, y: base)))
                if portion.count == strip.columns.count { c.fill(area(path(r) { shape.y(value: portion[$0]) }, r), with: .color(isDark ? Color(hex: 0xbed7ff, 0.95) : Color(hex: 0x144adc, 0.95))) }
                c.stroke(p, with: .color(glow), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                c.stroke(p, with: .color(line.opacity(portion.isEmpty ? 1 : 0.35)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            // Where the Mac stood still, from top to bottom.
            for r in strip.runs({ strip.columns[$0]?.isFrozen == true }) {
                let wide = max(5, shape.x(r.upperBound - 1) - shape.x(r.lowerBound)), mid = (shape.x(r.lowerBound) + shape.x(r.upperBound - 1)) / 2
                c.fill(Path(roundedRect: CGRect(x: mid - wide / 2, y: shape.head, width: wide, height: base - shape.head), cornerRadius: 2.5), with: .color(BarInk.freeze.opacity(0.92)))
            }
            func dot(_ p: CGPoint, _ r: CGFloat, _ color: Color) { c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(color)) }
            if let at {
                let p = CGPoint(x: shape.x(at), y: shape.y(at)), ink = isDark ? Color.white : Color(hex: 0x0f1c3f)
                c.fill(Path(CGRect(x: p.x - 0.75, y: shape.head - 4, width: 1.5, height: base - shape.head + 4)), with: .color(ink))
                dot(p, 5.5, ink)
                dot(p, 2.2, isDark ? Color(hex: 0x0f1c3f) : .white)
            } else if let last = strip.columns.indices.last(where: { strip.columns[$0] != nil }) { dot(CGPoint(x: shape.x(last), y: shape.y(last)), 4, line) }
        }
    }
}

/// How much room there was on the disk, day by day.
struct WeekLine: View {
    @Environment(BarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    static let size = CGSize(width: 372, height: 140)

    var body: some View {
        let days = model.week, low = days.map(\.free).min() ?? 0, high = days.map(\.free).max() ?? 1, room = Double(max(high - low, (model.disk?.total ?? 0) / 100, 1)) * 1.3
        let step = (Self.size.width - 2 * TimeLine.pad) / CGFloat(max(1, days.count - 1)), base = Self.size.height - 6
        let points = days.enumerated().map { CGPoint(x: TimeLine.pad + CGFloat($0) * step, y: base - 14 - (base - 48) * CGFloat(Double($1.free - low) / room)) }
        let line = scheme == .dark ? Color(hex: 0xb9d4ff) : Color(hex: 0x1c5cf0)
        Canvas { c, _ in
            guard points.count > 1 else { return }
            var p = Path()
            p.addLines(points)
            var area = p
            area.addLine(to: CGPoint(x: points.last!.x, y: base))
            area.addLine(to: CGPoint(x: points[0].x, y: base))
            area.closeSubpath()
            c.fill(area, with: .linearGradient(Gradient(colors: [line.opacity(0.35), line.opacity(0.03)]), startPoint: CGPoint(x: 0, y: 34), endPoint: CGPoint(x: 0, y: base)))
            c.stroke(p, with: .color(line.opacity(0.18)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            c.stroke(p, with: .color(line), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            for (i, at) in points.enumerated() {
                let r: CGFloat = i == model.day ? 5.5 : i == points.count - 1 ? 4 : 2.5
                c.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)), with: .color(line))
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .contentShape(Rectangle())
        .pointed { p in
            let i = p.map { min(days.count - 1, max(0, Int((($0.x - TimeLine.pad) / step).rounded()))) }
            if model.day != i { model.day = days.count > 1 ? i : nil }
        }
        .accessibilityElement()
        .accessibilityLabel(tr("Disk"))
        .accessibilityValue(BarText.story(model.forecast))
    }
}
