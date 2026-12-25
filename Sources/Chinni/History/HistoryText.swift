import ChinniCore
import Foundation

/// Everything the history says, in one place. The menu bar and the notice use the same words.
enum HistoryText {
    // MARK: Days

    private static func date(_ day: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: day - DiskHistory.day(), to: .now) ?? .now
    }
    private static func weekday(_ day: Int) -> Int { Calendar.current.component(.weekday, from: date(day)) }
    static func short(_ day: Int) -> String { date(day).formatted(.dateTime.day().month(.wide).locale(Format.locale)) }

    /// "Seşanba kuni", as a sentence begins.
    static func onDay(_ day: Int, today: Int = DiskHistory.day()) -> String {
        switch today - day {
        case 0: return tr("Bugun")
        case 1: return tr("Keça")
        case 2...6:
            return switch weekday(day) {
            case 1: tr("Yakşanba kuni")
            case 2: tr("Duşanba kuni")
            case 3: tr("Seşanba kuni")
            case 4: tr("Çorşanba kuni")
            case 5: tr("Payşanba kuni")
            case 6: tr("Juma kuni")
            default: tr("Şanba kuni")
            }
        default: return tr("\(short(day)) kuni")
        }
    }
    /// "seşanba, 22-dekabr"
    static func name(_ day: Int, today: Int = DiskHistory.day()) -> String {
        if day == today { return tr("bugun, \(short(day))") }
        let w = switch weekday(day) {
        case 1: tr("yakşanba")
        case 2: tr("duşanba")
        case 3: tr("seşanba")
        case 4: tr("çorşanba")
        case 5: tr("payşanba")
        case 6: tr("juma")
        default: tr("şanba")
        }
        return "\(w), \(short(day))"
    }

    // MARK: Owners

    static func name(_ o: DiskOwner) -> String {
        switch o {
        case .program(let name): name
        case .place(let path): folder(path)
        case .worktrees: tr("Loyiha nusxalari")
        case .backups: tr("iPhone nusxalari")
        case .photos: tr("Fotolar")
        case .mail: tr("Mail")
        case .messages: tr("Messages")
        case .trash: tr("Savat")
        case .swap: tr("Xotiraga siğmagani")
        case .shared: tr("Umumiy nusxalar")
        case .system: tr("macOS va boşqalar")
        case .small: tr("Mayda narsalar")
        }
    }
    private static func folder(_ path: String) -> String {
        path == "~" ? tr("Uy papkasi") : path.split(separator: "/").last.map(String.init) ?? path
    }
    /// What an owner without a name of its own is, for those who meet it the first time.
    static func about(_ o: DiskOwner) -> String? {
        switch o {
        case .worktrees: tr("AI agentlar oçgan nusxalar")
        case .swap: tr("macOS xotiradan diskka köçirgan qism")
        case .shared: tr("Bir neça nusxa birga işlatadigan joy")
        case .system: tr("Yangilanişlar, vaqtinçalik fayllar va oçilmaydigan papkalar")
        case .small: tr("Har biri 20 MB dan kiçik özgarişlar")
        default: nil
        }
    }

    // MARK: The answer

    /// Two short lines. A day that was only traced says what was written then and is still here, not how much the disk grew.
    static func headline(_ a: DiskAnswer, isTraced: Bool) -> [String] {
        switch a {
        case .day(let day, .program(let name), let bytes):
            let when = onDay(day), much = Format.size(bytes)
            return (isTraced ? tr("\(when) \(name)\n\(much) yozgan") : tr("\(when) \(name)\n\(much) qöşdi")).components(separatedBy: "\n")
        case .day(let day, let owner, let bytes):
            return tr("\(onDay(day)) \(Format.size(bytes))\nqöşildi: \(name(owner))").components(separatedBy: "\n")
        case .slowly(let owner, let bytes, let days):
            return tr("Oxirgi \(days) kunda \(Format.size(bytes))\nqöşildi: \(name(owner))").components(separatedBy: "\n")
        case .quiet: return tr("Oxirgi kunlarda\nkatta özgariş yöq").components(separatedBy: "\n")
        }
    }

    /// The forecast with its date, if it is near enough to have one.
    @MainActor static func story(_ f: DiskHistory.Forecast, today: Int = DiskHistory.day()) -> String {
        guard case .fills(let days, let perDay) = f, (1...60).contains(days) else { return BarText.story(f) }
        return tr("Kuniga örtaça \(Format.size(perDay)) qöşilyapti. Şunday ketsa, disk \(days) kundan keyin, \(short(today + days)) kuni töladi.")
    }
    static func beam(_ day: Int) -> String { tr("\(short(day)), disk töladi") }

    static func added(_ bytes: Int64) -> String { "+" + Format.size(bytes) }
    static func removed(_ bytes: Int64) -> String { "−" + Format.size(bytes) }

    static var lastMonth: String { tr("Oxirgi \(Ribbon.days) kun") }
    static var all: String { tr("Hamma kunlar") }
    static var nothing: String { tr("Bu kuni sezilarli özgariş bölmagan") }
    static func most(on day: Int) -> String { tr("eng köpi \(short(day)) kuni") }
    static func traced(until day: Int) -> String {
        tr("\(short(day))gaça bölgan kunlar fayllar diskka tuşgan sanadan tiklandi. Undan oldin öçirilganlari körinmaydi, keyingi kunlar esa aniq ölçanadi.")
    }
    static func restored(until day: Int) -> String { tr("\(short(day))gaça tiklangan") }
}

extension String {
    /// A day's name opens a heading with a capital letter and stays small inside a sentence.
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
