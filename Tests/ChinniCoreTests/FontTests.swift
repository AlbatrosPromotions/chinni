import CoreText
import Foundation
import Testing

/// The bundled fonts must draw the new alphabet, and their `tnum` digits must be equally wide or counting numbers shake.
@Test(arguments: ["RedHatDisplay", "RedHatText", "Montserrat", "GoogleSans"])
func bundledFont(_ name: String) throws {
    let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/Fonts/\(name).ttf").standardizedFileURL
    let base = try #require((CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])?.first)
    for weight in [400.0, 440, 500, 540, 600] {
        let attributes: [CFString: Any] = [
            kCTFontVariationAttribute: [0x7767_6874: weight],
            kCTFontFeatureSettingsAttribute: [[kCTFontOpenTypeFeatureTag: "tnum", kCTFontOpenTypeFeatureValue: 1] as [CFString: Any]],
        ]
        let font = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(base, attributes as CFDictionary), 100, nil)
        let widths = (0...9).map { digit in
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "\(digit)", attributes: [.init(kCTFontAttributeName as String): font]))
            return (CTLineGetTypographicBounds(line, nil, nil, nil) * 100).rounded()
        }
        #expect(Set(widths).count == 1, "\(weight): \(widths)")
        let letters = Array(("ÖöĞğŞşÇçʼ" + (name.hasPrefix("RedHat") ? "" : "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдеёжзийклмнопрстуфхцчшщъыьэюяЎўҚқҒғҲҳ«»–—№")).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: letters.count)
        #expect(CTFontGetGlyphsForCharacters(font, letters, &glyphs, letters.count))
    }
}
