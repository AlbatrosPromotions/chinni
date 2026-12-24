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
struct Curve: View {
    let values: [Double]
    var ceiling: Double? = 1
    /// Room for this many points; fewer stand at the right end, where now is.
    var room = 180
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let top = max(ceiling ?? 0, values.max() ?? 0, 0.0001) * (ceiling == nil ? 1.15 : 1)
        Canvas { context, size in
            guard values.count > 1 else { return }
            let step = size.width / CGFloat(room - 1), start = size.width - step * CGFloat(values.count - 1)
            let points = values.enumerated().map { CGPoint(x: start + CGFloat($0) * step, y: (size.height - 1) * (1 - $1 / top) + 0.5) }
            var line = Path()
            line.addLines(points)
            var area = line
            area.addLine(to: CGPoint(x: size.width, y: size.height))
            area.addLine(to: CGPoint(x: start, y: size.height))
            area.closeSubpath()
            let ink = palette.mark(scheme)
            context.fill(area, with: .linearGradient(Gradient(colors: [ink.opacity(0.22), ink.opacity(0.03)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            context.stroke(line, with: .color(ink), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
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
                        Text(Format.size(p.bytes)).font(.ui(12.5, digits: true)).foregroundStyle(.secondary)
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

/// A plain fact: what it is on the left, what it is worth on the right.
struct Fact: View {
    let name: String
    let value: String
    var isWarning = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(value).font(.ui(13, .medium, digits: true)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.primary)).multilineTextAlignment(.trailing)
        }
        .font(.ui(13))
        .accessibilityElement(children: .combine)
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

/// A row for something that runs. The way to stop it appears under the pointer, and asks first.
struct RunRow<Icon: View>: View {
    let name: String
    var detail: String?
    let value: String
    var note: String?
    var isWarning = false
    /// nil when it is not offered.
    var stop: (label: String, act: () -> Void)?
    var open: (label: String, act: () -> Void)?
    var question: String?
    var answer: ((Bool) -> Void)?
    @ViewBuilder let icon: Icon
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                icon
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.ui(13, .medium)).lineLimit(1).truncationMode(.middle)
                    if let detail { Text(detail).font(.ui(11.5)).foregroundStyle(isWarning ? AnyShapeStyle(Warn()) : AnyShapeStyle(.secondary)).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if hovering, question == nil, stop != nil || open != nil {
                    if let open { SmallButton(title: open.label, action: open.act) }
                    if let stop { SmallButton(title: stop.label, action: stop.act) }
                } else {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(value).font(.ui(13, digits: true))
                        if let note { Text(note).font(.ui(11.5, digits: true)).foregroundStyle(.secondary) }
                    }
                }
            }
            .frame(minHeight: 30)
            if let question, let answer {
                VStack(alignment: .leading, spacing: 9) {
                    Text(question).font(.ui(12.5)).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        SmallButton(title: BarText.yes, isStrong: true) { answer(true) }
                        SmallButton(title: BarText.no) { answer(false) }
                    }
                }
                .padding(.leading, 30)
                .padding(.bottom, 6)
                .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.snappy(duration: 0.25), value: question)
        // The buttons live under the pointer only, so the menu carries them for everyone else.
        .contextMenu {
            if let open { Button(open.label, action: open.act) }
            if let stop { Button(stop.label, action: stop.act) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityActions {
            if let open { Button(open.label, action: open.act) }
            if let stop { Button(stop.label, action: stop.act) }
        }
    }
}

struct SmallButton: View {
    let title: String
    var isStrong = false
    let action: () -> Void
    @Environment(\.palette) private var palette
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ui(12, .medium))
                .foregroundStyle(isStrong ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 11)
                .frame(height: 25)
                .background(isStrong ? AnyShapeStyle(palette.glaze.opacity(hovering ? 0.86 : 1)) : AnyShapeStyle(.primary.opacity(hovering ? 0.13 : 0.07)), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { hovering = $0 }
    }
}

/// The porcelain room of the main window, painted ahead of time so that nothing has to be drawn by the graphics chip here.
struct BarRoom: View {
    let used: Double
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Image(nsImage: Self.art(dust: Self.level(used), dark: scheme == .dark))
            .resizable()
            .frame(width: BarFrame.size.width, height: BarFrame.size.height)
            .accessibilityHidden(true)
    }

    /// The fuller the disk, the dustier the plate.
    static let dusts = [0, 0.38, 0.62, 0.9]
    static func level(_ used: Double) -> Int { used < 0.6 ? 0 : used < 0.8 ? 1 : used < 0.92 ? 2 : 3 }

    private static let cache = NSCache<NSString, NSImage>()
    static func file(_ level: Int, dark: Bool) -> String { "room-\(dark ? "dark" : "light")-\(level).heic" }
    private static var folder: URL? {
        #if DEBUG
        URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../Resources/Bar").standardizedFileURL
        #else
        Bundle.main.resourceURL?.appending(path: "Bar")
        #endif
    }
    private static func art(dust: Int, dark: Bool) -> NSImage {
        let name = file(dust, dark: dark)
        if let i = cache.object(forKey: name as NSString) { return i }
        let i = folder.flatMap { NSImage(contentsOf: $0.appending(path: name)) } ?? NSImage(size: BarFrame.size)
        cache.setObject(i, forKey: name as NSString)
        return i
    }
}
