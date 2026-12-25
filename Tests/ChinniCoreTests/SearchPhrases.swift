import Foundation
@testable import ChinniCore

/// A pretend Mac and the sentences people type at it. Each row says what must come first.
enum SearchPhrases {
    static let gb: Int64 = 1_000_000_000, mb: Int64 = 1_000_000

    static let items: [CleanItem] = {
        let home = URL(filePath: "/Users/x")
        func file(_ path: String, _ size: Double, _ days: Double) -> CleanItem {
            let url = home.appending(path: path)
            return CleanItem(url: url, kind: .largeFile, name: url.lastPathComponent, group: "Yaqinda işlatilgan", size: Int64(size * 1_000_000),
                             lastUsed: .now.addingTimeInterval(-days * 86_400), verdict: .review)
        }
        func tree(_ name: String, _ size: Double, _ days: Double, _ verdict: Verdict) -> CleanItem {
            CleanItem(url: home.appending(path: "Projects/dokon/.claude/worktrees/\(name)"), kind: .worktree(repository: home.appending(path: "Projects/dokon")), name: name,
                      group: "dokon", note: "Hammasi serverda saqlangan", size: Int64(size * 1_000_000), lastUsed: .now.addingTimeInterval(-days * 86_400), verdict: verdict)
        }
        func junk(_ path: String, _ isLog: Bool, _ size: Double, _ days: Double) -> CleanItem {
            let url = home.appending(path: path)
            return CleanItem(url: url, kind: .junk, name: url.lastPathComponent, group: isLog ? "Eski iş yozuvlari" : "Ilovalarning vaqtinça fayllari", note: "Ilova uni özi qayta yaratadi",
                             size: Int64(size * 1_000_000), lastUsed: .now.addingTimeInterval(-days * 86_400), verdict: .safe)
        }
        return [
            file("Documents/Shartnoma_Akmal_2026.docx", 0.3, 5), file("Documents/shartnoma eski.pdf", 1.2, 400), file("Documents/Diplom ishi.docx", 4, 700),
            file("Documents/diplom_ishi_final2.docx", 4.2, 690), file("Documents/Резюме.pdf", 0.4, 60), file("Documents/Договор аренды.docx", 0.2, 30),
            file("Documents/Ҳисобот 2025.xlsx", 0.9, 200), file("Documents/hisobot-noyabr.xlsx", 0.5, 25), file("Documents/budget 2026.xlsx", 0.1, 10),
            file("Documents/Invoice-0412.pdf", 0.1, 12), file("Documents/backup.sql", 900, 260),
            file("Downloads/tsetup.5.2.dmg", 110, 100), file("Downloads/Xcode_18.xip", 4000, 90), file("Downloads/dars.mkv", 300, 300), file("Downloads/eski-loyiha.zip", 700, 500),
            file("Downloads/rasmlar.zip", 45, 40), file("Downloads/node-v22.pkg", 80, 130), file("Downloads/Figma.dmg", 150, 210),
            file("Movies/sayohat-2024.mov", 3000, 400), file("Movies/toʻy.mp4", 2000, 20), file("Movies/Screen Recording 2026-12-20.mov", 220, 4),
            file("Pictures/IMG_2041.HEIC", 3, 15), file("Pictures/Tug'ilgan kun.jpg", 5, 50), file("Pictures/passport scan.jpg", 2, 90),
            file("Desktop/Screenshot 2026-12-23.png", 1, 1), file("Desktop/Снимок экрана 2026-12-01.png", 2, 23), file("Desktop/hisobot.pdf", 120, 2), file("Desktop/logo.psd", 240, 9),
            file("Music/Qo'shiq - Alvido.mp3", 8, 300), file("Models/llama-3-8b.gguf", 4700, 150), file("Virtual/Windows 11.utm", 38000, 250),
            tree("savat-sahifasi", 900, 45, .safe), tree("tolov-xatosi", 400, 5, .review), tree("login-dizayn", 650, 12, .safe),
            junk("Library/Caches/com.spotify.client", false, 1200, 3), junk("Library/Caches/com.google.Chrome", false, 800, 0), junk("Library/Caches/Homebrew", false, 300, 60),
            junk("Library/Caches/com.tinyspeck.slackmacgap", false, 500, 1), junk("Library/Logs/OldApp", true, 6, 200),
        ]
    }()

