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

    /// Days as a calendar counts them: last evening is yesterday, however few hours ago it was.
    static func days(since date: Date, now: Date = .now) -> Int {
        let c = Calendar.current
        return max(0, c.dateComponents([.day], from: c.startOfDay(for: date), to: c.startOfDay(for: now)).day ?? 0)
    }

    static func ago(_ date: Date?) -> String? {
        guard let date, date > .init(timeIntervalSince1970: 86_400) else { return nil }
        let days = days(since: date)
        switch days {
        case ..<1: return tr("bugun")
        case 1: return tr("keça")
        case ..<60: return tr("\(days) kun oldin")
        case ..<345: return tr("\(days / 30) oy oldin")
        // Two years less a few days are two years.
        default: return tr("\((days + 20) / 365) yil oldin")
        }
    }

    /// When a list was read: "bugun 14:20 da tekşirilgan".
    static func looked(_ date: Date, now: Date = .now) -> String {
        let time = date.formatted(.dateTime.hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits).locale(locale)), calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return tr("bugun \(time) da tekşirilgan") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) { return tr("keça \(time) da tekşirilgan") }
        return tr("\(date.formatted(.dateTime.day().month(.wide).locale(locale))), \(time) da tekşirilgan")
    }
}

/// One porcelain blue for everything that can be pressed or shows how much. Orange is kept for warnings (`Warn`),
/// and only the plate of this Mac has colours of its own.
enum Palette {
    /// A ground for white lettering, in both looks.
    static let glaze = Color(.sRGB, red: 0.105, green: 0.300, blue: 0.640)
    /// The same blue for lettering and small marks on a dark ground.
    static let bright = Color(.sRGB, red: 0.520, green: 0.690, blue: 0.980)
    static func mark(_ scheme: ColorScheme) -> Color { scheme == .dark ? bright : glaze }

    /// Parts of one whole, the biggest first: the stronger the blue, the bigger the part.
    static func part(_ i: Int, _ scheme: ColorScheme) -> Color { Color((scheme == .dark ? partsDark : partsLight)[min(3, i)]) }
    private static let partsLight: [SIMD3<Float>] = [[0.055, 0.245, 0.524], [0.166, 0.388, 0.730], [0.333, 0.525, 0.825], [0.520, 0.663, 0.885]]
    private static let partsDark: [SIMD3<Float>] = [[0.688, 0.801, 0.976], [0.471, 0.649, 0.927], [0.289, 0.499, 0.826], [0.172, 0.359, 0.649]]
}

extension Color {
    init(_ c: SIMD3<Float>) { self.init(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z)) }
}

/// Grounds that things lie on: a sheet of rows, and the heading of a group in it.
struct Ground: ShapeStyle {
    var light: Double, dark: Double
    func resolve(in e: EnvironmentValues) -> Color {
        e.colorScheme == .dark ? Color(red: dark - 0.007, green: dark, blue: dark + 0.017) : Color(red: light - 0.002, green: light, blue: light + 0.003)
    }
}
extension ShapeStyle where Self == Ground {
    static var sheet: Ground { Ground(light: 0.996, dark: 0.125) }
    static var heading: Ground { Ground(light: 0.972, dark: 0.142) }
    /// A question on top of everything, lighter than what it covers.
    static var dialog: Ground { Ground(light: 0.997, dark: 0.172) }
}

struct GlazeButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(.strong, .semibold))
            .foregroundStyle(isEnabled ? AnyShapeStyle(.white) : AnyShapeStyle(.off))
            .padding(.horizontal, 24)
            .frame(height: 42)
            // Off is grey, not a paler blue: white on pale blue could not be read in the light look.
            .background {
                Capsule().fill(isEnabled ? AnyShapeStyle(Palette.glaze) : AnyShapeStyle(.primary.opacity(0.07))).overlay { Capsule().fill(.white.opacity(hovering && isEnabled ? 0.12 : 0)) }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.2), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

struct QuietButtonStyle: ButtonStyle {
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isByTheCube) private var isByTheCube
    @Environment(\.colorScheme) private var scheme
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(.body, .medium))
            .foregroundStyle(isEnabled ? AnyShapeStyle(.primary.opacity(hovering ? 1 : 0.75)) : AnyShapeStyle(.off))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(isByTheCube ? .white.opacity((scheme == .dark ? 0.10 : 0.38) + (!isEnabled ? -0.05 : configuration.isPressed ? 0.16 : hovering ? 0.10 : 0)) : .primary.opacity(!isEnabled ? 0.025 : configuration.isPressed ? 0.12 : hovering ? 0.08 : 0.05), in: Capsule())
            .animation(.easeOut(duration: 0.15), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}
