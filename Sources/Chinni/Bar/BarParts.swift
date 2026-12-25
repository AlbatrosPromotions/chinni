import AppKit
import ChinniCore
import SwiftUI

enum BarFrame {
    static let head: CGFloat = 200, tile: CGFloat = 96
    static let size = CGSize(width: 376, height: 676)
    static let corner: CGFloat = 20
    static let gutter: CGFloat = 22
}

/// A thin bar: how much of something is used.
struct Meter: View {
    let share: Double
    var isWarning = false
    var height: CGFloat = 4
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.10))
                Capsule().fill(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(palette.mark(scheme)))
                    .frame(width: max(height, geo.size.width * min(1, max(0, share))))
            }
        }
        .frame(height: height)
        .animation(.spring(duration: 0.7), value: share)
        .accessibilityHidden(true)
    }
}

/// A line over time with its area washed in. `ceiling` nil lets the highest point set the scale.
/// Under the pointer it tells which point is meant; what that point says is up to the owner.
struct Curve: View {
    let values: [Double]
    var ceiling: Double? = 1
    var floor = 0.0
    /// Room for this many points; fewer stand at the right end, where now is.
    var room = 180
    var probe: Binding<Int?>?
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let top = max(ceiling ?? 0, values.max() ?? 0, floor + 0.0001), span = (top - floor) * (ceiling == nil ? 1.15 : 1)
        GeometryReader { geo in
            Canvas { context, size in
                guard values.count > 1 else { return }
                let step = size.width / CGFloat(room - 1), start = size.width - step * CGFloat(values.count - 1)
                let points = values.enumerated().map { CGPoint(x: start + CGFloat($0) * step, y: (size.height - 1) * (1 - ($1 - floor) / span) + 0.5) }
                var line = Path()
                line.addLines(points)
                var area = line
                area.addLine(to: CGPoint(x: size.width, y: size.height))
                area.addLine(to: CGPoint(x: start, y: size.height))
                area.closeSubpath()
                let ink = palette.mark(scheme)
                context.fill(area, with: .linearGradient(Gradient(colors: [ink.opacity(0.22), ink.opacity(0.03)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                if let i = probe?.wrappedValue, points.indices.contains(i) {
                    let at = points[i]
                    context.fill(Path(CGRect(x: at.x - 0.5, y: 0, width: 1, height: size.height)), with: .color(ink.opacity(0.45)))
                    context.fill(Path(ellipseIn: CGRect(x: at.x - 3.5, y: at.y - 3.5, width: 7, height: 7)), with: .color(ink))
                }
            }
            .contentShape(Rectangle().inset(by: -4))
            .onContinuousHover { phase in
                guard let probe, values.count > 1 else { return }
                switch phase {
                case .active(let at):
                    let step = geo.size.width / CGFloat(room - 1), start = geo.size.width - step * CGFloat(values.count - 1)
                    let i = min(values.count - 1, max(0, Int(((at.x - start) / step).rounded())))
                    if probe.wrappedValue != i { probe.wrappedValue = i }
                case .ended: probe.wrappedValue = nil
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Parts of a whole beside each other, with a gap of the surface between them.
struct Shares: View {
    struct Part: Identifiable { let id: String; let bytes: Int64; let color: Color }
    let parts: [Part]
    let total: Int64
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(parts) { p in
                        Rectangle().fill(p.color).frame(width: max(2, (geo.size.width - CGFloat(parts.count) * 2) * CGFloat(p.bytes) / CGFloat(max(1, total))))
                    }
                    Rectangle().fill(.primary.opacity(0.10))
                }
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .frame(height: 12)
            VStack(spacing: 7) {
                ForEach(parts) { p in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(p.color).frame(width: 9, height: 9)
                        Text(p.id).font(.ui(12.5))
                        Spacer(minLength: 8)
                        Text(Format.memory(p.bytes)).font(.ui(12.5, digits: true)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .animation(.spring(duration: 0.7), value: parts.map(\.bytes))
    }
    static func color(_ i: Int) -> Color {
        let c = MapScene.glazes[i % MapScene.glazes.count]
        return Color(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }
}

/// A plain fact: what it is on the left, what it is worth on the right. `copies` lets a click take the value along.
struct Fact: View {
    let name: String
    let value: String
    var isWarning = false
    var copies = false
    @Environment(BarModel.self) private var model
    @State private var hovering = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            if copies, hovering { Image(systemName: "doc.on.doc").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary) }
            Text(value).font(.ui(13, .medium, digits: true)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.primary)).multilineTextAlignment(.trailing)
        }
        .font(.ui(13))
        .contentShape(Rectangle())
        .pointed($hovering)
        .onTapGesture { if copies { model.copy(value) } }
        .accessibilityElement(children: .combine)
        .accessibilityActions { if copies { Button(tr("Nusxa oliş")) { model.copy(value) } } }
    }
}

/// Facts with hairlines between them.
struct Facts<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 9) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Hairline() }
                    row
                }
            }
        }
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(.primary.opacity(0.08)).frame(height: 1).accessibilityHidden(true) }
}

struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.ui(12, .semibold)).foregroundStyle(.secondary).padding(.top, 6).accessibilityAddTraits(.isHeader) }
}

struct ProgramIcon: View {
    let program: Program
    var body: some View {
        Group {
            if program.bundle.isEmpty {
                Image(systemName: program.isSystem ? "gearshape" : "terminal")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
                    .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else {
                Image(nsImage: Self.icon(program.bundle)).resizable().interpolation(.high).frame(width: 20, height: 20)
            }
        }
        .accessibilityHidden(true)
    }
    private static let cache = NSCache<NSString, NSImage>()
    private static func icon(_ path: String) -> NSImage {
        if let i = cache.object(forKey: path as NSString) { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(i, forKey: path as NSString)
        return i
    }
}

/// Something that can be done right where it is shown.
struct Deed {
    let label: String
    let act: () -> Void
    init(_ label: String, _ act: @escaping () -> Void) { self.label = label; self.act = act }
}

/// Rows of a page, top to bottom, for the arrow keys.
struct Reach: PreferenceKey {
    static let defaultValue: [String] = []
    static func reduce(value: inout [String], nextValue: () -> [String]) { value += nextValue() }
}

/// Marks a place the pointer or the arrow keys are at, and does its work when Return or the space bar is pressed there.
private struct Spot: ViewModifier {
    let id: String
    let hovering: Bool
    var corner: CGFloat
    /// Room between the mark and the sides, and above and below it.
    var inset: CGSize
    let open: (() -> Void)?
    let deed: (() -> Void)?
    @Environment(BarModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let isAt = model.cursor == id
        content
            .background {
                RoundedRectangle(cornerRadius: corner, style: .continuous).fill(.primary.opacity(hovering || isAt ? 0.045 : 0))
                    .overlay { if isAt { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(palette.mark(scheme), lineWidth: 1.5) } }
                    .padding(.horizontal, inset.width).padding(.vertical, inset.height)
            }
            .animation(.easeOut(duration: 0.15), value: hovering)
            .animation(.easeOut(duration: 0.12), value: isAt)
            .onChange(of: model.pressed) {
                guard model.cursor == id else { return }
                if model.isDeed { (deed ?? open)?() } else { (open ?? deed)?() }
            }
    }
}
extension View {
    /// Like `onHover`, but it also hears the pointer when it was already there before the view was.
    func pointed(_ here: Binding<Bool>) -> some View {
        onContinuousHover { phase in
            let isHere = if case .active = phase { true } else { false }
            if here.wrappedValue != isHere { here.wrappedValue = isHere }
        }
    }
    func spot(_ id: String, hovering: Bool, corner: CGFloat = 8, inset: CGSize = .zero, open: (() -> Void)?, deed: (() -> Void)? = nil) -> some View {
        modifier(Spot(id: id, hovering: hovering, corner: corner, inset: inset, open: open, deed: deed))
    }
}

/// A row for something that runs. What can be done with it appears under the pointer; whatever stops something asks first, in place.
struct RunRow<Icon: View>: View {
    let id: String
    let name: String
    var detail: String?
    let value: String
    var note: String?
    var isWarning = false
    var deeds: [Deed] = []
    /// A click on the row itself.
    var open: (() -> Void)?
    @ViewBuilder let icon: Icon
    @Environment(BarModel.self) private var model
    @State private var hovering = false

    var body: some View {
        let isAsked = model.question?.id == id, isLit = (hovering || model.cursor == id) && !isAsked && !deeds.isEmpty
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                icon
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.ui(13, .medium)).lineLimit(1).truncationMode(.middle)
                    if let detail { Text(detail).font(.ui(11.5)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.secondary)).lineLimit(1) }
                }
                Spacer(minLength: 6)
                ZStack(alignment: .trailing) {
                    if isLit {
                        HStack(spacing: 6) { ForEach(deeds, id: \.label) { d in SmallButton(title: d.label, action: d.act) } }.transition(.opacity)
                    } else {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(value).font(.ui(13, digits: true)).contentTransition(.numericText())
                            if let note { Text(note).font(.ui(11.5, digits: true)).foregroundStyle(.secondary) }
                        }
                        .transition(.opacity)
                    }
                }
            }
            .frame(minHeight: 34)
            .contentShape(Rectangle())
            .onTapGesture { open?() }
            .spot(id, hovering: hovering && (open != nil || !deeds.isEmpty), inset: CGSize(width: -7, height: 0), open: open, deed: deeds.first?.act)
            if isAsked { Asking(id: id).padding(.leading, 30).padding(.bottom, 6).transition(.opacity.combined(with: .offset(y: -6))) }
        }
        .pointed($hovering)
        .animation(.easeOut(duration: 0.12), value: isLit)
        .animation(.snappy(duration: 0.25), value: isAsked)
        .preference(key: Reach.self, value: open == nil && deeds.isEmpty ? [] : [id])
        .id(id)
        // The buttons live under the pointer only, so the menu carries them for everyone else.
        .contextMenu { ForEach(deeds, id: \.label) { d in Button(d.label, action: d.act) } }
        .accessibilityElement(children: isAsked ? .contain : .combine)
        .accessibilityActions { ForEach(deeds, id: \.label) { d in Button(d.label, action: d.act) } }
    }
}

