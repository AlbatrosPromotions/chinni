import CoreServices
import Foundation

/// What a program says about itself.
enum ProgramReader {
    static func read(_ url: URL, packages: Packages) -> OriginFacts.Program {
        let info = plist(url.appending(path: "Contents/Info.plist")) ?? [:]
        let id = (info["CFBundleIdentifier"] as? String ?? "path:" + url.path).lowercased()
        var p = OriginFacts.Program(id: id, name: url.deletingPathExtension().lastPathComponent, path: url.path)
        p.ids.insert(id)
        p.names.formUnion(["CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"].compactMap { info[$0] as? String } + [p.name])
        p.names.subtract(["Electron", "applet", "app"])
        func take(_ s: Signature?, isWhole: Bool = false) {
            guard let s else { return }
            if let own = s.id?.lowercased(), own.contains(".") { p.ids.insert(own) }
            p.groups.formUnion(s.groups); p.declared.formUnion(s.places)
            if isWhole { p.team = s.team; p.isSandboxed = s.isSandboxed }
        }
        take(Signature.read(url), isWhole: true)
        p.ids.formUnion((info["SMPrivilegedExecutables"] as? [String: Any] ?? [:]).keys.map { $0.lowercased() })
        // Its parts: helpers, extensions, services, what it starts at login.
        if let walk = FileManager.default.enumerator(at: url.appending(path: "Contents"), includingPropertiesForKeys: nil) {
            var seen = 0, signed = 0
            for case let part as URL in walk {
                seen += 1
                if seen > 60_000 { break }
                switch part.pathExtension {
                case "app", "xpc", "appex", "systemextension", "bundle", "plugin", "framework", "prefPane", "qlgenerator", "mdimporter", "driver":
                    let folder = part.pathExtension == "framework" ? "Resources/Info.plist" : "Contents/Info.plist"
                    if let i = plist(part.appending(path: folder))?["CFBundleIdentifier"] as? String, !i.lowercased().hasPrefix("com.apple.") { p.ids.insert(i.lowercased()) }
                    if ["app", "xpc", "appex", "systemextension"].contains(part.pathExtension) { take(Signature.read(part)) }
                case "plist" where part.deletingLastPathComponent().lastPathComponent.hasPrefix("Launch"):
                    if let label = plist(part)?["Label"] as? String { p.ids.insert(label.lowercased()) }
                default:
                    let folder = part.deletingLastPathComponent().lastPathComponent
                    if signed < 400, ["MacOS", "Helpers", "LaunchServices", "Resources", "bin"].contains(folder), Marks.isProgram(part.path) {
                        signed += 1; take(Signature.read(part))
                        if part.pathExtension.isEmpty { p.runs.insert(part.lastPathComponent) }
                    }
                }
            }
        }
        p.ids = p.ids.filter { !$0.hasPrefix("com.apple.") }
        Kits.read(url, info, into: &p)
        p.packages = packages.owners(of: url.path) ?? []
        if let item = MDItemCreate(nil, url.path as CFString) {
            p.used = MDItemCopyAttribute(item, "kMDItemUsedDates" as CFString) as? [Date] ?? []
            p.added = MDItemCopyAttribute(item, kMDItemDateAdded) as? Date
        }
        return p
    }

    static func plist(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }
}

