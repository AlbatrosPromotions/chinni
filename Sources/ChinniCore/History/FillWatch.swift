import Foundation

/// Decides when the coming full disk is worth a word. The point is to speak while there is still time.
public enum FillWatch {
    /// Farther away than this it is a guess about a guess.
    public static let sight = Ribbon.sight
    /// From here on there is no time to wait for next week's notice.
    static let close = 3

    /// The last notice: when, and how many days were left then.
    public struct Told: Sendable, Equatable {
        public var date: Date
        public var days: Int
        public init(date: Date, days: Int) { self.date = date; self.days = days }
    }

    /// Once a week at most. Only the news that three days are left comes sooner, and only once.
    public static func shouldTell(_ forecast: DiskHistory.Forecast, told: Told?, now: Date = .now) -> Bool {
        guard case .fills(let days, _) = forecast, days <= sight else { return false }
        guard let told else { return true }
        let quiet = now.timeIntervalSince(told.date)
        // A clock set back must not silence it for good.
        return quiet < 0 || quiet >= 7 * 86_400 || (days <= close && told.days > close)
    }

    /// Whoever brought most in these days, for the notice and the menu bar. The system itself cannot be asked to stop.
    public static func growers(_ diary: DiskDiary, last days: Int = 7, today: Int = DiskHistory.day()) -> [DiskSum] {
        DiskDiary.sums(diary.pages(last: days, today: today)).filter { !$0.owner.isVague && $0.net >= 200_000_000 }.sorted { ($0.net, $1.owner.word) > ($1.net, $0.owner.word) }
    }
}

/// When the page of a day is due.
public enum DiaryRule {
    /// Reading costs a minute or two of quiet work, so on battery it waits for the charger, up to three days.
    public static func isDue(_ last: Date?, onBattery: Bool, lowPower: Bool, now: Date = .now) -> Bool {
        guard !lowPower else { return false }
        guard let last else { return false }
        let since = abs(now.timeIntervalSince(last))
        return since >= (onBattery ? 72 : 20) * 3600
    }
}
