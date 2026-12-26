import AppKit
import ChinniCore
import SwiftUI

enum BarFrame {
    static let size = CGSize(width: 400, height: 608)
    static let corner: CGFloat = 20
    /// Where the picture of the cube begins, and how high it is.
    static let cube = CGRect(x: 0, y: 96, width: 400, height: 410)
}

/// Colours that lie upon the ground of the panel, which is that of the main window.
struct BarInk: ShapeStyle {
    let light: Color, dark: Color
    func resolve(in e: EnvironmentValues) -> Color { e.colorScheme == .dark ? dark : light }
    static let cell = BarInk(light: .white.opacity(0.5), dark: Color(hex: 0x96afeb, 0.13))
    static let lit = BarInk(light: .white.opacity(0.85), dark: Color(hex: 0x96afeb, 0.26))
    static let track = BarInk(light: Color(hex: 0x1c4fd6, 0.14), dark: Color(hex: 0x96afeb, 0.15))
    static let bar = BarInk(light: Color(hex: 0x2563eb), dark: Color(hex: 0x8db6ff))
    static let bad = BarInk(light: Color(hex: 0x9a4100), dark: Color(hex: 0xffb163))
    static let button = BarInk(light: Color(hex: 0x1c4fd6), dark: Color(hex: 0xf2f6ff))
    static let onButton = BarInk(light: .white, dark: Color(hex: 0x0c2260))
    /// Where the Mac stood still, in light and dark the same.
    static let freeze = Color(hex: 0xf58c14)
}
extension Color {
    init(hex: UInt32, _ opacity: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
    }
}

struct ProgramIcon: View {
    let program: Program
    var size: CGFloat = 26
    var body: some View {
        Group {
            if program.bundle.isEmpty || !Self.hasIcon(program.bundle) {
                Image(systemName: program.isSystem ? "gearshape.fill" : "terminal.fill")
                    .font(.system(size: size * 0.5, weight: .medium)).foregroundStyle(.white)
                    .frame(width: size * 0.84, height: size * 0.84)
                    .background(Color(hex: program.isSystem ? 0x8a94a8 : 0x3d4657), in: RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                    .frame(width: size, height: size)
            } else {
                Image(nsImage: Self.icon(program.bundle)).resizable().interpolation(.high).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
    /// Tools packed as an app without a picture would all get the same white square of macOS.
    private static func hasIcon(_ path: String) -> Bool {
        if let known = pictured[path] { return known }
        let info = Bundle(path: path)?.infoDictionary, has = info?["CFBundleIconFile"] != nil || info?["CFBundleIconName"] != nil || info?["CFBundleIcons"] != nil
        pictured[path] = has
        return has
    }
    private static var pictured: [String: Bool] = [:]
    private static let cache = NSCache<NSString, NSImage>()
    private static func icon(_ path: String) -> NSImage {
        if let i = cache.object(forKey: path as NSString) { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(i, forKey: path as NSString)
        return i
    }
}

/// A place the arrow keys can go to. Return does there what a press would do.
private struct Place: ViewModifier {
    let id: String, corner: CGFloat, gap: CGFloat, run: (@MainActor () -> Void)?
    @Environment(BarModel.self) private var model
    func body(content: Content) -> some View {
        content
            .overlay {
                if model.cursor == id { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(CubeInk.mark, lineWidth: 2.5).padding(-gap).allowsHitTesting(false) }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("panel")) } action: { model.places[id] = run == nil ? nil : $0 }
            .onChange(of: run == nil) { _, isOff in if isOff { model.places[id] = nil } }
            .onDisappear { model.places[id] = nil }
            .onChange(of: model.pressed) { if model.cursor == id { run?() } }
            .id(id)
    }
}
extension View {
    func place(_ id: String, corner: CGFloat = 10, gap: CGFloat = 3, run: (@MainActor () -> Void)?) -> some View { modifier(Place(id: id, corner: corner, gap: gap, run: run)) }

    /// Like `onHover`, but it also hears the pointer when it was already there before the view was.
    func pointed(_ here: Binding<Bool>) -> some View { pointed { if here.wrappedValue != ($0 != nil) { here.wrappedValue = $0 != nil } } }
    /// Says where in the view the pointer is, and nil when it has left.
    func pointed(_ move: @escaping (CGPoint?) -> Void) -> some View {
        onContinuousHover { if case .active(let at) = $0 { move(at) } else { move(nil) } }
        #if DEBUG
            .modifier(PointedByHand(move: move))
        #endif
    }
}

/// The button of the panel, and the softer one beside it.
struct BarDeedStyle: ButtonStyle {
    var isSoft = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(fitting: 15.5, .semibold))
            .foregroundStyle(isSoft ? AnyShapeStyle(CubeInk.strong) : AnyShapeStyle(BarInk.onButton))
            .lineLimit(1).minimumScaleFactor(0.75)
            .padding(.horizontal, 24)
            .frame(minWidth: isSoft ? 0 : 150).frame(height: 42)
            .background(isSoft ? AnyShapeStyle(hovering ? BarInk.lit : BarInk.cell) : AnyShapeStyle(BarInk.button), in: Capsule())
            .overlay { if !isSoft, hovering { Capsule().fill(.white.opacity(0.10)) } }
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
            .pointed($hovering)
            .contentShape(Capsule())
    }
}

/// Small words at the edges: back, everything, the foot.
struct BarEdgeStyle: ButtonStyle {
    var isMark = false
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(.body, isMark ? .medium : .regular))
            .foregroundStyle(isMark ? CubeInk.mark : hovering ? CubeInk.strong : CubeInk.soft)
            .frame(height: 30)
            .background(hovering || configuration.isPressed ? BarInk.cell : BarInk(light: .clear, dark: .clear), in: Capsule())
            .contentShape(Capsule())
            .pointed($hovering)
    }
}

