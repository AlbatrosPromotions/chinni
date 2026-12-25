import ChinniCore
import SwiftUI

enum Format {
    static var locale: Locale { Language.current.locale }

    /// "12,4" and "GB" apart, so the unit can be set smaller.
    static func parts(_ bytes: Int64) -> (number: String, unit: String) {
        let units = Language.current.sizeUnits
        var v = Double(max(0, bytes)), i = 0
        while v >= 999.5, i < units.count - 1 { v /= 1000; i += 1 }
        let digits = i >= 3 && v < 100 ? 1 : 0
        return (v.formatted(.number.precision(.fractionLength(0...digits)).locale(locale)), units[i])
    }
    static func size(_ bytes: Int64) -> String { let p = parts(bytes); return "\(p.number)\u{00A0}\(p.unit)" }

    /// "8,4" and "/ 18,9 MB": both in the unit of the whole and always with the same number of digits, so that nothing jumps while it grows.
    static func progress(_ done: Int64, of total: Int64?) -> (done: String, rest: String) {
        let units = Language.current.sizeUnits, i = (total ?? done) >= 999_500_000 ? 3 : 2, unit = i == 3 ? 1e9 : 1e6
        func number(_ b: Int64) -> String { (Double(b) / unit).formatted(.number.precision(.fractionLength(1)).locale(locale)) }
        return (number(done), (total.map { "/ \(number($0))\u{00A0}" } ?? "") + units[i])
    }
    /// "3,2" and "MB/s".
    static func rate(_ perSecond: Double) -> (number: String, unit: String) {
        let units = Language.current.sizeUnits, isMega = perSecond >= 999_500
        return ((perSecond / (isMega ? 1e6 : 1e3)).formatted(.number.precision(.fractionLength(isMega ? 1 : 0)).locale(locale)), tr("\(units[isMega ? 2 : 1])/s"))
    }

    /// Memory is sold and shown in powers of two: 16 GB is 17 179 869 184 bytes.
    static func memoryParts(_ bytes: Int64) -> (number: String, unit: String) {
        parts(Int64(Double(bytes) / (bytes >= 1 << 30 ? 1.073_741_824 : 1.048_576)))
    }
    static func memory(_ bytes: Int64) -> String { let p = memoryParts(bytes); return "\(p.number)\u{00A0}\(p.unit)" }

    /// Dollars, the way the providers bill. Some questions cost a fraction of a cent.
    static func money(_ dollars: Double) -> String {
        let shown = dollars <= 0 ? 0 : max(0.001, dollars)
        return "$" + shown.formatted(.number.precision(.fractionLength(shown == 0 ? 0 : shown < 0.0095 ? 3 : 2)).locale(locale))
    }

    /// "$0,002–0,08"
    static func money(_ least: Double, to most: Double) -> String { money(least) + "–" + money(most).dropFirst() }

    static func ago(_ date: Date?) -> String? {
        guard let date, date > .init(timeIntervalSince1970: 86_400) else { return nil }
        let days = Int(Date().timeIntervalSince(date) / 86_400)
        switch days {
        case ..<1: return tr("bugun")
        case 1: return tr("keça")
        case ..<60: return tr("\(days) kun oldin")
        case ..<730: return tr("\(days / 30) oy oldin")
        default: return tr("\(days / 365) yil oldin")
        }
    }
}

/// Colours follow the plate: porcelain, ink, and the glaze of the current section.
struct Palette: Equatable {
    var glaze: Color
    var bright: Color

    init(_ style: PlateStyle) {
        let g = style.glaze
        glaze = Color(.sRGB, red: Double(g.x), green: Double(g.y), blue: Double(g.z))
        // The same hue lifted for small marks on the dark room.
        func lift(_ v: Float) -> Double { Double(v) * 0.55 + 0.42 }
        bright = Color(.sRGB, red: lift(g.x), green: lift(g.y), blue: lift(g.z))
    }
    func mark(_ scheme: ColorScheme) -> Color { scheme == .dark ? bright : glaze }
}

extension EnvironmentValues {
    @Entry var palette = Palette(.home)
}

struct GlazeButtonStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(.strong, .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .frame(height: 42)
            .background {
                Capsule().fill(palette.glaze)
                    .overlay { Capsule().fill(.white.opacity(hovering ? 0.12 : 0)) }
                    .overlay {
                        Capsule().strokeBorder(
                            LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    }
                    .shadow(color: palette.glaze.opacity(isEnabled ? 0.35 : 0), radius: hovering ? 14 : 9, y: 5)
            }
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.2), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

struct QuietButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(.body, .medium))
            .foregroundStyle(.primary.opacity(hovering ? 1 : 0.75))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(.primary.opacity(configuration.isPressed ? 0.12 : hovering ? 0.08 : 0.05), in: Capsule())
            .animation(.easeOut(duration: 0.15), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}
