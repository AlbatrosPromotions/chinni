import ChinniCore
import CoreText
import SwiftUI

/// Red Hat draws Uzbek and English. It has no Cyrillic, so in Russian its nearest relatives take over the whole text:
/// two families side by side in one sentence would show. All four have Ö Ğ Ş Ç ʼ and, with `tnum`, digits of equal width.
/// If a file is missing the system font takes over.
@MainActor enum Typeface {
    enum Role { case display, ui }

    private static let latin = (display: load("RedHatDisplay"), ui: load("RedHatText"))
    private static let cyrillic = (display: load("Montserrat"), ui: load("GoogleSans"))
    static var isCyrillic: Bool { Language.current == .ru }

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
    static func font(_ role: Role, cyrillic isCyrillic: Bool, size: CGFloat, weight: Double, digits: Bool) -> CTFont? {
        let pair = isCyrillic ? cyrillic : latin
        guard let base = role == .display ? pair.display : pair.ui else { return nil }
        var attributes = settings(weight, digits: digits)
        // Russian file names inside Uzbek or English text.
        if !isCyrillic, let other = role == .display ? cyrillic.display : cyrillic.ui {
            attributes[kCTFontCascadeListAttribute] = [CTFontDescriptorCreateCopyWithAttributes(other, settings(weight, digits: digits) as CFDictionary)]
        }
        return CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(base, attributes as CFDictionary), size, nil)
    }

    private static func settings(_ weight: Double, digits: Bool) -> [CFString: Any] {
        let wght = 0x7767_6874 // 'wght'
        return [
            kCTFontVariationAttribute: [wght: weight],
            kCTFontFeatureSettingsAttribute: [digits ? "tnum" : "pnum", "lnum"].map {
                [kCTFontOpenTypeFeatureTag: $0, kCTFontOpenTypeFeatureValue: 1] as [CFString: Any]
            },
        ]
    }
}

/// How headings and big figures are set. Large letters need less space between them than small ones, and less weight.
@MainActor enum DisplayType {
    private static let lineHeight = 1.1
    /// Montserrat's letters are wider than Red Hat's, so they are set a little smaller.
    private static func scale(_ isCyrillic: Bool) -> CGFloat { isCyrillic ? 0.95 : 1.03 }

    static func font(_ size: CGFloat, digits: Bool, isCyrillic: Bool = Typeface.isCyrillic) -> CTFont {
        if let font = Typeface.font(.display, cyrillic: isCyrillic, size: size * scale(isCyrillic), weight: size < 30 ? 540 : 440, digits: digits) { return font }
        return digits ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: .medium) : NSFont.systemFont(ofSize: size, weight: .medium)
    }
    static func tracking(_ size: CGFloat, isCyrillic: Bool = Typeface.isCyrillic) -> CGFloat { size * scale(isCyrillic) * (size < 30 ? -0.016 : -0.026) }

    /// Spacing for a stack of single lines, so that they sit `lineHeight` apart whatever leading the font carries.
    static func lineGap(_ size: CGFloat) -> CGFloat {
        let f = font(size, digits: false)
        return size * scale(Typeface.isCyrillic) * lineHeight - (CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetLeading(f)).rounded(.up)
    }
}

enum UIWeight: Double { case regular = 400, medium = 500, semibold = 600 }

@MainActor extension Font {
    /// Everything except headings and big figures.
    static func ui(_ size: CGFloat, _ weight: UIWeight = .regular, digits: Bool = false) -> Font {
        if let font = Typeface.font(.ui, cyrillic: Typeface.isCyrillic, size: size, weight: weight.rawValue, digits: digits) { return Font(font) }
        let plain = Font.system(size: size, weight: weight == .semibold ? .semibold : weight == .medium ? .medium : .regular)
        return digits ? plain.monospacedDigit() : plain
    }
}

extension View {
    /// Headings, the name and the big sizes. The app's own name looks the same in every language.
    func display(_ size: CGFloat, digits: Bool = false, isName: Bool = false) -> some View {
        let isCyrillic = Typeface.isCyrillic && !isName
        return font(Font(DisplayType.font(size, digits: digits, isCyrillic: isCyrillic))).tracking(DisplayType.tracking(size, isCyrillic: isCyrillic))
    }
}