    static let apps: [InstalledApp] = [("Telegram", "ru.keepcoder.Telegram", 250.0, 1.0), ("Eskiz", "uz.sinov.eskiz", 1500, 220), ("Figma", "com.figma.Desktop", 600, 3), ("Google Chrome", "com.google.Chrome", 1300, 0),
                                       ("zoom.us", "us.zoom.xos", 300, 190), ("Microsoft Word", "com.microsoft.Word", 2100, 45), ("GarageBand", "com.sinov.garageband", 1100, 500)].map { name, id, size, days in
        InstalledApp(app: CleanItem(url: URL(filePath: "/Applications/\(name).app"), kind: .application(bundleID: id), name: name, group: "Ilovalar", size: Int64(size * 1_000_000),
                                    lastUsed: .now.addingTimeInterval(-days * 86_400), verdict: .review), leftovers: [], bundleID: id)
    }

    static let home = URL(filePath: "/Users/x")

    /// The names that must fill the first places, in any order; `exactly` also forbids anything after them.
    struct Row: Sendable, CustomStringConvertible {
        let sentence: String, first: [String], exactly: Bool
        var description: String { sentence }
        init(_ s: String, _ first: [String], exactly: Bool = false) { sentence = s; self.first = first; self.exactly = exactly }
    }

    private static let contracts = ["Shartnoma_Akmal_2026.docx", "shartnoma eski.pdf"], reports = ["hisobot.pdf", "hisobot-noyabr.xlsx", "Ҳисобот 2025.xlsx"]
    private static let shots = ["Screenshot 2026-12-23.png", "Снимок экрана 2026-12-01.png"], diplomas = ["Diplom ishi.docx", "diplom_ishi_final2.docx"]
    private static let films = ["sayohat-2024.mov", "toʻy.mp4", "dars.mkv", "Screen Recording 2026-12-20.mov"], setups = ["tsetup.5.2.dmg", "Xcode_18.xip", "node-v22.pkg", "Figma.dmg"]
    private static let trees = ["savat-sahifasi", "tolov-xatosi", "login-dizayn"], idle = ["Eskiz", "zoom.us", "GarageBand"]
    private static let caches = ["com.spotify.client", "com.google.Chrome", "Homebrew", "com.tinyspeck.slackmacgap"]

