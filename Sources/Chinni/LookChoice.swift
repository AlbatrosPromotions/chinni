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

    /// The main window with everything small left out: the sidebar, the big number, the plate, a sheet of rows, the button.
    private struct SmallWindow: View {
        static let size = CGSize(width: 128, height: 80)
        @Environment(\.colorScheme) private var scheme
        private func word(_ width: CGFloat, _ strength: Double, height: CGFloat = 3) -> some View { Capsule().fill(.primary.opacity(strength)).frame(width: width, height: height) }

        var body: some View {
            HStack(alignment: .top, spacing: 7) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 2.5) { ForEach(0..<3, id: \.self) { _ in Circle().fill(.primary.opacity(0.22)).frame(width: 4, height: 4) } }
                    word(19, 0.30).padding(.top, 3)
                    word(24, 0.75).padding(.horizontal, 3).frame(height: 9).background(.sheet, in: RoundedRectangle(cornerRadius: 3)).padding(.horizontal, -3)
                    word(16, 0.30)
                    word(21, 0.30)
                }
                .frame(width: 27, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center) {
                        word(28, 0.85, height: 7)
                        Spacer(minLength: 0)
                        Circle().fill(Palette.mark(scheme).opacity(0.25)).overlay { Circle().strokeBorder(Palette.mark(scheme), lineWidth: 1.5) }.frame(width: 13, height: 13)
                    }
                    VStack(spacing: 6) {
                        ForEach([30, 22, 26] as [CGFloat], id: \.self) { w in
                            HStack(spacing: 0) { word(w, 0.42); Spacer(minLength: 0); word(9, 0.70) }
                        }
                    }
                    .padding(6)
                    .background(.sheet, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Capsule().fill(Palette.glaze).frame(width: 24, height: 8).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(8)
            .frame(width: Self.size.width, height: Self.size.height)
            .background(Ground(light: 0.945, dark: 0.088))
        }
    }
}
