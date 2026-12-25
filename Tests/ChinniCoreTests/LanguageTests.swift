import Foundation
import Testing
@testable import ChinniCore

@Suite struct LanguageTests {
    /// Every Uzbek text in the code must be in the table, or a Russian window would show an Uzbek line.
    @Test func everythingIsTranslated() throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources").standardizedFileURL
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && !["Translations.swift", "Language.swift", "DebugTools.swift", "PlateShader.swift", "AIRules.swift"].contains($0.lastPathComponent) }
        #expect(files.count > 10)
        // Not sentences: letters that are respelt, the name, and the pretend release notes.
        let known: Set<String> = ["Çinni", "Çinni %@", "Çinni %@, macOS %@", "Çinni: %@", "Ö", "Ğ", "ş", "ç", "ö", "ğ", "ʻʼ'’‘`´", "ʼ",
                                  "Disk tölib borayotganini oldindan aytadi", "Katta fayllar röyxati ikki barobar tez oçiladi", "Kiçik xatolar tuzatildi"]
        for file in files {
            let text = Array(try String(contentsOf: file, encoding: .utf8))
            for (key, before) in Self.literals(text) where !key.isEmpty && !known.contains(key) {
                let isText = key.contains { "ÖöĞğŞşÇçʼ".contains($0) } || ["tr(", "model.say(", "note: ", "group: ", ".notice = "].contains { before.hasSuffix($0) }
                if isText { #expect(Translations.table[key] != nil, "\(file.lastPathComponent): \(key)") }
            }
        }
    }

    /// Each value of the Uzbek text appears in both translations, and plural forms come in the right number.
    @Test func translationsKeepTheirValues() {
        for (key, words) in Translations.table {
            let count = key.components(separatedBy: "%@").count - 1
            #expect(words.count == 2)
            for (language, text) in words {
                for n in 1...9 { #expect(text.contains("%\(n)") == (n <= count), "\(key) → \(text)") }
                #expect(!text.contains("%@") && text.components(separatedBy: "\n").count == key.components(separatedBy: "\n").count, "\(key) → \(text)")
                for form in text.matches(of: /\{([1-9]):([^}]*)\}/) {
                    #expect(form.2.split(separator: "|", omittingEmptySubsequences: false).count == (language == .ru ? 3 : 2), "\(key) → \(text)")
                    #expect(Int(form.1)! <= count)
                }
            }
        }
    }

    @Test func plurals() {
        func say(_ n: Int, _ l: Language) -> String { ("\(n) ta fayl, özingiz tanlaysiz" as Phrase).text(in: l) }
        #expect([1, 2, 5, 11, 12, 21, 24, 111].map { say($0, .ru).prefix { $0 != "," } } ==
                ["1 файл", "2 файла", "5 файлов", "11 файлов", "12 файлов", "21 файл", "24 файла", "111 файлов"])
        #expect([1, 2, 21].map { say($0, .en).prefix { $0 != "," } } == ["1 file", "2 files", "21 files"])
        #expect(say(3, .uz) == "3 ta fayl, özingiz tanlaysiz")
        #expect(("\(1.5) oydan beri tegilmagan" as Phrase).text(in: .ru) == "Не трогали 1,5 месяца")
    }

    @Test func namesAreNeverTranslated() {
        #expect(Phrase.plain("Ilovalar").text(in: .ru) == "Ilovalar")
        #expect(("Ilovalar" as Phrase).text(in: .ru) == "Приложения")
        #expect(("Tekşiruvdan keyin özgargan: \("Jurnal" as Phrase)" as Phrase).text(in: .en) == "Changed since the scan: Log")
    }

    @Test func followsTheMac() {
        #expect(Language.matching(["ru-UZ", "uz-UZ"]) == .ru)
        #expect(Language.matching(["kk-KZ", "uz_Cyrl"]) == .uz)
        #expect(Language.matching(["de-DE"]) == .en)
        #expect(Language.matching([]) == .en)
    }

    /// Text inside quotes with `%@` for each value, and what stands before it. Values may hold literals of their own.
    private static func literals(_ s: [Character]) -> [(String, String)] {
        var out: [(String, String)] = []
        func string(_ start: Int) -> Int {
            var i = start + 1, key = ""
            while i < s.count, s[i] != "\"" {
                if s[i] == "\\", s[i + 1] == "(" {
                    var depth = 1
                    i += 2
                    while depth > 0 {
                        if s[i] == "\"" { i = string(i); continue }
                        depth += s[i] == "(" ? 1 : s[i] == ")" ? -1 : 0
                        i += 1
                    }
                    key += "%@"
                } else if s[i] == "\\" {
                    key += s[i + 1] == "n" ? "\n" : String(s[i + 1])
                    i += 2
                } else {
                    key.append(s[i])
                    i += 1
                }
            }
            out.append((key, String(s[max(0, start - 12)..<start])))
            return i + 1
        }
        var i = 0
        while i < s.count {
            if s[i] == "/", i + 1 < s.count, s[i + 1] == "/" {
                while i < s.count, s[i] != "\n" { i += 1 }
            } else if s[i] == "\"" { i = string(i) } else { i += 1 }
        }
        return out
    }
}