/// The question about this very thing, when there is one. Nothing is stopped without its yes.
struct Asking: View {
    let id: String
    @Environment(BarModel.self) private var model
    var body: some View {
        ZStack(alignment: .topLeading) {
            if let q = model.question, q.id == id {
                VStack(alignment: .leading, spacing: 9) {
                    Text(q.text).font(.ui(12.5)).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
                    Answers(yes: q.yes)
                }
                .transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
        .animation(.snappy(duration: 0.25), value: model.question)
    }
}

struct Answers: View {
    let yes: String
    @Environment(BarModel.self) private var model
    var body: some View {
        HStack(spacing: 8) {
            SmallButton(title: yes, isStrong: true, isAt: model.cursor == "yes") { model.answer(true) }
            SmallButton(title: BarText.no, isAt: model.cursor == "no") { model.answer(false) }
        }
    }
}

/// What has just been done, with a tick that draws the eye once.
struct Said: View {
    let word: BarModel.Word
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @State private var bounce = 0
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: word.isDone ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(word.isDone ? AnyShapeStyle(palette.mark(scheme)) : AnyShapeStyle(Warn()))
                .symbolEffect(.bounce, value: bounce)
            Text(word.text).font(.ui(13, .medium)).lineSpacing(1).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { bounce += 1 }
        .onChange(of: word) { bounce += 1 }
        .accessibilityElement(children: .combine)
    }
}

struct SmallButton: View {
    let title: String
    var isStrong = false
    /// The arrow keys are at it.
    var isAt = false
    let action: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ui(12, .medium))
                .foregroundStyle(isStrong ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 11)
                .frame(height: 25)
                .background(isStrong ? AnyShapeStyle(palette.glaze.opacity(hovering ? 0.86 : 1)) : AnyShapeStyle(.primary.opacity(hovering ? 0.13 : 0.07)), in: Capsule())
                .overlay { if isAt { Capsule().strokeBorder(palette.mark(scheme), lineWidth: 1.5).padding(-3) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .pointed($hovering)
    }
}

/// The porcelain room of the main window, painted ahead of time so that nothing has to be drawn by the graphics chip here.
/// The pointer wipes the dust off the plate, the way a cloth would.
struct BarRoom: View {
    let used: Double
    @Environment(BarModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wiped: [CGPoint] = []
    @State private var left: [CGPoint] = BarRoom.spots

    static let plate = CGPoint(x: 330, y: 52), radius: CGFloat = 100
    private static let cloth: CGFloat = 40

    var body: some View {
        ZStack(alignment: .topLeading) {
            image("clean")
            image("dust")
                .mask {
                    Canvas { context, size in
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                        guard !wiped.isEmpty else { return }
                        context.blendMode = .destinationOut
                        context.addFilter(.blur(radius: 4))
                        for (a, b) in zip(wiped, wiped.dropFirst()) where hypot(a.x - b.x, a.y - b.y) < 60 {
                            var line = Path()
                            line.move(to: a)
                            line.addLine(to: b)
                            context.stroke(line, with: .color(.black), style: StrokeStyle(lineWidth: Self.cloth, lineCap: .round))
                        }
                    }
                }
                .opacity(model.isWiped ? 0 : Self.dust(used))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.9), value: model.isWiped)
                .animation(.easeOut(duration: 1.2), value: Self.dust(used))
            Circle().fill(.clear).contentShape(Circle())
                .frame(width: Self.radius * 2, height: Self.radius * 2)
                .onContinuousHover(coordinateSpace: .named("panel")) { if case .active(let at) = $0 { wipe(at) } }
                .offset(x: Self.plate.x - Self.radius, y: Self.plate.y - Self.radius)
        }
        .frame(width: BarFrame.size.width, height: BarFrame.size.height, alignment: .topLeading)
        .onChange(of: model.wipes) { _, all in all.last.map(wipe) }
        .accessibilityHidden(true)
    }