/// A few words of which one is on.
struct BarChoice<T: Hashable>: View {
    let all: [T], on: T, id: String
    let title: (T) -> String
    let choose: (T) -> Void
    var body: some View {
        HStack(spacing: 0) {
            ForEach(all, id: \.self) { a in
                Button { choose(a) } label: {
                    Text(title(a)).font(.ui(.note, a == on ? .semibold : .regular)).foregroundStyle(a == on ? CubeInk.strong : CubeInk.soft).lineLimit(1).fixedSize()
                        .padding(.horizontal, 11).frame(height: 24)
                        .background(a == on ? BarInk.lit : BarInk(light: .clear, dark: .clear), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .place("\(id)-\(title(a))", corner: 14) { choose(a) }
                .accessibilityAddTraits(a == on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(BarInk.track, in: Capsule())
        .animation(.easeOut(duration: 0.15), value: on)
    }
}

/// Every core as a small column.
struct CoreBars: View {
    let cores: [Double]
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(cores.indices, id: \.self) { i in
                Capsule().fill(BarInk.track)
                    .overlay(alignment: .bottom) { Capsule().fill(BarInk.bar).frame(height: max(4, 18 * cores[i])) }
                    .clipShape(Capsule())
                    .frame(width: 4, height: 18)
            }
        }
        .animation(.spring(duration: 0.6), value: cores)
        .accessibilityHidden(true)
    }
}

/// A small button for windows outside the panel.
struct SmallButton: View {
    let title: String
    var isStrong = false
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.ui(.note, .medium))
                .foregroundStyle(isStrong ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .padding(.horizontal, 11)
                .frame(height: 28)
                .background(isStrong ? AnyShapeStyle(Palette.glaze.opacity(hovering ? 0.86 : 1)) : AnyShapeStyle(.primary.opacity(hovering ? 0.13 : 0.07)), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .pointed($hovering)
    }
}
