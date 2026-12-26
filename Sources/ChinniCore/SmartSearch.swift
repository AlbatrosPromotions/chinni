import Foundation

/// Turns a plain sentence into filters. Works by rules on this Mac: nothing is sent anywhere.
/// Understands Uzbek in the old, new and Cyrillic alphabets, Russian and English, whatever the language of the interface.
public struct SmartQuery: Sendable, Equatable {
    public enum Topic: Sendable, Equatable { case worktree, cache, log, junk, app, leftover, file }
    public enum Rule: Sendable, Equatable {
        case topic(Topic)
        case type(String, Set<String>)
        case size(ClosedRange<Int64>)
        case olderThan(days: Double)
        case newerThan(days: Double)
        case folder(String)
        case verdict(Verdict)
        /// Any of these in the name: screenshots have no type of their own.
        case named([String])
        case text(String)
        case order(Order)
        case limit(Int)
    }
    /// One understood piece, with the words it came from so it can be taken back out.
    public struct Part: Sendable, Equatable, Identifiable {
        public var id: String { label }
        public let rule: Rule
        public let label: String
        public let words: Set<Int>
    }
    public enum Order: Sendable, Equatable { case largest, smallest, oldest, newest }

    public private(set) var parts: [Part] = []
    public private(set) var order: Order?
    public private(set) var limit: Int?
    let words: [Substring]

    public var isEmpty: Bool { parts.isEmpty }

    /// The sentence without the words of one part.
    public func text(without part: Part) -> String {
        words.enumerated().filter { !part.words.contains($0.offset) }.map { String($0.element) }.joined(separator: " ")
    }

    func without(_ part: Part) -> SmartQuery {
        var q = self
        q.parts.removeAll { $0.id == part.id }
        return q
    }

    // MARK: Words

    /// One spelling for all: "Boʻsh", "Böş", "бўш" and "bo'sh" become "bosh".
    public static func fold(_ s: some StringProtocol) -> String {
        var out = ""
        for c in s.lowercased().precomposedStringWithCanonicalMapping {
            if let r = letters[c] { out += r } else { out.append(c) }
        }
        return out.folding(options: .diacriticInsensitive, locale: nil)
    }
    private static let letters: [Character: String] = {
        var m: [Character: String] = ["ş": "sh", "ç": "ch", "ö": "o", "ğ": "g", "ı": "i"]
        for c in "ʻʼ'’‘`´" { m[c] = "" }
        let cyrillic: [(String, String)] = [
            ("а", "a"), ("б", "b"), ("в", "v"), ("г", "g"), ("д", "d"), ("е", "e"), ("ё", "yo"), ("ж", "j"), ("з", "z"), ("и", "i"), ("й", "y"),
            ("к", "k"), ("л", "l"), ("м", "m"), ("н", "n"), ("о", "o"), ("п", "p"), ("р", "r"), ("с", "s"), ("т", "t"), ("у", "u"), ("ф", "f"),
            ("х", "x"), ("ц", "ts"), ("ч", "ch"), ("ш", "sh"), ("щ", "sh"), ("ъ", ""), ("ы", "i"), ("ь", ""), ("э", "e"), ("ю", "yu"), ("я", "ya"),
            ("ў", "o"), ("қ", "q"), ("ғ", "g"), ("ҳ", "h")]
        for (a, b) in cyrillic { m[Character(a)] = b }
        return m
    }()

    private static let endings = ["larining", "laridan", "larida", "larini", "larning", "larni", "lardan", "larda", "larga", "larim", "lari", "lar",
                                  "ning", "dagi", "gacha", "dan", "da", "ga", "ni", "roq", "cha", "si", "im", "i", "s"]
    /// The word itself and the word without its endings: "videolarni" → "video".
    static func forms(_ w: String, shortest: Int = 3) -> [String] {
        var all = [w]
        var i = 0
        while i < all.count, all.count < 12 {
            for e in endings where all[i].hasSuffix(e) && all[i].count - e.count >= shortest {
                let cut = String(all[i].dropLast(e.count))
                if !all.contains(cut) { all.append(cut) }
            }
            i += 1
        }
        return all
    }

    /// Every way a name may be written, as typed first: "xromni" is also "xrom" and "chrome".
    static func spellings(_ w: String) -> [String] {
        let all = [w] + forms(w, shortest: w.count > 4 ? 3 : 4).dropFirst()
        // "кэш хрома": Russian endings are short.
        return all + (all + (1...2).filter { w.count > $0 + 3 }.map { String(w.dropLast($0)) }).compactMap { heard[$0] }
    }

    static func synonyms(_ w: String) -> [String] {
        let all = Set(forms(w))
        return meanings.filter { !$0.isDisjoint(with: all) }.flatMap { $0.subtracting(all) }
    }