/// Programs built with the same kit keep their files by the same rule, and the rule's input stands inside the program.
enum Kits {
    static func read(_ url: URL, _ info: [String: Any], into p: inout OriginFacts.Program) {
        let inside = url.appending(path: "Contents/Resources"), support = "Library/Application Support/", caches = "Library/Caches/", logs = "Library/Logs/"
        func text(_ name: String) -> String? { try? String(contentsOf: inside.appending(path: name), encoding: .utf8) }
        func json(_ name: String) -> [String: Any]? { (try? Data(contentsOf: inside.appending(path: name))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
        func declare(_ folder: String, _ name: String?) { if let name, name.count > 1, !name.hasPrefix(".") || folder.isEmpty { p.declared.insert(folder + name) } }
        // Electron: the folder is called after "productName" in package.json, or else "name".
        if let package = json("app/package.json") ?? Asar.package(inside.appending(path: "app.asar")) {
            let name = package["productName"] as? String ?? package["name"] as? String
            for f in [support, caches, logs] { declare(f, name) }
            if let name, !name.contains("/") { p.names.insert(name) }
        }
        if let product = json("app/product.json") {
            declare("", product["dataFolderName"] as? String); declare("", product["sharedDataFolderName"] as? String)
            for f in [support, caches] { declare(f, product["nameShort"] as? String) }
        }
        if let line = text("app-update.yml")?.firstMatch(of: /updaterCacheDirName: *"?([^"\n]+)/) { declare(caches, String(line.1).trimmingCharacters(in: .whitespaces)) }
        // The updater most of them share, Squirrel.
        if FileManager.default.fileExists(atPath: url.appending(path: "Contents/Frameworks/Squirrel.framework").path) { p.ids.insert(p.id + ".shipit") }
        // Chromium: said outright, or for Chrome by its product.
        if let folder = info["CrProductDirName"] as? String { for f in [support, caches] { declare(f, folder) } }
        if p.id == "com.google.chrome" { for f in [support, caches] { declare(f, "Google/Chrome") } }
        // JetBrains and Android Studio.
        if let product = json("product-info.json"), let folder = product["dataDirectoryName"] as? String {
            let vendor = product["productVendor"] as? String ?? (p.id.hasPrefix("com.google.") ? "Google" : "JetBrains")
            for f in [support, caches, logs] { declare(f, "\(vendor)/\(folder)") }
        }
        // Mozilla.
        if let ini = text("application.ini") {
            let name = ini.firstMatch(of: /(?m)^Name=(.+)$/).map { String($0.1) }, vendor = ini.firstMatch(of: /(?m)^Vendor=(.+)$/).map { String($0.1) }
            let profile = ini.firstMatch(of: /(?m)^Profile=(.+)$/).map { String($0.1) }
            for f in [support, caches] { declare(f, profile ?? name); if let vendor, let name { declare(f, "\(vendor)/\(name)") } }
        }
        // Games made with Unity.
        if let lines = text("Data/app.info")?.split(separator: "\n"), lines.count >= 2 {
            declare(support, "\(lines[0])/\(lines[1])"); declare(logs, "\(lines[0])/\(lines[1])"); declare("Library/Preferences/", "unity.\(lines[0]).\(lines[1]).plist")
        }
    }
}

/// The archive Electron keeps a program's own files in: a list, then the files one after another.
enum Asar {
    static func package(_ url: URL) -> [String: Any]? {
        guard let f = try? FileHandle(forReadingFrom: url), let head = try? f.read(upToCount: 16), head.count == 16 else { return nil }
        func number(_ at: Int) -> Int { head.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset: at, as: UInt32.self)) } }
        let start = 8 + number(4), length = number(12)
        guard length > 0, length < 60_000_000, let list = try? f.read(upToCount: length), let tree = try? JSONSerialization.jsonObject(with: list) as? [String: Any],
              let file = (tree["files"] as? [String: Any])?["package.json"] as? [String: Any], let size = file["size"] as? Int, size < 1_000_000 else { return nil }
        if file["unpacked"] as? Bool == true { return (try? Data(contentsOf: URL(filePath: url.path + ".unpacked/package.json"))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
        guard let at = (file["offset"] as? String).flatMap(Int.init), (try? f.seek(toOffset: UInt64(start + at))) != nil, let data = try? f.read(upToCount: size) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}

/// Places and names written in a program's own code.
enum SpokenNames {
    /// Names every second program speaks of say nothing, and short ones turn up by chance.
    static func read(_ app: URL, known: Set<String>) -> (Set<String>, Set<String>) {
        var spoken: Set<String> = [], words: Set<String> = [], budget = 1_500_000_000
        guard let walk = FileManager.default.enumerator(at: app.appending(path: "Contents"), includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return ([], []) }
        let lengths = Set(known.map(\.utf8.count)), table = Dictionary(grouping: known.filter { $0.utf8.count > 2 }, by: { hash(Array($0.utf8)[...]) })
        for case let file as URL in walk {
            guard budget > 0, let v = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), v.isRegularFile == true, let size = v.fileSize, size > 16_384,
                  ["", "dylib", "node", "so"].contains(file.pathExtension), Marks.isProgram(file.path), let data = try? Data(contentsOf: file, options: .alwaysMapped) else { continue }
            data.withUnsafeBytes { all in
                for part in MachText.parts(all) {
                    budget -= part.count
                    scan(UnsafeRawBufferPointer(rebasing: all[part]))
                }
            }
        }
        func scan(_ b: UnsafeRawBufferPointer) {
            var start = 0, n = 0
            while n < b.count {
                if b[n] == 0 { word(b, start, n); start = n + 1 }
                n += 1
            }
            word(b, start, n)
        }
        func word(_ b: UnsafeRawBufferPointer, _ from: Int, _ to: Int) {
            let count = to - from
            guard count > 2 else { return }
            if count <= 100, lengths.contains(count) {
                let bytes = b[from..<to]
                if let same = table[hash(bytes)] { for s in same where s.utf8.elementsEqual(bytes) { words.insert(s) } }
            }
            guard count > 9 else { return }
            // "…/Application Support/Name/…", also in the middle of a run of words as Go and Rust lay them out.
            for lead in leads {
                var at = from
                while at < to, let hit = memmem(b.baseAddress! + at, to - at, lead.0, lead.0.count) {
                    var end = UnsafeRawPointer(hit) - b.baseAddress! + lead.0.count
                    let first = end
                    while end < to, end - first < 100, b[end] >= 32, b[end] != 34, b[end] != 0, b[end] != 58 { end += 1 }
                    at = end + 1
                    guard end > first else { continue }
                    let said = String(decoding: b[first..<end], as: UTF8.self).split(separator: "/")
                    guard let top = said.first.map(String.init) else { continue }
                    if known.contains(top) { spoken.insert(lead.1 + top) } else if top.count > 6, let best = stride(from: top.count - 1, to: 5, by: -1).lazy.map({ String(top.prefix($0)) }).first(where: known.contains) { spoken.insert(lead.1 + best) }
                    if said.count > 1, known.contains(String(said[1])) { spoken.insert(lead.1 + top + "/" + said[1]) }
                }
            }
        }
        return (spoken, words)
    }
    private static let leads: [([UInt8], String)] = ["Application Support/", "Library/Caches/", "Library/Logs/", "Library/Preferences/"].map { (Array($0.utf8), $0.hasPrefix("Library") ? $0 : "Library/" + $0) }
        + [(Array("~/.".utf8), "."), (Array("$HOME/.".utf8), ".")]
    private static func hash<S: Sequence>(_ bytes: S) -> UInt64 where S.Element == UInt8 {
        var h: UInt64 = 14_695_981_039_346_656_037
        for b in bytes { h = (h ^ UInt64(b)) &* 1_099_511_628_211 }
        return h
    }
}

