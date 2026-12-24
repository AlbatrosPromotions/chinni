import CoreText
import SwiftUI

/// The two bundled families. Both draw Ö Ğ Ş Ç and have digits of equal width, so counting sizes do not shake.
/// If a file is missing the system fonts take over.
@MainActor enum Typeface {
    static let display = load("NotoSerifDisplay")
    static let ui = load("Geist")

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

    static func font(_ base: CTFontDescriptor, size: CGFloat, weight: Double, digits: Bool) -> Font {
        let wght = 0x7767_6874 // 'wght'
        var attributes: [CFString: Any] = [kCTFontVariationAttribute: [wght: weight]]
        if digits {
            attributes[kCTFontFeatureSettingsAttribute] = ["tnum", "lnum"].map {
                [kCTFontOpenTypeFeatureTag: $0, kCTFontOpenTypeFeatureValue: 1] as [CFString: Any]
            }
        }
        return Font(CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(base, attributes as CFDictionary), size, nil))
    }
}

enum UIWeight: Double { case regular = 400, medium = 500, semibold = 600 }

@MainActor extension Font {
    /// Headings, the name and the big sizes.
    static func display(_ size: CGFloat) -> Font {
        guard let base = Typeface.display else { return .system(size: size, weight: .medium, design: .serif).monospacedDigit() }
        return Typeface.font(base, size: size, weight: size < 30 ? 560 : 480, digits: true)
    }

    /// Everything else.
    static func ui(_ size: CGFloat, _ weight: UIWeight = .regular, digits: Bool = false) -> Font {
        guard let base = Typeface.ui else {
            let plain = Font.system(size: size, weight: weight == .semibold ? .semibold : weight == .medium ? .medium : .regular)
            return digits ? plain.monospacedDigit() : plain
        }
        return Typeface.font(base, size: size, weight: weight.rawValue, digits: digits)
    }
}
