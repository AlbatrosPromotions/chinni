import ChinniCore
import Foundation

/// Which language the app opens in, and how the choice is kept.
enum LanguageChoice {
    private static let key = "language", followsMac = "auto"

    /// Before anything is put into words, in the app and in the daily look alike.
    static func apply() {
        #if DEBUG
        if let word = ProcessInfo.processInfo.environment["CHINNI_LANG"].flatMap(Language.init) { Language.current = word; return }
        #endif
        // The menu bar speaks whatever the main app speaks.
        let d = BarControl.isHelper ? UserDefaults(suiteName: BarControl.mainID) ?? .standard : .standard
        switch d.string(forKey: key) {
        case followsMac: Language.current = .matching(macLanguages)
        case let word?: Language.current = Language(rawValue: word) ?? .uz
        case nil where BarControl.isHelper: Language.current = .matching(macLanguages)
        // Up to 0.5.0 the app spoke only Uzbek. Whoever used it then keeps it until they choose otherwise.
        case nil where d.object(forKey: "SULastCheckTime") != nil || d.object(forKey: "NSWindow Frame main") != nil: choose(.uz)
        case nil:
            d.set(followsMac, forKey: key)
            // Nobody has opened Cubeam here before.
            d.set(true, forKey: WelcomeView.due)
            Language.current = .matching(macLanguages)
        }
    }

    static func choose(_ language: Language) {
        Language.current = language
        #if DEBUG
        if ProcessInfo.processInfo.environment["CHINNI_LANG"] != nil { return }
        #endif
        let d = UserDefaults.standard
        d.set(language.rawValue, forKey: key)
        // macOS's own menus and permission questions follow from the next launch.
        d.set([language.rawValue] + macLanguages.filter { !$0.hasPrefix(language.rawValue) }, forKey: "AppleLanguages")
    }

    /// The order in System Settings, not the one this app may have set for itself.
    private static var macLanguages: [String] {
        UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String] ?? Locale.preferredLanguages
    }
}
