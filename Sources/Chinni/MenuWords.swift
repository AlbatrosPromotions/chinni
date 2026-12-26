import AppKit
import ChinniCore

/// The menus macOS makes itself (Edit, Hide, Quit, the window sizes) come in the language of the Mac, and macOS has no Uzbek.
/// They are put into Cubeam's language here, and again whenever macOS adds or rewords one.
@MainActor
final class MenuWords {
    static let shared = MenuWords()
    private var isDue = false
    /// What was put on an item, so that it can be said in another language later. An item that macOS has renamed since is looked at anew.
    private struct Said { var phrase: Phrase, text: String }
    private let said = NSMapTable<NSMenuItem, Box>(keyOptions: .weakMemory, valueOptions: .strongMemory)
    private final class Box { var said: Said; init(_ s: Said) { said = s } }

    func begin() {
        for name in [NSMenu.didAddItemNotification, NSMenu.didChangeItemNotification, NSMenu.didBeginTrackingNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { MenuWords.shared.soon() } }
        }
        soon()
    }

    /// Many items change at once. The main queue also runs while a menu is open.
    func soon() {
        guard !isDue else { return }
        isDue = true
        DispatchQueue.main.async { MainActor.assumeIsolated { self.isDue = false; self.apply() } }
    }

    private func apply() {
        guard let main = NSApplication.shared.mainMenu else { return }
        walk(main)
    }

    private func walk(_ menu: NSMenu) {
        for item in menu.items where !item.isSeparatorItem {
            if let phrase = phrase(of: item) {
                let text = phrase.text(in: .current)
                said.setObject(Box(Said(phrase: phrase, text: text)), forKey: item)
                if item.title != text { item.title = text }
                // The bar shows the name of the menu, not of the item that holds it.
                if menu === NSApp.mainMenu, let sub = item.submenu, sub.title != text { sub.title = text }
            }
            // What other programs offer under "Services" is theirs to word.
            if let sub = item.submenu, sub !== NSApp.servicesMenu { walk(sub) }
        }
    }

    private func phrase(of item: NSMenuItem) -> Phrase? {
        if let s = said.object(forKey: item)?.said, s.text == item.title { return s.phrase }
        if let sub = item.submenu, sub === NSApp.servicesMenu { return "Xizmatlar" }
        if let action = item.action, let p = Self.byAction[NSStringFromSelector(action)] { return p }
        return Self.byTitle[Self.plain(item.title)]
    }

    private static let byAction: [String: Phrase] = [
        "orderFrontStandardAboutPanel:": "Cubeam haqida", "hide:": "Cubeamʼni yaşiriş", "hideOtherApplications:": "Boşqalarini yaşiriş",
        "unhideAllApplications:": "Hammasini körsatiş", "terminate:": "Cubeamʼdan çiqiş",
        "undo:": "Ortga qaytariş", "redo:": "Qayta bajariş", "cut:": "Qirqib oliş", "copy:": "Nusxa oliş", "paste:": "Qöyiş",
        "delete:": "Belgilanganni öçiriş", "selectAll:": "Hammasini tanlaş",
        "performClose:": "Oynani yopiş", "performMiniaturize:": "Oynani yiğiştiriş", "performZoom:": "Oynani kattalaştiriş", "arrangeInFront:": "Hammasini oldinga çiqariş",
        "startDictation:": "Aytib yozdiriş…", "stopDictation:": "Aytib yozdirişni töxtatiş",
    ]

    /// Apple keeps short words on one line with a space of another kind, and an item may lose it.
    private static func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{a0}", with: " ") }

    /// Under the words macOS uses on this Mac, whatever its language.
    private static let byTitle: [String: Phrase] = {
        let kit = Bundle(for: NSWindow.self)
        var all: [String: Phrase] = [:]
        for (table, words) in system {
            for (key, phrase) in words { all[plain(kit.localizedString(forKey: key, value: key, table: table))] = phrase }
        }
        return all
    }()

    private static let system: [String: [String: Phrase]] = [
        "InputManager": ["Edit": "Tahrir", "AutoFill": "Avtotöldiriş", "Contact…": "Kontakt…", "Passwords…": "Parollar…", "Credit Card…": "Bank kartasi…", "Emoji & Symbols": "Emoji va belgilar"],
        "MenuCommands": [
            "View": "Köriniş", "Window": "Oyna", "Help": "Yordam",
            "Enter Full Screen": "Butun ekranga yoyiş", "Exit Full Screen": "Butun ekrandan çiqiş",
            "Close All": "Hamma oynani yopiş", "Minimize All": "Hamma oynani yiğiştiriş", "Zoom All": "Hamma oynani kattalaştiriş", "Arrange in Front": "Oldinga terib çiqiş",
            "Fill": "Ekranni töldiriş", "Center": "Ekran ortasiga", "Move & Resize": "Joyi va ölçami", "Full Screen Tile": "Butun ekranda yonma-yon",
            "Return to Previous Size": "Oldingi ölçamga qaytariş", "Halves": "Ekranning yarmi", "Quarters_Header": "Ekranning çoragi", "Quarters_MenuItem": "Çoraklarda", "Arrange": "Oynalarni joylaş",
            "Left": "Çapda", "Right": "Öngda", "Top": "Tepada", "Bottom": "Pastda",
            "Top Left": "Tepada çapda", "Top Right": "Tepada öngda", "Bottom Left": "Pastda çapda", "Bottom Right": "Pastda öngda",
            "Left & Right": "Çapda va öngda", "Right & Left": "Öngda va çapda", "Top & Bottom": "Tepada va pastda", "Bottom & Top": "Pastda va tepada",
            "Left & Quarters": "Çapda va çoraklarda", "Right & Quarters": "Öngda va çoraklarda", "Top & Quarters": "Tepada va çoraklarda", "Bottom & Quarters": "Pastda va çoraklarda",
            "Left of Screen": "Ekranning çap tomoni", "Right of Screen": "Ekranning öng tomoni",
            "Replace Tiled Window": "Yonidagi oynani almaştiriş", "Remove Window from Set": "Oynani yonma-yonlikdan çiqariş",
        ],
    ]
}