    static let rows: [Row] = [
        // A file by its name
        Row("shartnoma", contracts, exactly: true), Row("shartnomalar", contracts, exactly: true), Row("shartnomani top", contracts, exactly: true), Row("şartnoma", contracts, exactly: true),
        Row("шартнома", contracts, exactly: true), Row("shartnoma akmal", ["Shartnoma_Akmal_2026.docx"], exactly: true), Row("akmal bilan shartnoma", ["Shartnoma_Akmal_2026.docx"], exactly: true),
        Row("shartnma", contracts, exactly: true), Row("eski shartnoma", ["shartnoma eski.pdf"]), Row("diplom ishim qayerda", diplomas, exactly: true), Row("diplom ishi", diplomas, exactly: true),
        Row("hisobot", reports, exactly: true), Row("hisobot 2025", ["Ҳисобот 2025.xlsx"], exactly: true), Row("noyabr hisoboti", ["hisobot-noyabr.xlsx"], exactly: true), Row("hisobotlar excel", ["hisobot-noyabr.xlsx", "Ҳисобот 2025.xlsx"], exactly: true),
        Row("hisobot.pdf", ["hisobot.pdf"], exactly: true), Row("резюме", ["Резюме.pdf"], exactly: true), Row("rezyume", ["Резюме.pdf"], exactly: true), Row("договор", ["Договор аренды.docx"], exactly: true),
        Row("найди договор аренды", ["Договор аренды.docx"], exactly: true), Row("где мой договор", ["Договор аренды.docx"], exactly: true), Row("where is my invoice", ["Invoice-0412.pdf"], exactly: true), Row("invoice 0412", ["Invoice-0412.pdf"], exactly: true),
        Row("budget", ["budget 2026.xlsx"], exactly: true), Row("byudjet 2026", ["budget 2026.xlsx"]), Row("tug'ilgan kun rasmlari", ["Tug'ilgan kun.jpg"], exactly: true), Row("tuğilgan kun", ["Tug'ilgan kun.jpg"], exactly: true),
        Row("to'y videosi", ["toʻy.mp4"], exactly: true), Row("toy videosi", ["toʻy.mp4"], exactly: true), Row("sayohat videosi", ["sayohat-2024.mov"], exactly: true), Row("sayohat 2024", ["sayohat-2024.mov"], exactly: true),
        Row("passport", ["passport scan.jpg"], exactly: true), Row("pasport", ["passport scan.jpg"], exactly: true), Row("паспорт", ["passport scan.jpg"], exactly: true), Row("img_2041", ["IMG_2041.HEIC"], exactly: true), Row("logo", ["logo.psd"]),
        Row("alvido qo'shig'i", ["Qo'shiq - Alvido.mp3"], exactly: true), Row("windows", ["Windows 11.utm"], exactly: true), Row("llama modeli", ["llama-3-8b.gguf"], exactly: true), Row("savat", ["savat-sahifasi"], exactly: true),
        // Kinds
        Row("skrinshotlar", shots, exactly: true), Row("ekran rasmlari", shots, exactly: true), Row("скриншоты", shots, exactly: true), Row("screenshots", shots, exactly: true), Row("снимки экрана", shots, exactly: true),
        Row("screen recordings", ["Screen Recording 2026-12-20.mov"], exactly: true), Row("ekran yozuvi", ["Screen Recording 2026-12-20.mov"], exactly: true), Row("запись экрана", ["Screen Recording 2026-12-20.mov"], exactly: true),
        Row("pdf", ["hisobot.pdf", "shartnoma eski.pdf", "Резюме.pdf", "Invoice-0412.pdf"], exactly: true), Row("pdf fayllar", ["hisobot.pdf", "shartnoma eski.pdf", "Резюме.pdf", "Invoice-0412.pdf"], exactly: true),
        Row("word hujjatlar", contracts.prefix(1) + diplomas + ["Договор аренды.docx"], exactly: true), Row("excel jadvallar", ["Ҳисобот 2025.xlsx", "hisobot-noyabr.xlsx", "budget 2026.xlsx"], exactly: true), Row("таблицы excel", ["Ҳисобот 2025.xlsx", "hisobot-noyabr.xlsx", "budget 2026.xlsx"], exactly: true),
        Row("videolar", films, exactly: true), Row("все видео", films, exactly: true), Row("kinolar", films, exactly: true), Row("musiqalar", ["Qo'shiq - Alvido.mp3"], exactly: true), Row("o'rnatish fayllari", setups, exactly: true),
        Row("installers", setups, exactly: true), Row("установочные файлы", setups, exactly: true), Row("dmg", ["tsetup.5.2.dmg", "Figma.dmg"], exactly: true), Row("dmg fayllar", ["tsetup.5.2.dmg", "Figma.dmg"], exactly: true), Row("zip arxivlar", ["eski-loyiha.zip", "rasmlar.zip"], exactly: true),
        Row("fotoshop fayllari", ["logo.psd"], exactly: true), Row("virtual mashina", ["Windows 11.utm"], exactly: true), Row("ai modellar", ["llama-3-8b.gguf"], exactly: true), Row("нейросети", ["llama-3-8b.gguf"], exactly: true), Row("baza nusxasi", ["backup.sql"], exactly: true),
        // Size
        Row("eng katta fayllar", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip"]), Row("eng katta 3 ta fayl", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip"], exactly: true), Row("top 3 largest files", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip"], exactly: true),
        Row("самый большой файл", ["Windows 11.utm"]), Row("the biggest file", ["Windows 11.utm"]), Row("1 gb dan katta fayllar", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip", "sayohat-2024.mov", "toʻy.mp4"], exactly: true),
        Row("bir gigabaytdan katta videolar", ["sayohat-2024.mov", "toʻy.mp4"], exactly: true), Row("файлы от 2 гб", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip", "sayohat-2024.mov", "toʻy.mp4"], exactly: true), Row("files bigger than 2 gigs", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip", "sayohat-2024.mov"]),
        Row("katta videolar", ["sayohat-2024.mov", "toʻy.mp4"], exactly: true), Row("og'ir fayllar", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip"]), Row("joyni nima yeyapti", ["Windows 11.utm"]), Row("nima ko'p joy olgan", ["Windows 11.utm"]), Row("что занимает место", ["Windows 11.utm"]), Row("what is taking up space", ["Windows 11.utm"]),
        // Time
        Row("kecha ochilgan fayllar", ["Screenshot 2026-12-23.png"]), Row("shu hafta yuklangan fayllar", [], exactly: true), Row("bugungi skrinshotlar", [], exactly: true), Row("oxirgi haftadagi fayllar", ["Screen Recording 2026-12-20.mov", "Screenshot 2026-12-23.png", "hisobot.pdf", "Shartnoma_Akmal_2026.docx"], exactly: true),
        Row("bir yildan beri ochilmagan fayllar", ["sayohat-2024.mov", "eski-loyiha.zip", "shartnoma eski.pdf"] + diplomas, exactly: true), Row("файлы, которые я не открывал год", ["sayohat-2024.mov", "eski-loyiha.zip", "shartnoma eski.pdf"] + diplomas, exactly: true), Row("files not opened in a year", ["sayohat-2024.mov", "eski-loyiha.zip", "shartnoma eski.pdf"] + diplomas, exactly: true),
        Row("eski yuklamalar", ["dars.mkv", "eski-loyiha.zip", "Figma.dmg"], exactly: true), Row("старые загрузки", ["dars.mkv", "eski-loyiha.zip", "Figma.dmg"], exactly: true), Row("old downloads", ["dars.mkv", "eski-loyiha.zip", "Figma.dmg"], exactly: true),
        // Place
        Row("ish stolidagi rasmlar", shots + ["logo.psd"], exactly: true), Row("rabochiy stoldagi fayllar", shots + ["logo.psd", "hisobot.pdf"], exactly: true), Row("что на рабочем столе", shots + ["logo.psd", "hisobot.pdf"], exactly: true), Row("yuklab olingan videolar", ["dars.mkv"], exactly: true), Row("downloads papkasidagi zip", ["eski-loyiha.zip", "rasmlar.zip"], exactly: true),
        Row("hujjatlar papkasidagi pdf", ["shartnoma eski.pdf", "Резюме.pdf", "Invoice-0412.pdf"], exactly: true), Row("documents papkasi", ["backup.sql"]),
        // Apps
        Row("telegram", ["Telegram"]), Row("телеграм", ["Telegram"]), Row("хром", ["Google Chrome"]), Row("chrome", ["Google Chrome"]), Row("xrom keshi", ["com.google.Chrome"], exactly: true), Row("zoom", ["zoom.us"], exactly: true), Row("ворд", ["Microsoft Word"]), Row("фигма", ["Figma"]),
        Row("ishlatmayotgan ilovalarim", idle, exactly: true), Row("kerak bo'lmagan ilovalar", idle, exactly: true), Row("eng katta ilova", ["Microsoft Word"]), Row("men ishlatmaydigan dasturlar", idle, exactly: true), Row("программы которыми я не пользуюсь", idle, exactly: true), Row("apps i never use", idle, exactly: true), Row("unused apps", idle, exactly: true), Row("большие программы", ["Microsoft Word", "Eskiz", "Google Chrome", "GarageBand", "Figma"], exactly: true),
        // Caches, logs, worktrees
        Row("kesh", caches, exactly: true), Row("keshlarni tozala", caches, exactly: true), Row("spotify", ["com.spotify.client"], exactly: true), Row("slack keshi", ["com.tinyspeck.slackmacgap"], exactly: true), Row("очисти кэш", caches, exactly: true), Row("clear cache", caches, exactly: true), Row("loglar", ["OldApp"], exactly: true),
        Row("claude worktree", trees, exactly: true), Row("claude papkalari", trees, exactly: true), Row("eski worktreelar", ["savat-sahifasi"], exactly: true), Row("worktreelarni o'chir", trees, exactly: true), Row("ворктри", trees, exactly: true),
        Row("bexatar o'chirsa bo'ladigan narsalar", caches + ["OldApp", "savat-sahifasi", "login-dizayn"], exactly: true), Row("что можно удалить", caches + ["OldApp", "savat-sahifasi", "login-dizayn"], exactly: true), Row("what can I delete", caches + ["OldApp", "savat-sahifasi", "login-dizayn"], exactly: true), Row("nimani o'chirsam bo'ladi", caches + ["OldApp", "savat-sahifasi", "login-dizayn"], exactly: true),
    ]

    /// Written after the search was tuned on the rows above, to see how it does on sentences it was not made for.
    static let fresh: [Row] = [
        Row("menga diplomimni topib ber", diplomas, exactly: true), Row("akmalga yozgan shartnoma", ["Shartnoma_Akmal_2026.docx"]), Row("noyabrdagi hisobot fayli", ["hisobot-noyabr.xlsx"]), Row("logotip", ["logo.psd"]), Row("o'tgan yilgi video", ["sayohat-2024.mov"]),
        Row("eng oxirgi skrinshot", ["Screenshot 2026-12-23.png"]), Row("dars videolari", ["dars.mkv"]), Row("kompyuterim to'lib qoldi", ["Windows 11.utm"]), Row("disk to'ldi nima qilay", ["Windows 11.utm"]), Row("joy bo'shatish kerak", caches + ["OldApp", "savat-sahifasi", "login-dizayn"]),
        Row("hech qachon ochilmagan dasturlar", idle), Row("telegramni o'chirmoqchiman", ["Telegram"]), Row("word dasturi", ["Microsoft Word"]), Row("5 gb atrofidagi fayllar", ["llama-3-8b.gguf"]),
        Row("100 mb dan 200 mb gacha", ["Figma.dmg", "tsetup.5.2.dmg", "hisobot.pdf"], exactly: true), Row("yuklamalardagi eng katta fayl", ["Xcode_18.xip"]), Row("pasport rasmi", ["passport scan.jpg"], exactly: true), Row("eng eski hujjat", ["Diplom ishi.docx"]), Row("mp3 qo'shiqlar", ["Qo'shiq - Alvido.mp3"], exactly: true),
        Row("покажи большие видео", ["sayohat-2024.mov", "toʻy.mp4"]), Row("найди мое резюме", ["Резюме.pdf"], exactly: true), Row("куда делось место на диске", ["Windows 11.utm"]), Row("диск заполнен", ["Windows 11.utm"]), Row("что можно почистить", caches + ["OldApp", "savat-sahifasi", "login-dizayn"]),
        Row("файлы за вчера", ["Screenshot 2026-12-23.png"]), Row("документы за последний месяц", ["Shartnoma_Akmal_2026.docx", "budget 2026.xlsx", "Invoice-0412.pdf", "hisobot-noyabr.xlsx", "hisobot.pdf"]), Row("фото с дня рождения", []), Row("удали хром", ["Google Chrome"]), Row("кэш хрома", ["com.google.Chrome"], exactly: true),
        Row("самые старые файлы", ["Diplom ishi.docx"]), Row("установщик xcode", ["Xcode_18.xip"], exactly: true), Row("игры", []), Row("программы больше гигабайта", ["Microsoft Word", "Eskiz", "Google Chrome", "GarageBand"], exactly: true), Row("файлы весом больше 3 гигов", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip", "sayohat-2024.mov"], exactly: true),
        Row("find my resume", ["Резюме.pdf"]), Row("contract with akmal", ["Shartnoma_Akmal_2026.docx"]), Row("my disk is full", ["Windows 11.utm"]), Row("free up space", caches + ["OldApp", "savat-sahifasi", "login-dizayn"]), Row("movies i watched last week", ["Screen Recording 2026-12-20.mov"]),
        Row("photos older than 2 months", ["passport scan.jpg"], exactly: true), Row("chrome cache", ["com.google.Chrome"], exactly: true), Row("uninstall zoom", ["zoom.us"], exactly: true), Row("biggest apps", ["Microsoft Word"]), Row("spreadsheets", ["Ҳисобот 2025.xlsx", "hisobot-noyabr.xlsx", "budget 2026.xlsx"]),
        Row("pictures on my desktop", shots + ["logo.psd"], exactly: true), Row("huge files in downloads", ["Xcode_18.xip", "eski-loyiha.zip"], exactly: true), Row("ai model files", ["llama-3-8b.gguf"], exactly: true), Row("everything over 500 mb", ["Windows 11.utm", "llama-3-8b.gguf", "Xcode_18.xip"]),
    ]

    static func passes(_ row: Row, _ found: [String]) -> Bool {
        found.count >= row.first.count && Set(found.prefix(row.first.count)) == Set(row.first) && (!row.exactly || found.count == row.first.count)
    }
}
