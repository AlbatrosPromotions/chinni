import AppKit
import ChinniCore
import SwiftUI

/// Light or dark for the whole of Cubeam. It goes along with the Mac until the person chooses otherwise.
enum LookChoice: String, CaseIterable {
    case mac, light, dark
    private static let key = "look"
    /// The panel in the menu bar wears whatever the main app wears.
    private static var store: UserDefaults { BarControl.isHelper ? UserDefaults(suiteName: BarControl.mainID) ?? .standard : .standard }

    static var current: Self {
        get { store.string(forKey: key).flatMap(Self.init) ?? .mac }
        set { store.set(newValue.rawValue, forKey: key) }
    }

    /// Nil leaves it to macOS, also when the Mac changes over in the evening.
    var appearance: NSAppearance? {
        switch self {
        case .mac: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    var title: String {
        switch self {
        case .mac: tr("Mac kabi")
        case .light: tr("Yoruğ")
        case .dark: tr("Qoronği")
        }
    }
}

/// The choice as three small Cubeam windows, each in the look it stands for.
struct LookPicker: View {
    let chosen: LookChoice
    let choose: (LookChoice) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(LookChoice.allCases, id: \.self) { l in One(look: l, isOn: l == chosen) { choose(l) } }
        }
    }

    private struct One: View {
        let look: LookChoice, isOn: Bool
        let action: () -> Void
        @Environment(\.colorScheme) private var scheme
        @State private var hovering = false
        var body: some View {
            Button(action: action) {
                VStack(spacing: 8) {
                    picture
                    Text(look.title).font(.ui(.note, isOn ? .semibold : .medium)).foregroundStyle(isOn ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft)).lineLimit(1)
                }
                .padding(.top, 10).padding(.bottom, 9)
                .frame(maxWidth: .infinity)
                .background(isOn ? AnyShapeStyle(Palette.mark(scheme).opacity(0.10)) : AnyShapeStyle(.primary.opacity(hovering ? 0.07 : 0.04)), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay { if isOn { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Palette.mark(scheme), lineWidth: 2) } }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .accessibilityElement()
            .accessibilityLabel(look.title)
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(.default, action)
        }

        private var picture: some View {
            ZStack {
                if look != .dark { SmallWindow().environment(\.colorScheme, .light) }
                if look != .light {
                    SmallWindow().environment(\.colorScheme, .dark)
                        // Half of each: day on the left, night on the right.
                        .mask(alignment: .trailing) { Rectangle().frame(width: look == .mac ? SmallWindow.size.width / 2 : nil) }
                }
            }
            .frame(width: SmallWindow.size.width, height: SmallWindow.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(0.14), lineWidth: 1) }
        }
    }

    /// The main window with everything small left out: the big number, the cube with its light, two names, the button.
    private struct SmallWindow: View {
        static let size = CGSize(width: 128, height: 80)
        @Environment(\.colorScheme) private var scheme
        private var isDark: Bool { scheme == .dark }
        private var ink: Color { isDark ? .white : Color(hex: 0x0c1d4a) }
        private func word(_ width: CGFloat, _ strength: Double, height: CGFloat = 3) -> some View { Capsule().fill(ink.opacity(strength)).frame(width: width, height: height) }

        var body: some View {
            ZStack {
                RadialGradient(colors: [Color(hex: isDark ? 0x1f3672 : 0xe2ebfc), Color(hex: isDark ? 0x0a1126 : 0xa3b9e8)], center: .center, startRadius: 2, endRadius: 74)
                HStack(spacing: 2.5) { ForEach(0..<3, id: \.self) { _ in Circle().fill(ink.opacity(0.28)).frame(width: 4, height: 4) } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(8)
                word(30, 0.85, height: 5).offset(y: -28)
                HStack(spacing: 48) { word(17, 0.5); word(17, 0.5) }.offset(y: -4)
                SmallCube(isDark: isDark).frame(width: 34, height: 38).offset(y: -1)
                Capsule().fill(isDark ? .white : Color(hex: 0x1c4fd6)).frame(width: 26, height: 7).offset(y: 29)
            }
            .frame(width: Self.size.width, height: Self.size.height)
        }
    }

    /// Three faces and the light that runs around the middle.
    private struct SmallCube: View {
        let isDark: Bool
        var body: some View {
            Canvas { c, size in
                let w = size.width, h = size.height
                func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * w, y: y * h) }
                func face(_ p: [CGPoint], _ color: Color) { c.fill(Path { $0.addLines(p); $0.closeSubpath() }, with: .color(color)) }
                face([at(0.5, 0), at(1, 0.25), at(0.5, 0.5), at(0, 0.25)], Color(hex: isDark ? 0x8fa6e6 : 0xf4f7ff))
                face([at(0, 0.25), at(0.5, 0.5), at(0.5, 1), at(0, 0.75)], Color(hex: isDark ? 0x2a3a70 : 0xd3def7))
                face([at(1, 0.25), at(0.5, 0.5), at(0.5, 1), at(1, 0.75)], Color(hex: isDark ? 0x1f2c58 : 0xbccbf0))
                for (y, high, color) in [(0.17, 0.20, Color(hex: 0x1c4fd6)), (0.22, 0.09, Color(hex: isDark ? 0xdbe7ff : 0x9cc0ff))] as [(CGFloat, CGFloat, Color)] {
                    face([at(0, 0.25 + y), at(0.5, 0.5 + y), at(1, 0.25 + y), at(1, 0.25 + y + high), at(0.5, 0.5 + y + high), at(0, 0.25 + y + high)], color)
                }
            }
        }
    }
}
