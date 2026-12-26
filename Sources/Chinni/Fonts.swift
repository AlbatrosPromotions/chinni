import AppKit
import SwiftUI

/// The five sizes of text. The Mac's own typeface draws all of it, in every language: it is cut for small sizes and spaces each size by itself.
/// Nothing is smaller than `small`, and a new size has to take the place of one of these.
enum TextSize: CGFloat {
    /// Side notes in narrow places: a tile, a key hint.
    case small = 12
    /// What explains the line above it.
    case note = 13
    /// Names, rows, buttons.
    case body = 14
    /// The one line a block is about.
    case strong = 15
    case lead = 16
}

/// The five sizes of headings and big figures.
enum DisplaySize: CGFloat { case small = 18, medium = 22, large = 28, huge = 34, giant = 42 }

enum DisplayType {
    static func font(_ size: CGFloat, digits: Bool) -> NSFont {
        digits ? .monospacedDigitSystemFont(ofSize: size, weight: .semibold) : .systemFont(ofSize: size, weight: .semibold)
    }
    /// Spacing for a stack of single lines, so that they sit closer than the font itself would set them.
    static func lineGap(_ size: CGFloat) -> CGFloat {
        let f = font(size, digits: false)
        return size * 1.16 - (f.ascender - f.descender + f.leading).rounded(.up)
    }
}

extension Font {
    /// Everything except headings and big figures. `digits` gives equal-width digits, for figures that count or stand in a column.
    static func ui(_ size: TextSize, _ weight: Weight = .regular, digits: Bool = false) -> Font { ui(fitting: size.rawValue, weight, digits: digits) }
    /// Only where the place decides the size, such as a piece of the disk map.
    static func ui(fitting size: CGFloat, _ weight: Weight = .regular, digits: Bool = false) -> Font {
        let font = Font.system(size: size, weight: weight)
        return digits ? font.monospacedDigit() : font
    }
}

extension View {
    func display(_ size: DisplaySize, digits: Bool = false) -> some View { display(fitting: size.rawValue, digits: digits) }
    /// Only for a heading that gives way in a small window.
    func display(fitting size: CGFloat, digits: Bool = false) -> some View { font(Font(DisplayType.font(size, digits: digits))) }
}

/// Greys for words that come second. The Mac's own `.secondary` is see-through and too pale for text this small, so words never use it.
struct Grey: ShapeStyle {
    /// Light and dark, from 0 (black) to 1 (white); the second pair is for whoever asked macOS for more contrast.
    let light: Double, dark: Double, strongLight: Double, strongDark: Double
    func resolve(in e: EnvironmentValues) -> Color {
        if e.isByTheCube { return CubeInk.soft.resolve(in: e) }
        let isStrong = e.colorSchemeContrast == .increased
        let v = e.colorScheme == .dark ? (isStrong ? strongDark : dark) : (isStrong ? strongLight : light)
        // A breath of the blue of the room.
        return Color(red: v - 0.012, green: v, blue: v + 0.032)
    }
}
extension EnvironmentValues {
    /// Beside the cube the room is blue, and a grey word would look dirty there.
    @Entry var isByTheCube = false
}
extension ShapeStyle where Self == Grey {
    /// Explanations, units, dates.
    static var soft: Grey { Grey(light: 0.355, dark: 0.705, strongLight: 0.22, strongDark: 0.86) }
    /// Key hints and marks that only accompany something.
    static var faint: Grey { Grey(light: 0.445, dark: 0.585, strongLight: 0.32, strongDark: 0.76) }
    /// A button that cannot be pressed now. Plainly off, and still readable: people want to know what it would have done.
    static var off: Grey { Grey(light: 0.505, dark: 0.505, strongLight: 0.40, strongDark: 0.64) }
}

extension Text {
    /// For the `prompt` of a field that wears a `hint`: without one macOS would show the field's name there.
    static var noPrompt: Text { Text(verbatim: " ") }
}
extension View {
    /// The sample words in an empty field, in a grey that can be read. macOS draws its own so pale that they are lost on white, and ignores any colour given to them.
    /// Goes right after the field, so that the words take on the font of the field.
    func hint(_ words: String, isShown: Bool) -> some View {
        overlay(alignment: .leading) {
            if isShown { Text(words).lineLimit(1).foregroundStyle(.faint).allowsHitTesting(false).accessibilityHidden(true) }
        }
    }
}

/// Words that do something. They have the colour of the buttons, so nobody takes them for plain text.
struct WordButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isByTheCube) private var isByTheCube
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            // Nearer to white in the dark, where the deep glazes of some sections would sink into the room.
            .foregroundStyle(!isEnabled ? AnyShapeStyle(.off) : isByTheCube ? AnyShapeStyle(CubeInk.mark) : AnyShapeStyle(scheme == .dark ? Palette.bright.mix(with: .white, by: 0.4) : Palette.glaze))
            .underline(hovering && isEnabled)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
            .pointed($hovering)
    }
}
extension ButtonStyle where Self == WordButtonStyle { static var words: WordButtonStyle { .init() } }