    /// Edits between two words, a swap of neighbours counting as one. Gives up past `limit`.
    static func distance(_ a: some StringProtocol, _ b: some StringProtocol, limit: Int) -> Int? {
        let a = Array(a.utf8), b = Array(b.utf8)
        guard abs(a.count - b.count) <= limit else { return nil }
        var before = [Int](), last = Array(0...b.count)
        for i in 0..<a.count {
            var row = [i + 1]
            row.reserveCapacity(b.count + 1)
            for j in 0..<b.count {
                var d = min(last[j + 1] + 1, row[j] + 1, last[j] + (a[i] == b[j] ? 0 : 1))
                if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j] { d = min(d, before[j - 1] + 1) }
                row.append(d)
            }
            if row.min()! > limit { return nil }
            before = last
            last = row
        }
        return last[b.count] <= limit ? last[b.count] : nil
    }
    static func slack(_ count: Int) -> Int { count >= 9 ? 2 : count >= 5 ? 1 : 0 }

    // MARK: Vocabulary

    private static let sizes: [String: Int64] = {
        var m: [String: Int64] = [:]
        for w in ["kb", "kilobayt", "kilobayta", "kilobaytov", "kilobyte"] { m[w] = 1_000 }
        for w in ["mb", "mega", "megabayt", "megabayta", "megabaytov", "megabyte", "meg"] { m[w] = 1_000_000 }
        for w in ["gb", "giga", "gigabayt", "gigabayta", "gigabaytov", "gigabyte", "gig", "gega", "gigov", "gigi"] { m[w] = 1_000_000_000 }
        for w in ["tb", "tera", "terabayt", "terabayta", "terabyte"] { m[w] = 1_000_000_000_000 }
        return m
    }()
    private enum Span: Sendable {
        case day, week, month, year
        var days: Double { switch self { case .day: 1; case .week: 7; case .month: 30; case .year: 365 } }
        func untouched(_ n: Double) -> Phrase {
            switch self {
            case .day: "\(n) kundan beri tegilmagan"
            case .week: "\(n) haftadan beri tegilmagan"
            case .month: "\(n) oydan beri tegilmagan"
            case .year: "\(n) yildan beri tegilmagan"
            }
        }
        func recent(_ n: Double) -> Phrase {
            switch self {
            case .day: "Oxirgi \(n) kun"
            case .week: "Oxirgi \(n) hafta"
            case .month: "Oxirgi \(n) oy"
            case .year: "Oxirgi \(n) yil"
            }
        }
    }
    private static let spans: [String: Span] = {
        var m: [String: Span] = [:]
        for w in ["kun", "kunlik", "den", "dnya", "dney", "sutok", "sutki", "day"] { m[w] = .day }
        for w in ["hafta", "haftalik", "xafta", "nedelya", "nedeli", "nedel", "nedelyu", "nedele", "week"] { m[w] = .week }
        for w in ["oy", "oylik", "mesyats", "mesyatsa", "mesyatsev", "month"] { m[w] = .month }
        for w in ["yil", "yillik", "god", "goda", "godu", "let", "year"] { m[w] = .year }
        return m
    }()
    private static let numbers: [String: Double] = [
        "bir": 1, "ikki": 2, "uch": 3, "tort": 4, "besh": 5, "olti": 6, "yetti": 7, "sakkiz": 8, "toqqiz": 9, "on": 10, "yigirma": 20,
        "ottiz": 30, "qirq": 40, "ellik": 50, "yuz": 100, "ming": 1000, "yarim": 0.5,
        "odin": 1, "odnogo": 1, "odnu": 1, "dva": 2, "dve": 2, "dvux": 2, "tri": 3, "trex": 3, "tryox": 3, "chetire": 4, "pyat": 5, "shest": 6, "sem": 7, "vosem": 8, "devyat": 9,
        "desyat": 10, "dvadtsat": 20, "tridtsat": 30, "sto": 100, "poltora": 1.5, "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
        "eight": 8, "nine": 9, "ten": 10, "twenty": 20, "thirty": 30, "hundred": 100, "half": 0.5]
    private static let huge: Set<String> = ["ulkan", "ogromnie", "ogromnix", "huge", "enormous", "gigantic"]
    private static let more: Set<String> = ["katta", "kattaroq", "kop", "koproq", "ortiq", "oshiq", "yuqori", "ogir", "bolshe", "more", "over", "larger", "bigger", "above", "+", ">", "bolee", "svishe", "ot", "bolshie", "bolshix", "krupnie", "krupnix", "krupnee", "tyajelie", "tyajelee", "bigger", "least", "exceeding"]
    private static let less: Set<String> = ["kichik", "kichikroq", "kam", "kamroq", "yengil", "past", "menshe", "less", "under", "smaller", "below", "<", "menee", "do", "upto", "malenkie", "malenkix", "smaller"]
    private static let recent: Set<String> = ["oxirgi", "songgi", "shu", "bu", "ichida", "davomida", "mobaynida", "yangi", "poslednie", "posledniy", "poslednyuyu", "last", "recent", "posledniy", "poslednie", "poslednix", "poslednego", "poslednyuyu", "posledney", "past"]
    private static let past: Set<String> = ["oldin", "avval", "ilgari", "beri", "buyon", "eski", "eskiroq", "nazad", "starshe", "ago", "older", "otgan", "starshe", "staree", "tomu"]
    private static let old: Set<String> = ["eski", "eskirgan", "unutilgan", "stariy", "starie", "staroe", "old", "zabitie", "staruyu", "starix", "davno", "stale", "davnie"]
    private static let new: Set<String> = ["yangi", "yaqinda", "yaqindagi", "novie", "noviy", "new", "recent", "novix", "novuyu", "nedavnie", "nedavno", "nedavnix", "recently"]
    private static let untouched: Set<String> = ["ochilmagan", "ishlatilmagan", "tegilmagan", "kirilmagan", "foydalanilmagan", "qaralmagan", "ochmagan",
                                                 "ishlatmagan", "ishlatmayotgan", "ishlatmaydigan", "ochmaydigan", "ishlatilmaydigan", "ishlatilmayotgan", "ochilmayotgan", "unused", "neispolzuemie", "tegmagan", "untouched", "unopened", "neispolzuemix", "zabroshennie"]
    private static let touched: Set<String> = ["ochilgan", "ishlatilgan", "tegilgan", "ochgan", "ishlatgan", "ozgargan", "otkritie", "opened", "used", "touched"]
    private static let useless: Set<String> = ["keraksiz", "kerakmas", "nenujnie", "useless", "nenujnix", "nenujniy", "lishnie", "lishniy", "unneeded", "unnecessary", "needless"]
    private static let safe: Set<String> = ["bexatar", "xavfsiz", "havfsiz", "safe", "bezopasnie", "bezopasniy", "bezopasnix"]
    private static let busy: Set<String> = ["ochiq", "band", "ishlayotgan", "running", "otkrit", "zapushennie", "zanyatie", "zanyat", "busy"]
    private static let fileWords: Set<String> = ["fayl", "file", "fayli", "faylov", "faylami", "faylax"]
    private static let folderWords: Set<String> = ["papka", "papkasi", "papke", "papki", "folder", "directory"]
    /// "What can I delete?" Beside anything more exact these words add nothing.
    private static let removal: Set<String> = ["ochir", "ochirsa", "ochirsam", "ochirish", "ochirib", "ochiring", "ochirsak", "tozala", "tozalash", "tozalab", "tozalang", "tozalasam", "udali", "udalit", "udalyat", "udalyu", "steret", "sotri",
                                               "ochisti", "ochistit", "ochistka", "pochisti", "pochistit", "ubrat", "uberi", "delete", "remove", "erase", "clear", "clean", "cleanup", "wipe", "uninstall", "free", "osvobodi", "osvobodit", "boshat", "boshatish", "boshatib", "boshatsam", "pochistit", "ochirmoqchiman", "tozalamoqchiman"]
    private static let room: Set<String> = ["joy", "joyni", "xotira", "xotirani", "mesto", "mesta", "pamyat", "space", "storage", "memory", "disk", "diske", "diska", "kompyuter", "kompyuterim", "mac", "computer"]
    /// Names people write as they hear them.
    private static let heard: [String: String] = [
        "xrom": "chrome", "hrom": "chrome", "xrome": "chrome", "vord": "word", "eksel": "excel", "ekzel": "excel", "zum": "zoom", "slak": "slack", "spotifay": "spotify", "vatsap": "whatsapp", "vatsapp": "whatsapp", "votsap": "whatsapp",
        "fotoshop": "photoshop", "illyustrator": "illustrator", "fayrfoks": "firefox", "dropboks": "dropbox", "pauerpoint": "powerpoint", "poverpoint": "powerpoint", "yutub": "youtube", "noushn": "notion", "kursor": "cursor", "doker": "docker",
        "klod": "claude", "logotip": "logo", "ikskod": "xcode", "faynal": "final", "byudjet": "budget", "bekap": "backup"]
    /// The same thing in the three languages. Tried only when no name carries the word as typed.
    private static let meanings: [Set<String>] = [
        ["resume", "rezyume", "obyektivka"], ["shartnoma", "dogovor", "contract", "kontrakt", "agreement"], ["hisobot", "otchet", "otchyot", "report"], ["passport", "pasport"], ["budget", "budjet", "byudjet"],
        ["invoice", "invoys", "faktura"], ["diplom", "diploma"], ["ariza", "zayavlenie", "application"], ["guvohnoma", "svidetelstvo", "certificate", "sertifikat"], ["reja", "plan"], ["royxat", "spisok", "list"], ["dars", "urok", "lesson"],
        ["kitob", "kniga", "book"], ["toy", "svadba", "wedding"], ["sayohat", "puteshestvie", "travel", "trip"], ["loyiha", "proekt", "project"], ["tolov", "oplata", "payment"], ["chek", "receipt"], ["buyruq", "prikaz", "order"], ["taqdimot", "prezentatsiya", "presentation"]]
    private static let screenshots = ["screenshot", "screen shot", "snimok ekrana", "skrinshot", "ekran rasmi", "cleanshot"], recordings = ["screen recording", "zapis ekrana", "ekran yozuvi"]
    /// One program's files. Narrower than "documents" or "images" beside it.
    private static let formats: [(String, Set<String>, Set<String>)] = [
        ("Word", ["word", "vord"], ["doc", "docx"]), ("Excel", ["excel", "eksel", "ekzel", "jadval", "tablitsa", "tablitsi", "tablits", "spreadsheet"], ["xls", "xlsx", "csv"]), ("PowerPoint", ["powerpoint", "pauerpoint", "poverpoint", "taqdimot", "prezentatsiya", "prezentatsii", "presentation"], ["ppt", "pptx"]),
        ("Photoshop", ["photoshop", "fotoshop"], ["psd", "psb"])]
    /// On its own such a word is the program, not its files.
    private static let programs = ["word", "vord", "excel", "eksel", "ekzel", "powerpoint", "pauerpoint", "poverpoint", "photoshop", "fotoshop"]
    private static let full: Set<String> = ["toldi", "tolib", "tolgan", "tolyapti", "full", "zapolnen", "zabit", "zabilsya", "zapolnilsya", "zakonchilos", "zakanchivaetsya", "tugadi", "tugayapti", "qolmadi", "qolmayapti", "yetmayapti"]
    private static let around: Set<String> = ["atrofi", "atrofida", "atrofidagi", "taxminan", "okolo", "primerno", "about", "around", "approximately", "roughly"]
    private static let topics: [(Topic, Phrase, Set<String>)] = [
        (.worktree, "Loyiha nusxasi", ["worktree", "vorktri", "vorktre", "workree"]),
        (.cache, "Vaqtinça fayl", ["kesh", "vaqtincha", "vremenniy", "vremennie", "vremennix", "temporary", "cache", "kash", "kesha", "kesham"]),
        (.log, "Iş yozuvi", ["jurnal", "log", "logi", "jurnali", "logov", "jurnalov"]),
        (.leftover, "Ilova qoldiği", ["qoldiq", "qoldigi", "ostatki", "ostatkov", "leftover", "remnant", "residue"]),
        (.junk, "Keraksiz fayllar", ["musor", "axlat", "chiqindi", "chang", "junk", "garbage", "trash", "xlam"]),
        (.app, "Ilova", ["ilova", "dastur", "programma", "programmi", "programm", "prilojenie", "prilojeniya", "prilojeniy", "app", "application", "program"]),
    ]
    private static let types: [(Phrase, Set<String>, Set<String>)] = [
        ("Video", ["video", "kino", "film", "klip", "rolik", "filmov", "movie"], ["mp4", "mov", "mkv", "avi", "m4v", "webm", "wmv", "flv", "mpg", "mpeg", "mts"]),
        ("Rasm", ["rasm", "foto", "surat", "photo", "kartinka", "kartinki", "image", "picture", "kartinok", "fotografi", "fotografiy", "izobrajeniya", "snimki", "kartinka"],
         ["jpg", "jpeg", "png", "heic", "heif", "tiff", "tif", "psd", "psb", "raw", "cr2", "cr3", "nef", "arw", "dng", "gif", "webp", "svg", "ai", "xcf", "sketch", "bmp"]),
        ("Audio", ["audio", "musiqa", "muzika", "qoshiq", "pesni", "pesnya", "music", "muziku", "ovoz", "zvuk", "sound", "song"], ["mp3", "wav", "m4a", "aac", "flac", "aiff", "aif", "ogg", "logicx", "band"]),
        ("Arxiv", ["arxiv", "arhiv", "archive", "arxivi", "arxivov"], ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "zst"]),
        ("Örnatuvçi", ["ornatuvchi", "ornatgich", "installer", "ustanovshik", "ustanovshikov", "ustanovochnie", "obraz", "obrazov"], ["dmg", "pkg", "mpkg", "iso", "xip", "ipa", "apk", "exe", "msi"]),
        ("Hujjat", ["hujjat", "xujjat", "dokument", "dokumenti", "document", "kitob", "dokumentov", "kniga", "knigi", "book"],
         ["pdf", "doc", "docx", "ppt", "pptx", "xls", "xlsx", "key", "pages", "numbers", "epub", "txt", "csv", "rtf", "rtfd"]),
        ("AI modeli", ["model", "modeli", "modeley", "neyroset", "neyroseti", "neyrotarmoq"], ["gguf", "safetensors", "pt", "pth", "onnx", "ckpt", "mlmodel", "mlpackage"]),
        ("Virtual maşina", ["virtual", "virtualka", "virtualki", "virtualnie"], ["utm", "pvm", "vmwarevm", "vdi", "qcow2", "vmdk", "vhd", "sparsebundle"]),
        ("Baza nusxasi", ["baza", "bazi", "database"], ["sql", "dump", "bak", "sqlite", "db"]),
    ]
    private static let extensions: Set<String> = types.reduce(into: Set<String>()) { $0.formUnion($1.2) }.subtracting(["key", "pages", "numbers", "band", "raw", "ai", "db", "pt", "dump", "sketch"])
    private static let filler: Set<String> = [
        "everything", "vsyo", "vse", "hajmi", "hajmli", "vesom", "razmerom", "razmer", "size", "sized", "kuda", "delos", "delas", "qilay", "qilsam", "qoldi", "u", "s", "va", "bilan", "qayerda", "qayer", "qani", "nimani", "nimalar", "nimalarni", "boladi", "boladigan", "bolmaydi", "mumkin", "mumkinmi", "yeyapti", "yeb", "egalladi", "olyapti", "qilgan", "qilyapti", "nusxa", "nusxasi", "kopiya", "kopii", "copy", "ai", "ii", "sun", "iy",
        "moy", "moya", "moyo", "mojno", "nujno", "nado", "mogu", "mne", "yest", "takoe", "bolshe", "vsego", "can", "could", "should", "safely", "up", "eating", "uses", "most", "do", "does", "bekor", "qilib", "yubor", "ochib", "hamma", "barcha", "hammasi", "menga", "men", "meni", "mening", "korsat", "korsating", "top", "topib", "toping", "ber", "bering", "qidir", "izla",
        "qaysi", "qanday", "nima", "bor", "bormi", "kerak", "iltimos", "joy", "joyni", "disk", "diskni", "olgan", "olayotgan", "oladigan", "egallagan", "turgan", "yotgan",
        "bolgan", "ham", "yoki", "bir", "u", "bu", "shu", "narsa", "papka", "mashina", "uzoq", "vaqt", "anchadan", "beri", "buyon", "dan", "gacha", "kop", "juda", "eng", "ta",
        "mac", "macdagi", "kompyuter", "umuman", "hech", "qachon", "emas", "all", "the", "show", "find", "me", "and", "in", "of", "my", "than", "for", "with", "which", "that", "not",
        "vse", "pokaji", "naydi", "moi", "v", "na", "s", "iz", "ne", "chem", "za", "kotorie", "kotorimi", "kotoruyu", "kotoroe", "samie", "otkrivalis", "polzovalsya", "pokazat", "naydi", "nayti", "xochu", "mne", "chto", "kakie", "gde", "est", "li", "ili", "moix", "moyom", "moem", "svoi", "kotoriy", "kotorix", "ya", "oni", "bili", "bilo", "uje", "etot", "tut", "bolshoy", "esh", "samogo", "dannix", "mashini", "machine", "mesto", "mesta", "zanimayut", "zanimaet", "a", "an", "or", "is", "are", "was", "were", "have", "has", "had", "been", "i", "it", "they", "what", "where", "space", "taking", "take", "takes", "using", "to", "from", "on", "at", "by", "a", "over", "since", "long", "time", "ago", "please", "any", "every", "find", "list", "get", "give", "want", "need", "u", "o", "po", "ot", "do", "so", "za", "dlya", "vsex", "ves", "tolko", "kak", "kotoraya", "otkrival", "otkrivali"]

    // MARK: Reading the sentence

    private struct Token { var text: String; var number: Double?; var words: [Int]; var used = false }

    /// `isName` says whether a word occurs in what was found, so "telegram" is never mistaken for a misspelt keyword.
    public init(_ sentence: String, isName: (String) -> Bool = { _ in false }) {
        words = sentence.split(whereSeparator: \.isWhitespace)
        // "hisobot.pdf" is one name, not a kind of file.
        let isWhole = words.map { w in
            let f = Self.fold(w), dot = f.lastIndex(of: ".") ?? f.startIndex
            return dot > f.startIndex && Self.extensions.contains(String(f[f.index(after: dot)...])) && f[..<dot].contains(where: \.isLetter)
        }
        var t = Self.joined(Self.tokens(words))
        for (k, whole) in isWhole.enumerated() where whole {
            parts.append(Part(rule: .text(Self.fold(words[k])), label: "“\(words[k])”", words: [k]))
            t.removeAll { $0.words.contains(k) }
        }

        func forms(_ i: Int) -> [String] { Self.forms(t[i].text) }
        func exact(_ i: Int, _ set: Set<String>) -> Bool { t.indices.contains(i) && !t[i].used && forms(i).contains(where: set.contains) }
        func isAny(_ i: Int, _ set: Set<String>) -> Bool {
            if exact(i, set) { return true }
            guard t.indices.contains(i), !t[i].used, t[i].number == nil, t[i].text.count >= 5, !isName(t[i].text) else { return false }
            return forms(i).contains { f in
                f.count >= 5 && set.contains { $0.count >= 5 && $0.first == f.first && Self.distance(f, $0, limit: Self.slack($0.count)) != nil }
            }
        }
        /// Right beside a measure even a short misspelt word is clear: "1 gb dan ktta".
        func close(_ i: Int, _ set: Set<String>) -> Bool {
            if exact(i, set) { return true }
            guard t.indices.contains(i), !t[i].used, t[i].text.count >= 4 else { return false }
            return set.contains { $0.count >= 5 && $0.first == t[i].text.first && Self.distance(t[i].text, $0, limit: 1) != nil }
        }
        /// Measures are short words, so only the endings may differ: "gbdan", "oydan".
        func unit<V>(_ i: Int, _ table: [String: V]) -> (value: V, ending: String)? {
            guard t.indices.contains(i), !t[i].used else { return nil }
            let w = t[i].text
            if let v = table[w] { return (v, "") }
            for e in ["dan", "gacha", "gachan", "ga", "ni", "lik", "li", "da", "dagi", "s", "cha", "lab"] where w.hasSuffix(e) {
                if let v = table[String(w.dropLast(e.count))] { return (v, e) }
            }
            return nil
        }
        /// A number in digits or in words starting at `i`, and where it ends.
        func number(_ i: Int) -> (value: Double, next: Int)? {
            var k = i, total: Double?
            while t.indices.contains(k), !t[k].used {
                if let n = t[k].number { if total != nil { break }; total = n } else if let n = Self.numbers[t[k].text] {
                    if n >= 100, let sum = total { total = sum * n } else { total = (total ?? 0) + n }
                } else { break }
                k += 1
            }
            return total.map { ($0, k) }
        }
        func take(_ range: some Sequence<Int>) -> Set<Int> {
            var words: Set<Int> = []
            for i in range where t.indices.contains(i) { t[i].used = true; words.formUnion(t[i].words) }
            return words
        }
        /// Skips words that carry no meaning between a measure and its comparison.
        func after(_ i: Int) -> Int {
            var i = i
            while t.indices.contains(i), ["dan", "ham", "vaqt", "chem", "than", "ga"].contains(t[i].text) { i += 1 }
            return i
        }
        func add(_ rule: Rule, _ label: String, _ words: Set<Int>) {
            if !parts.contains(where: { $0.label == label }) { parts.append(Part(rule: rule, label: label, words: words)) }
        }

        // "Kompyuterim tölib qoldi", "my disk is full"
        if t.indices.contains(where: { exact($0, Self.full) }), t.indices.contains(where: { exact($0, Self.room) }) || t.count <= 3 {
            order = .largest
            add(.order(.largest), tr(Self.label(.largest)), take(t.indices.filter { exact($0, Self.full) || exact($0, Self.room) || exact($0, ["qoldi"]) }))
        }

        // Sizes: "1 GB dan katta", "500mb gacha", "1-5 GB", ">2gb".
        var i = 0
        while i < t.count {
            defer { i += 1 }
            // "больше гигабайта" is one gigabyte
            let bare = unit(i, Self.sizes) != nil && (exact(i - 1, Self.more) || exact(i - 1, Self.less) || close(after(i + 1), Self.more) || close(after(i + 1), Self.less))
            guard let (n, next) = bare ? (1, i) : number(i) else { continue }
            var low = n, high: Double?, at = next, scale = unit(at, Self.sizes)
            var skip = after(scale == nil ? at : at + 1)
            if t.indices.contains(skip), ["-", "do", "to", "and", "i"].contains(t[skip].text) { skip += 1 }
            if skip > at, let (m, end) = number(skip), let s = unit(end, Self.sizes) {
                low = n * Double(scale?.value ?? s.value)
                high = m * Double(s.value)
                at = end
                scale = s
            } else if let s = scale { low = n * Double(s.value) } else { continue }
            var end = at + 1, first = i
            let c = after(end)
            var lead = i - 1
            while t.indices.contains(lead), ["than", "chem", "at"].contains(t[lead].text) { lead -= 1 }
            if let high {
                if exact(c, ["gacha", "bolgan", "orasida", "oraligida"]) { end = c + 1 }
                if exact(lead, ["ot", "between", "from"]) { first = lead }
                let a = Self.bytes(min(low, high)), b = Self.bytes(max(low, high))
                add(.size(a...b), tr("\(Self.size(a)) dan \(Self.size(b)) gaça"), take(first..<end))
                continue
            }
            if exact(c, Self.around) || exact(lead, Self.around) {
                let a = Self.bytes(low * 0.8), b = Self.bytes(low * 1.2)
                add(.size(a...b), tr("\(Self.size(a)) dan \(Self.size(b)) gaça"), take(exact(c, Self.around) ? i..<(c + 1) : lead..<end))
                continue
            }
            var upTo = scale!.ending.hasPrefix("gacha")
            if close(c, Self.less) || exact(c, ["gacha"]) { upTo = true; end = c + 1 } else if close(c, Self.more) { end = c + 1 } else if exact(lead, Self.less) { upTo = true; first = lead } else if exact(lead, Self.more) { first = lead }
            let limit = Self.bytes(low)
            if upTo { add(.size(0...limit), tr("\(Self.size(limit)) dan kiçik"), take(first..<end)) } else { add(.size(limit...Int64.max), tr("\(Self.size(limit)) dan katta"), take(first..<end)) }
        }

        // Time: "bir oydan beri ochilmagan", "oxirgi 7 kun", "yarim yil".
        i = 0
        while i < t.count {
            defer { i += 1 }
            var n = 1.0, at = i, counted = false
            if let (v, next) = number(i), unit(next, Self.spans) != nil { n = v; at = next; counted = true }
            guard let span = unit(at, Self.spans) else { continue }
            let c = after(at + 1), fresh = exact(i - 1, Self.recent)
            var lead = i - 1
            while t.indices.contains(lead), ["than", "chem"].contains(t[lead].text) { lead -= 1 }
            let younger = exact(lead, ["newer", "younger", "novee"]), older = exact(lead, Self.past.union(Self.more))
            // "не открывали месяц"
            let refused = !fresh && !younger && !older && isAny(i - 1, Self.untouched) && !exact(i - 1, Self.touched)
            guard counted || fresh || younger || older || refused || exact(c, Self.past) || isAny(c, Self.untouched) || exact(c, Self.recent) else { continue }
            var newer = fresh || younger, first = fresh ? i - 1 : younger || older ? lead : refused ? i - 1 : i, end = at + 1
            // "not opened in the last month"
            if fresh, (max(0, i - 5)..<i).contains(where: { isAny($0, Self.untouched) && !exact($0, Self.touched) }) { newer = false }
            var k = c
            while t.indices.contains(k), k < c + 3 {
                if isAny(k, Self.untouched), !exact(k, Self.touched) { newer = false } else if exact(k, ["ichida", "davomida", "mobaynida", "yangi"]) { newer = true } else if !exact(k, Self.past.union(Self.more).union(Self.touched)) { break }
                k += 1
                end = k
            }
            // Half a year reads better in months.
            let (count, unit) = n == 0.5 && span.value == .year ? (6, Span.month) : (n, span.value)
            let days = n * span.value.days, words = take(first..<end)
            if newer { add(.newerThan(days: days), tr(unit.recent(count)), words) } else { add(.olderThan(days: days), tr(unit.untouched(count)), words) }
        }
        if let k = t.indices.first(where: { exact($0, ["bugun", "bugungi", "segodnya", "segodnyashnie", "today"]) }) { add(.newerThan(days: 1), tr("Bugun"), take([k])) }
        if let k = t.indices.first(where: { exact($0, ["kecha", "kechagi", "vchera", "vcherashnie", "vcherashniy", "yesterday"]) }) { add(.newerThan(days: 2), tr(Span.day.recent(2)), take([k])) }

        // "eng katta 10 ta"
        for k in t.indices where exact(k, ["eng", "samie", "samiy", "samix", "samoe", "samaya", "samuyu", "top"]) && t[k].text != "topib" {
            let next = k + 1
            let found: Order? = exact(next, Self.more.union(["bolshoe", "bolshoy", "bolshaya", "bolshuyu"])) ? .largest : exact(next, Self.less) ? .smallest : exact(next, Self.old) ? .oldest : exact(next, Self.new.union(["oxirgi", "songgi", "posledniy", "poslednie", "poslednyaya", "svejiy", "svejie"])) ? .newest : nil
            if let found, order == nil {
                order = found
                add(.order(found), tr(Self.label(found)), take([k, next]))
            }
        }
        let best: [(Set<String>, Order)] = [(["largest", "biggest", "heaviest", "krupneyshie"], .largest), (["smallest"], .smallest), (["oldest", "stareyshie"], .oldest), (["newest", "latest"], .newest)]
        if order == nil, let k = t.indices.first(where: { k in best.contains { exact(k, $0.0) } }), let found = best.first(where: { exact(k, $0.0) })?.1 {
            order = found
            add(.order(found), tr(Self.label(found)), take([k]))
        }
        for k in t.indices {
            guard let (n, next) = number(k), n >= 1, n < 1000, t.indices.contains(next) || t[k].number != nil else { continue }
            let range: Range<Int>
            if exact(next, ["ta", "tasi", "dona", "shtuk"]) { range = k..<(next + 1) } else if t[k].number != nil, exact(k - 1, ["top", "birinchi"]) { range = (k - 1)..<(k + 1) } else if order != nil, t[k].number != nil { range = k..<next } else { continue }
            guard limit == nil else { continue }
            limit = Int(n)
            add(.limit(Int(n)), tr("\(Int(n)) ta"), take(range))
        }

        func pair(_ k: Int, _ a: Set<String>, _ b: Set<String>) -> Bool { exact(k, a) && exact(k + 1, b) }
        for k in t.indices where !t[k].used {
            if pair(k, ["loyiha", "project"], ["nusxa", "nusxasi", "copy", "copie"]) || pair(k, ["kopiya", "kopii", "kopiy"], ["proekt", "proekta", "proektov"]) { add(.topic(.worktree), tr("Loyiha nusxasi"), take([k, k + 1])) }
            if pair(k, ["ish"], ["yozuv", "yozuvi"]) || pair(k, ["rabochie", "rabochix"], ["zapisi", "zapisey"]) || pair(k, ["work"], ["record"]) { 
                // "Eski iş yozuvlari" is what the group is called.
                add(.topic(.log), tr("Iş yozuvi"), take(exact(k - 1, Self.old) ? [k - 1, k, k + 1] : [k, k + 1]))
            }
            if exact(k, ["skrinshot", "skrinshoti", "skrinshotov", "skrinshoty", "screenshot", "skrin", "skrini"]) { add(.named(Self.screenshots), tr("Ekran rasmi"), take([k])) }
            if pair(k, ["ekran", "ekranning"], ["rasm", "rasmi", "surat", "surati"]) || pair(k, ["snimki", "snimok", "snimkov"], ["ekrana"]) || pair(k, ["screen"], ["shot"]) {
                add(.named(Self.screenshots), tr("Ekran rasmi"), take([k, k + 1]))
            } else if pair(k, ["ekran"], ["yozuv", "yozuvi"]) || pair(k, ["zapis", "zapisi", "zapisey"], ["ekrana"]) || pair(k, ["screen"], ["recording", "record"]) {
                add(.named(Self.recordings), tr("Ekran yozuvi"), take([k, k + 1]))
            }
        }
        // What and where.
        let isAboutApps = t.indices.contains { exact($0, Self.topics.last!.2) }, meaningful = t.indices.filter { !t[$0].used && !exact($0, Self.filler) }.count
        for k in t.indices where !t[k].used && t[k].number == nil {
            if let (label, _, ext) = Self.formats.first(where: { exact(k, $0.1) }), !isAboutApps, meaningful > 1 || !Self.programs.contains(where: { exact(k, [$0]) }) {
                add(.type(label, ext), label, take([k]))
            } else if let place = [("Documents", "Hujjatlar papkasida" as Phrase, ["hujjat", "document", "dokument", "dokumenti", "dokumentov"] as Set<String>), ("Pictures", "Rasmlar papkasida", ["rasm", "picture", "izobrajeniya", "kartinki"]),
                                   ("Movies", "Videolar papkasida", ["video", "movie", "filmi", "kino"]), ("Music", "Musiqa papkasida", ["musiqa", "music", "muzika"])]
                .first(where: { pair(k, $0.2, Self.folderWords) || pair(k, Self.folderWords, $0.2) }) {
                add(.folder(place.0), tr(place.1), take([k, k + 1]))
            } else if Self.extensions.contains(t[k].text) {
                add(.type(".\(t[k].text)", [t[k].text]), ".\(t[k].text)", take([k]))
            } else if exact(k, ["ish", "rabochiy", "rabochem", "rabochego"]), exact(k + 1, ["stol", "stoli", "stole", "stola"]) {
                add(.folder("Desktop"), tr("Iş stolida"), take([k, k + 1]))
            } else if exact(k, ["desktop"]) {
                add(.folder("Desktop"), tr("Iş stolida"), take([k]))
            } else if isAny(k, ["yuklama", "yuklangan", "yuklab", "downloads", "download", "downloaded", "zagruzki", "zagruzka", "zagruzkax", "zagruzok"]) {
                add(.folder("Downloads"), tr("Yuklab olinganlarda"), take(exact(k + 1, ["olingan", "olgan"]) ? [k, k + 1] : [k]))
            } else if let (topic, label, _) = Self.topics.first(where: { isAny(k, $0.2) }) {
                add(.topic(topic), tr(label), take([k]))
            } else if let (label, _, ext) = Self.types.first(where: { isAny(k, $0.1) }) {
                add(.type(label.text(in: .uz), ext), tr(label), take([k]))
            }
        }
        func has(_ test: (Rule) -> Bool) -> Bool { parts.contains { test($0.rule) } }
        let hasSubject = has { switch $0 { case .topic, .type, .named: true; default: false } }
        for k in t.indices where !t[k].used {
            if exact(k, Self.useless), isAny(k + 1, Self.fileWords), !hasSubject { add(.topic(.junk), tr("Keraksiz fayllar"), take([k, k + 1])) } else if isAny(k, Self.fileWords) {
                let w = take([k])
                if !hasSubject { add(.topic(.file), tr("Fayllar"), w) }
            }
        }

        // Loose adjectives get a sensible number, and the label shows which.
        let onlyWorktrees = has { $0 == .topic(.worktree) }
        let dated = has { if case .olderThan = $0 { true } else if case .newerThan = $0 { true } else { false } }
        let sized = has { if case .size = $0 { true } else { false } }
        for k in t.indices where !t[k].used && t[k].number == nil {
            if isAny(k, Self.untouched) || exact(k, Self.old) || (hasSubject && isAny(k, Self.useless)), !exact(k, Self.touched) {
                let w = take([k])
                if !dated { add(.olderThan(days: onlyWorktrees ? 30 : 180), onlyWorktrees ? tr(Span.month.untouched(1)) : tr(Span.month.untouched(6)), w) }
            } else if isAny(k, Self.useless) { add(.topic(.junk), tr("Keraksiz fayllar"), take([k])) } else if exact(k, Self.new) {
                let w = take([k])
                if !dated { add(.newerThan(days: 30), tr(Span.month.recent(1)), w) }
            } else if exact(k, Self.touched) { _ = take([k]) } else if exact(k, Self.huge.union(["katta", "kattaroq", "ogir", "bolshie", "bolshix", "krupnie", "krupnix", "tyajelie", "big", "large", "heavy"])) {
                // The same line as "Katta fayllar" draws. Nearly every app is above it, so an app has to be bigger to be called big.
                let isHuge = exact(k, Self.huge), isOfApps = has { $0 == .topic(.app) }
                let least = isHuge || isOfApps ? 500_000_000 : LargeFileScanner.minimum
                let w = take([k])
                if !sized { add(.size(least...Int64.max), tr("\(Self.size(least)) dan katta"), w) }
            } else if exact(k, ["kichik", "kichikroq", "yengil", "small", "tiny", "malenkie", "melkie"]) {
                let w = take([k])
                if !sized { add(.size(0...LargeFileScanner.minimum), tr("\(Self.size(LargeFileScanner.minimum)) dan kiçik"), w) }
            } else if isAny(k, Self.safe) { add(.verdict(.safe), tr("Bexatar"), take([k])) } else if exact(k, Self.busy) { add(.verdict(.blocked), tr("Hozir işlatilmoqda"), take([k])) }
        }

        // "What can I delete?", "what is taking up space?"
        let isVague = parts.allSatisfy { if case .verdict = $0.rule { true } else { false } }
        let wished = t.indices.filter { exact($0, Self.removal) }, about = t.indices.filter { exact($0, Self.room) }
        let hasName = t.indices.contains { !t[$0].used && t[$0].number == nil && !exact($0, Self.filler.union(Self.removal).union(Self.room)) }
        if isVague, !hasName {
            if !wished.isEmpty { add(.verdict(.safe), tr("Bexatar"), take(wished)) } else if parts.isEmpty, !about.isEmpty {
                order = .largest
                add(.order(.largest), tr(Self.label(.largest)), take(about))
            }
        }

        // Whatever is left is a name.
        let ordinary = Self.filler.union(Self.removal).union(Self.folderWords)
        func name(_ k: Int) {
            let word = t[k].words[0]
            guard !t.contains(where: { $0.words.contains(word) && $0.used }) else { return }
            let whole = Self.fold(words[word]).trimmingCharacters(in: .punctuationCharacters)
            if !whole.isEmpty { add(.text(whole), "“\(words[word].trimmingCharacters(in: .punctuationCharacters))”", [word]) }
        }
        let left = t.indices.filter { !t[$0].used }
        let (plain, telling) = (left.filter { t[$0].number == nil && (exact($0, ordinary) || t[$0].text.count < 2 || Self.recent.contains(t[$0].text) || Self.past.contains(t[$0].text)) }, left)
        for k in telling where !plain.contains(k) { name(k) }
        // A file may well be called "Clean" or "Find": such a word counts when the sentence says nothing else.
        if parts.isEmpty { for k in plain where t[k].text.count >= 4 && isName(t[k].text) { name(k) } }
    }

    public static func label(_ order: Order) -> Phrase {
        switch order {
        case .largest: "Kattasidan boşlab"
        case .smallest: "Kiçigidan boşlab"
        case .oldest: "Eskisidan boşlab"
        case .newest: "Yangisidan boşlab"
        }
    }
    /// Any number may be typed, also one no disk will ever hold.
    private static func bytes(_ n: Double) -> Int64 { Int64(min(n, 1e18)) }
    private static func size(_ bytes: Int64) -> String {
        let language = Language.current, names = language.sizeUnits
        let units = [(1e12, names[4]), (1e9, names[3]), (1e6, names[2]), (1e3, names[1])]
        let (scale, name) = units.first { Double(bytes) >= $0.0 } ?? (1, names[0])
        return "\((Double(bytes) / scale).formatted(.number.precision(.fractionLength(0...1)).locale(language.locale))) \(name)"
    }

    private static let refusals: Set<String> = ["ne", "not", "never", "havent", "hasnt", "wasnt", "werent", "didnt", "dont", "isnt", "arent", "no"]
    private static let uses = ["otkriv", "otkri", "ispolz", "polzov", "polzu", "trog", "zapusk", "zapush", "open", "use", "using", "touch", "launch", "access"]
    private static let needs = ["nujn", "nujen", "need", "want"]

    /// Russian and English say "not used" in two words, and half a year in one or three. After this each is as in Uzbek.
    private static func joined(_ t: [Token]) -> [Token] {
        var out: [Token] = [], i = 0
        while i < t.count {
            if t[i].text == "kerak", i + 1 < t.count, ["emas", "bolmagan", "bolmay", "bolmaydigan"].contains(t[i + 1].text) {
                out.append(Token(text: "keraksiz", words: t[i].words + t[i + 1].words))
                i += 2
                continue
            } else if refusals.contains(t[i].text) {
                // "have not I ever opened": a little may stand between.
                if let j = ((i + 1)..<min(i + 4, t.count)).first(where: { j in (uses + needs).contains { t[j].text.hasPrefix($0) } }) {
                    let needed = needs.contains { t[j].text.hasPrefix($0) }
                    out.append(Token(text: needed ? "useless" : "unused", words: t[i...j].flatMap(\.words)))
                    i = j + 1
                    continue
                }
            } else if ["polgoda", "polugoda", "polugodiya"].contains(t[i].text) {
                out += [Token(text: "yarim", words: t[i].words), Token(text: "yil", words: t[i].words)]
                i += 1
                continue
            } else if t[i].text == "a", out.last?.text == "half" {
                i += 1
                continue
            }
            out.append(t[i])
            i += 1
        }
        return out
    }

    /// "1gbdan" gives 1 and "gbdan"; "1,5" stays one number.
    private static func tokens(_ words: [Substring]) -> [Token] {
        var out: [Token] = []
        for (w, word) in words.enumerated() {
            let c = Array(fold(word))
            var i = 0
            while i < c.count {
                if c[i].isNumber {
                    var j = i, digits = ""
                    while j < c.count, c[j].isNumber || ((c[j] == "." || c[j] == ",") && j + 1 < c.count && c[j + 1].isNumber) { digits.append(c[j] == "," ? "." : c[j]); j += 1 }
                    out.append(Token(text: digits, number: Double(digits), words: [w]))
                    i = j
                } else if c[i].isLetter {
                    var j = i
                    while j < c.count, c[j].isLetter { j += 1 }
                    out.append(Token(text: String(c[i..<j]), words: [w]))
                    i = j
                } else {
                    if "<>+-".contains(c[i]) { out.append(Token(text: String(c[i]), words: [w])) }
                    i += 1
                }
            }
        }
        return out
    }
}

