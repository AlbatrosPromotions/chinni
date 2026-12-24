import CoreText
import SwiftUI

/// The two bundled families, drawn as a pair. Both have Ö Ğ Ş Ç ʼ and, with `tnum`, digits of equal width.
/// If a file is missing the system font takes over.
@MainActor enum Typeface {
    static let display = load("RedHatDisplay")
    static let ui = load("RedHatText")

    private static func load(_ name: String) -> CTFontDescriptor? {
        folder.flatMap { CTFontManagerCreateFontDescriptorsFromURL($0.appending(path: "\(name).ttf") as CFURL) as? [CTFontDescriptor] }?.first
    }

    private static var folder: URL? {
        #if DEBUG
        // `swift build` makes a bare binary, so read the fonts from the repository.
        URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/Fonts").standardizedFileURL
        #else
        Bundle.main.resourceURL?.appending(path: "Fonts")
        #endif
    }

    /// `digits` gives equal-width digits, for figures that count or stand in a column. Elsewhere the natural widths look better.
    static func font(_ base: CTFontDescriptor, size: CGFloat, weight: Double, digits: Bool) -> CTFont {
        let wght = 0x7767_6874 // 'wght'
        let attributes: [CFString: Any] = [
            kCTFontVariationAttribute: [wght: weight],
            kCTFontFeatureSettingsAttribute: [digits ? "tnum" : "pnum", "lnum"].map {
                [kCTFontOpenTypeFeatureTag: $0, kCTFontOpenTypeFeatureValue: 1] as [CFString: Any]
            },
        ]
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(base, attributes as CFDictionary), size, nil)
    }
}

/// How headings and big figures are set. Large letters need less space between them than small ones, and less weight.
@MainActor enum DisplayType {
    private static let scale = 1.03, lineHeight = 1.1

    static func font(_ size: CGFloat, digits: Bool) -> CTFont {
        let weight: Double = size < 30 ? 540 : 440
        guard let base = Typeface.display else {
            let plain = NSFont.systemFont(ofSize: size, weight: .medium)
            return digits ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium) : plain
        }
        return Typeface.font(base, size: size * scale, weight: weight, digits: digits)
    }
    static func tracking(_ size: CGFloat) -> CGFloat { size * scale * (size < 30 ? -0.016 : -0.026) }

    /// Spacing for a stack of single lines, so that they sit `lineHeight` apart whatever leading the font carries.
    static func lineGap(_ size: CGFloat) -> CGFloat {
        let f = font(size, digits: false)
        return size * scale * lineHeight - (CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetLeading(f)).rounded(.up)
    }
}

enum UIWeight: Double { case regular = 400, medium = 500, semibold = 600 }

@MainActor extension Font {
    /// Everything except headings and big figures.
    static func ui(_ size: CGFloat, _ weight: UIWeight = .regular, digits: Bool = false) -> Font {
        guard let base = Typeface.ui else {
            let plain = Font.system(size: size, weight: weight == .semibold ? .semibold : weight == .medium ? .medium : .regular)
            return digits ? plain.monospacedDigit() : plain
        }
        return Font(Typeface.font(base, size: size, weight: weight.rawValue, digits: digits))
    }
}

extension View {
    /// Headings, the name and the big sizes.
    func display(_ size: CGFloat, digits: Bool = false) -> some View {
        font(Font(DisplayType.font(size, digits: digits))).tracking(DisplayType.tracking(size))
    }
}