    private func wipe(_ at: CGPoint) {
        guard !model.isWiped, Self.dust(used) > 0.05 else { return }
        if let last = wiped.last, hypot(last.x - at.x, last.y - at.y) < 3 { return }
        wiped.append(at)
        left.removeAll { hypot($0.x - at.x, $0.y - at.y) < Self.cloth / 2 }
        // The last crumbs go by themselves.
        if left.count < Self.spots.count / 4 { model.plateIsClean() }
    }

    /// Places on the visible part of the plate that a cloth has to pass.
    private static let spots: [CGPoint] = stride(from: 0.0, to: BarFrame.size.width, by: 13).flatMap { x in
        stride(from: 0.0, to: BarFrame.head, by: 13).map { CGPoint(x: x, y: $0) }
    }.filter { hypot($0.x - plate.x, $0.y - plate.y) < radius - 6 }

    /// The fuller the disk, the dustier the plate. The menu bar icon knows only four steps.
    static func dust(_ used: Double) -> Double { min(1, max(0, (used - 0.45) / 0.5)) }
    static func level(_ used: Double) -> Int { used < 0.6 ? 0 : used < 0.8 ? 1 : used < 0.92 ? 2 : 3 }

    private static let cache = NSCache<NSString, NSImage>()
    static func file(_ state: String, dark: Bool) -> String { "room-\(dark ? "dark" : "light")-\(state).heic" }
    private static var folder: URL {
        #if DEBUG
        URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../Resources/Bar").standardizedFileURL
        #else
        BarControl.resources.appending(path: "Bar")
        #endif
    }
    private func image(_ state: String) -> some View {
        Image(nsImage: Self.art(state, dark: scheme == .dark)).resizable().frame(width: BarFrame.size.width, height: BarFrame.size.height)
    }
    private static func art(_ state: String, dark: Bool) -> NSImage {
        let name = file(state, dark: dark)
        if let i = cache.object(forKey: name as NSString) { return i }
        let i = NSImage(contentsOf: folder.appending(path: name)) ?? NSImage(size: BarFrame.size)
        cache.setObject(i, forKey: name as NSString)
        return i
    }
}