/// Everything the scans found, prepared once so that each keystroke is quick.
public struct SearchIndex: Sendable {
    public struct Hit: Sendable, Identifiable, Equatable {
        public var id: String { item.id }
        public let item: CleanItem
        /// Set for applications, whose leftovers go with them.
        public let app: InstalledApp?
        public var size: Int64 { app?.total ?? item.size }
    }
    private struct Entry: Sendable { let hit: Hit; let name: String; let rest: String; let words: [String]; let path: String }
    private var entries: [Entry] = []
    private var names = ""

    public init(items: [CleanItem] = [], apps: [InstalledApp] = [], home: URL = URL(filePath: "/")) {
        var seen: Set<String> = []
        func add(_ item: CleanItem, app: InstalledApp? = nil) {
            guard seen.insert(item.id).inserted else { return }
            var path = item.url.path
            if path.hasPrefix(home.path) { path = String(path.dropFirst(home.path.count)) }
            let name = SmartQuery.fold(item.name)
            // Remarks are found by their words in any language of the interface.
            func remarks(_ p: Phrase) -> String { Set(Language.allCases.map { SmartQuery.fold(p.text(in: $0)) }).joined(separator: "\n") }
            let rest = [SmartQuery.fold(path), remarks(item.note), remarks(item.group), app.map { $0.bundleID.lowercased() } ?? ""].joined(separator: "\n")
            func split(_ s: String) -> [String] { s.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 } }
            // Misspelt words are looked for in names and folders only, not in the app's own remarks.
            let place = SmartQuery.fold(path)
            entries.append(Entry(hit: Hit(item: item, app: app), name: name, rest: rest, words: Array(Set(split(name) + split(place))), path: path))
        }
        items.forEach { add($0) }
        for a in apps {
            add(a.app, app: a)
            a.leftovers.forEach { add($0) }
        }
        names = entries.map(\.name).joined(separator: "\n")
    }

    /// The same index with a few more files, for one answer.
    public func adding(_ items: [CleanItem], home: URL) -> SearchIndex {
        guard !items.isEmpty else { return self }
        let known = Set(entries.map(\.hit.id))
        var out = self
        out.entries += SearchIndex(items: items.filter { !known.contains($0.id) }, home: home).entries
        return out
    }

    public func query(_ sentence: String) -> SmartQuery { SmartQuery(sentence) { names.contains($0) } }

    public func search(_ q: SmartQuery, now: Date = .now) -> [Hit] {
        guard !q.isEmpty else { return [] }
        var topics: [SmartQuery.Topic] = [], kinds: [Set<String>] = [], checks: [SmartQuery.Rule] = [], texts: [[String]] = []
        for p in q.parts {
            switch p.rule {
            case .topic(let t): topics.append(t)
            case .type(_, let e): kinds.append(e)
            // The word as typed first, then without its ending.
            case .text(let w): texts.append(SmartQuery.spellings(w))
            case .order, .limit: break
            default: checks.append(p.rule)
            }
        }
        // "word hujjatlar": the narrower kind counts.
        let all = kinds
        kinds.removeAll { wide in all.contains { $0.count < wide.count && !$0.isDisjoint(with: wide) } }
        let types = kinds.reduce(into: Set<String>()) { $0.formUnion($1) }
        texts.removeAll { ignores($0, in: q) }
        // "ilovalar keshi" means the caches, not the apps too.
        if topics.contains(where: { [.cache, .log, .leftover].contains($0) }) { topics.removeAll { $0 == .app || $0 == .file } }

        var found: [(hit: Hit, score: Int, guessed: Bool)] = []
        for e in entries {
            let item = e.hit.item
            if topics.isEmpty && types.isEmpty {
                // On its own a leftover is noise: its app is already listed.
                if case .leftover = item.kind, texts.isEmpty { continue }
            } else {
                let byType = !types.isEmpty && types.contains(item.url.pathExtension.lowercased())
                guard byType || topics.contains(where: { Self.fits(item, $0) }) else { continue }
            }
            guard checks.allSatisfy({ Self.passes(e.hit, path: e.path, $0, now: now) }) else { continue }
            var score = 0, all = true, guessed = false
            for forms in texts {
                guard let s = Self.score(forms, e) else { all = false; break }
                score += s
                guessed = guessed || s <= Self.guess + 5
            }
            if all { found.append((e.hit, score, guessed)) }
        }
        // A misspelling is assumed only when nothing carries the word as written.
        if found.contains(where: { !$0.guessed }) { found.removeAll(where: \.guessed) }
        // Without other signs a leftover of a matching app only repeats it.
        if topics.isEmpty {
            let apps = Set(found.compactMap { $0.hit.app?.bundleID })
            found.removeAll { if case .leftover(let id) = $0.hit.item.kind { apps.contains(id) } else { false } }
        }
        // The app's row already carries these files.
        let carried = Set(found.flatMap { $0.hit.app?.leftovers.map(\.id) ?? [] })
        if !carried.isEmpty { found.removeAll { carried.contains($0.hit.id) } }
        let far = Date.distantFuture
        found.sort { a, b in
            switch q.order {
            case .smallest: return a.hit.size < b.hit.size
            case .oldest: return (a.hit.item.lastUsed ?? far) < (b.hit.item.lastUsed ?? far)
            case .newest: return (a.hit.item.lastUsed ?? .distantPast) > (b.hit.item.lastUsed ?? .distantPast)
            case .largest: return a.hit.size > b.hit.size
            case nil: return a.score == b.score ? a.hit.size > b.hit.size : a.score > b.score
            }
        }
        let hits = found.map(\.hit)
        return q.limit.map { Array(hits.prefix($0)) } ?? hits
    }

    // MARK: When little is found

    /// A word no name carries is passed over when the rest of the sentence still says something.
    private func ignores(_ forms: [String], in q: SmartQuery) -> Bool {
        guard q.parts.count > 1 else { return false }
        let others = q.parts.contains { p in
            if case .text(let w) = p.rule { return SmartQuery.spellings(w) != forms && isKnown(SmartQuery.spellings(w)) }
            if case .limit = p.rule { return false }
            return true
        }
        return others && !isKnown(forms)
    }
    private func isKnown(_ forms: [String]) -> Bool { entries.contains { Self.score(forms, $0) != nil } }
    public func ignored(_ q: SmartQuery) -> [SmartQuery.Part] {
        q.parts.filter { if case .text(let w) = $0.rule { ignores(SmartQuery.spellings(w), in: q) } else { false } }
    }

    /// For an empty answer: which piece of the sentence stands in the way, and how much there is without it.
    public func obstacles(_ q: SmartQuery) -> [(part: SmartQuery.Part, count: Int)] {
        guard q.parts.count > 1 else { return [] }
        return q.parts.compactMap { part in
            if case .order = part.rule { return nil }
            if case .limit = part.rule { return nil }
            let n = search(q.without(part)).count
            return n > 0 ? (part, n) : nil
        }.sorted { $0.count < $1.count }
    }

    /// Names a little further from what was typed than a misspelling.
    public func nearest(_ q: SmartQuery, limit: Int = 3) -> [String] {
        let words = q.parts.compactMap { if case .text(let w) = $0.rule, w.count >= 4 { w } else { nil } }
        guard let word = words.max(by: { $0.count < $1.count }) else { return [] }
        var best: [(String, Int)] = []
        for e in entries {
            let d = e.words.compactMap { w in SmartQuery.distance(word, w.prefix(word.count), limit: max(2, word.count / 3)) }.min()
            if let d, !best.contains(where: { $0.0 == e.hit.item.name }) { best.append((e.hit.item.name, d)) }
        }
        return best.sorted { $0.1 < $1.1 }.prefix(limit).map(\.0)
    }

    private static func fits(_ item: CleanItem, _ topic: SmartQuery.Topic) -> Bool {
        let folder = item.url.deletingLastPathComponent().lastPathComponent
        switch (topic, item.kind) {
        case (.worktree, .worktree), (.app, .application), (.leftover, .leftover), (.file, .largeFile): return true
        case (.cache, .buildCache), (.junk, .buildCache), (.junk, .junk): return true
        case (.junk, .developer), (.junk, .simulator), (.junk, .tool), (.cache, .developer), (.cache, .tool(.dockerBuildCache)): return true
        case (.junk, .agent), (.junk, .pieces): return true
        case (.cache, .agent), (.cache, .pieces): return item.group == AgentScanner.caches
        case (.log, .pieces): return item.group == AgentScanner.helpers
        case (.cache, .junk): return item.group != JunkScanner.logs
        case (.log, .junk): return item.group == JunkScanner.logs
        case (.cache, .leftover): return folder == "Caches"
        case (.log, .leftover): return folder == "Logs"
        default: return false
        }
    }

    private static func passes(_ hit: Hit, path: String, _ rule: SmartQuery.Rule, now: Date) -> Bool {
        switch rule {
        case .size(let r): return r.contains(hit.size)
        case .olderThan(let d): return hit.item.lastUsed.map { now.timeIntervalSince($0) >= d * 86_400 } ?? false
        case .newerThan(let d): return hit.item.lastUsed.map { now.timeIntervalSince($0) < d * 86_400 } ?? false
        case .folder(let f): return path.hasPrefix("/\(f)/")
        case .verdict(let v): return hit.item.verdict == v
        case .named(let any):
            let name = SmartQuery.fold(hit.item.name)
            return any.contains(where: name.contains)
        case .topic, .type, .text, .order, .limit: return true
        }
    }

    private static let guess = 20
    private static func score(_ forms: [String], _ e: Entry) -> Int? {
        for (n, f) in forms.enumerated() {
            if e.name.hasPrefix(f) { return 120 - n }
            if let at = e.name.range(of: f) { return (e.name[e.name.index(before: at.lowerBound)].isLetter ? 100 : 110) - n }
        }
        for (n, f) in forms.enumerated() where e.rest.contains(f) { return 60 - n }
        for s in SmartQuery.synonyms(forms[0]) where e.words.contains(where: { $0.hasPrefix(s) }) { return guess + 5 }
        let word = forms[0], slack = SmartQuery.slack(word.count)
        guard slack > 0 else { return nil }
        for w in e.words where w.first == word.first {
            for length in Set([w.count, word.count, word.count + 1]) where length <= w.count {
                if SmartQuery.distance(word, w.prefix(length), limit: slack) != nil { return guess }
            }
        }
        return nil
    }
}