/// The parts of a program that hold its words.
enum MachText {
    static func parts(_ b: UnsafeRawBufferPointer) -> [Range<Int>] {
        guard b.count > 32 else { return [] }
        let magic = b.loadUnaligned(as: UInt32.self)
        if magic == 0xBEBA_FECA {
            // Two programs in one file; the words are the same, so the last, the one for M chips, is enough.
            let n = Int(b.loadUnaligned(fromByteOffset: 4, as: UInt32.self).bigEndian)
            guard n > 0, n < 8 else { return [] }
            let at = 8 + 20 * (n - 1) + 8, start = Int(b.loadUnaligned(fromByteOffset: at, as: UInt32.self).bigEndian), size = Int(b.loadUnaligned(fromByteOffset: at + 4, as: UInt32.self).bigEndian)
            guard start > 0, start + size <= b.count, start + size > start else { return [] }
            return parts(UnsafeRawBufferPointer(rebasing: b[start..<start + size])).map { $0.lowerBound + start..<$0.upperBound + start }
        }
        guard magic == 0xFEED_FACF else { return [] }
        var found: [Range<Int>] = [], at = 32
        for _ in 0..<min(400, Int(b.loadUnaligned(fromByteOffset: 16, as: UInt32.self))) {
            guard at + 72 <= b.count else { break }
            let command = b.loadUnaligned(fromByteOffset: at, as: UInt32.self), size = Int(b.loadUnaligned(fromByteOffset: at + 4, as: UInt32.self))
            guard size >= 8 else { break }
            if command == 0x19 {
                for s in 0..<Int(b.loadUnaligned(fromByteOffset: at + 64, as: UInt32.self)) {
                    let one = at + 72 + 80 * s
                    guard one + 80 <= b.count else { break }
                    let name = String(decoding: b[one..<one + 16].prefix { $0 != 0 }, as: UTF8.self)
                    guard ["__cstring", "__const", "__rodata", "__oslogstring"].contains(name) else { continue }
                    let length = Int(b.loadUnaligned(fromByteOffset: one + 40, as: UInt64.self)), start = Int(b.loadUnaligned(fromByteOffset: one + 48, as: UInt32.self))
                    if start > 0, length > 0, start + length <= b.count { found.append(start..<start + length) }
                }
            }
            at += size
        }
        return found
    }
}
