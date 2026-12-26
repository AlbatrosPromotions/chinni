import CoreServices
import Foundation

/// Documents, photos and other files too small for "Katta fayllar". The Mac's own Spotlight index already knows them,
/// so nothing is walked and nothing leaves the Mac. Only names, sizes and dates are asked for, never contents.
public struct EverydayFiles: Sendable {
    let workspace: Workspace
    public init(_ workspace: Workspace) { self.workspace = workspace }

    /// More than anyone scrolls through; the sentence can always be made narrower.
    private static let most = 1_000

    /// Spotlight may take a second or two, so it gets a thread of its own.
    public func search(_ q: SmartQuery) async -> [CleanItem] {
        await withCheckedContinuation { done in
            Thread.detachNewThread { done.resume(returning: find(q)) }
        }
    }

    func find(_ q: SmartQuery) -> [CleanItem] {
        guard Self.concernsFiles(q) else { return [] }
        // As typed, because the endings and soft signs of Cyrillic are lost in the common spelling.
        let words = q.parts.compactMap { p in if case .text(let w) = p.rule { p.words.first.map { String(q.words[$0]) } ?? w } else { nil } }
        // A pretend Mac is not in the index.
        if workspace.trashOverride != nil { return items(walk(), q) }
        // One word is enough: the search itself checks the rest, and may pass over a word nobody uses.
        var found = items(ask(words.flatMap { Self.patterns($0) }, q), q)
        guard found.isEmpty, !words.isEmpty else { return found }
        // The same thing in another language.
        let others = words.map(SmartQuery.fold).flatMap(SmartQuery.synonyms)
        if !others.isEmpty { found = items(ask(others.flatMap { Self.patterns($0) }, q), q) }
        guard found.isEmpty, let word = words.map(SmartQuery.fold).max(by: { $0.count < $1.count }), word.count >= 5 else { return found }
        // Perhaps misspelt: of all that begins alike, the names a few letters away.
        let near = ask(Self.patterns(String(word.prefix(3))).map { String($0.dropFirst()) }, q) { name in
            SmartQuery.fold(name).split { !$0.isLetter && !$0.isNumber }.contains { SmartQuery.distance(word, $0.prefix(word.count), limit: max(2, word.count / 3)) != nil }
        }
        return items(near, q)
    }

    // MARK: The question

    /// Caches, worktrees and apps have their own lists.
    private static func concernsFiles(_ q: SmartQuery) -> Bool {
        guard !q.isEmpty else { return false }
        return !q.parts.contains {
            if case .topic(let t) = $0.rule { return t != .file }
            if case .verdict = $0.rule { return true }
            return false
        }
    }

    private static func clause(_ patterns: [String]) -> String { "(" + patterns.map { "kMDItemFSName == \"\($0)\"cd" }.joined(separator: " || ") + ")" }

    private static let marks = ["'", "ʻ", "ʼ", "’", "‘"]

    /// Name patterns in both alphabets for every spelling of a word. Spotlight takes ş for s and ö for o by itself.
    static func patterns(_ typed: String) -> [String] {
        let w = fold(typed)
        // The shortest form is part of all the longer ones.
        let stem = SmartQuery.forms(w, shortest: w.count > 6 ? 4 : 3).min { $0.count < $1.count } ?? w
        var out: [String] = []
        func add(_ s: String) { if !s.isEmpty, !out.contains("*\(s)*") { out.append("*\(s)*") } }
        let raw = typed.lowercased().filter { $0.isLetter || $0.isNumber }
        if raw.contains(where: { ("а"..."ӿ").contains($0) }) { add(String(raw.dropLast(raw.count > 6 ? 2 : raw.count > 4 ? 1 : 0))) }
        for s in [stem] + SmartQuery.spellings(w).filter({ !$0.contains(stem) }) {
            for s in [s, s.replacingOccurrences(of: "sh", with: "s").replacingOccurrences(of: "ch", with: "c")] {
                add(s)
                // toy, to'y, toʻy
                let places = s.indices.filter { (s[$0] == "o" || s[$0] == "g") && s.index(after: $0) < s.endIndex }
                for mark in marks {
                    for place in places { add(s[...place] + mark + s[s.index(after: place)...]) }
                    if places.count > 1 { add(s.map { $0 == "o" || $0 == "g" ? "\($0)\(mark)" : "\($0)" }.joined()) }
                }
            }
            add(cyrillic(s, h: "ҳ", q: "қ", o: "о", g: "г"))
            add(cyrillic(s, h: "х", q: "к", o: "ў", g: "ғ"))
        }
        return out
    }
    private static func fold(_ s: String) -> String { SmartQuery.fold(s).filter { $0.isLetter || $0.isNumber || ". _-".contains($0) } }

    private static func cyrillic(_ s: String, h: String, q: String, o: String, g: String) -> String {
        var s = s
        for (a, b) in [("ya", "я"), ("yu", "ю"), ("yo", "ё"), ("sh", "ш"), ("ch", "ч"), ("ts", "ц")] { s = s.replacingOccurrences(of: a, with: b) }
        let one: [Character: String] = ["a": "а", "b": "б", "v": "в", "g": g, "d": "д", "e": "е", "j": "ж", "z": "з", "i": "и", "y": "й", "k": "к", "l": "л", "m": "м", "n": "н", "o": o,
                                        "p": "п", "r": "р", "s": "с", "t": "т", "u": "у", "f": "ф", "x": "х", "h": h, "q": q, "c": "с", "w": "в"]
        return s.map { one[$0] ?? String($0) }.joined()
    }

    private func ask(_ names: [String], _ q: SmartQuery, where fits: ((String) -> Bool)? = nil) -> [String] {
        var all: [String] = [], isNarrow = !names.isEmpty, folder = workspace.home
        for p in q.parts {
            switch p.rule {
            case .type(_, let e):
                all.append("(" + e.sorted().map { "kMDItemFSName == \"*.\($0)\"c" }.joined(separator: " || ") + ")")
                isNarrow = true
            case .named(let any):
                all.append(Self.clause(any.map { "*\($0)*" } + ["*снимок экрана*", "*запись экрана*", "*скриншот*"].filter { SmartQuery.fold($0).contains(any[2]) || SmartQuery.fold($0).contains(any[1]) }))
                isNarrow = true
            // Spotlight counts bytes, the list counts blocks on the disk.
            case .size(let r):
                all.append("kMDItemFSSize >= \(r.lowerBound / 2)")
                if r.upperBound < Int64.max / 4 { all.append("kMDItemFSSize <= \(r.upperBound * 2)") }
            case .olderThan(let d): all.append("kMDItemFSContentChangeDate <= $time.now(-\(Int(d * 86_400)))")
            case .newerThan(let d): all.append("(kMDItemFSContentChangeDate >= $time.now(-\(Int(d * 86_400))) || kMDItemLastUsedDate >= $time.now(-\(Int(d * 86_400))))")
            case .folder(let name): folder = workspace.home.appending(path: name)
            default: break
            }
        }
        if !names.isEmpty { all.append(Self.clause(names)) }
        // "Files older than a year" would name half the disk; the small ones free nothing.
        if !isNarrow, !q.parts.contains(where: { if case .size = $0.rule { true } else if case .newerThan = $0.rule { true } else { false } }) {
            let onlyLargest = q.order == .largest && q.parts.allSatisfy { if case .folder = $0.rule { false } else { true } }
            all.append("kMDItemFSSize >= \(onlyLargest ? 50_000_000 : 5_000_000)")
        }
        all.append("kMDItemContentType != \"public.folder\"")
        guard let query = MDQueryCreate(nil, all.joined(separator: " && ") as CFString, fits == nil ? nil : [kMDItemFSName] as CFArray, nil) else { return [] }
        MDQuerySetSearchScope(query, [folder.path] as CFArray, 0)
        MDQuerySetMaxCount(query, 15_000)
        guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        return (0..<MDQueryGetResultCount(query)).compactMap { i in
            if let fits {
                guard let raw = MDQueryGetAttributeValueOfResultAtIndex(query, kMDItemFSName, i), fits(Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String) else { return nil }
            }
            return MDQueryGetResultAtIndex(query, i).flatMap { MDItemCopyAttribute(Unmanaged<MDItem>.fromOpaque($0).takeUnretainedValue(), kMDItemPath) as? String }
        }
    }

    private func walk() -> [String] {
        var all: [String] = []
        try? TreeWalker.walk(workspace.home) { e in
            if e.isDirectory { return Self.isOrdinary(e.path + "/x", home: workspace.home) ? .go : .skipChildren }
            all.append(e.path)
            return .go
        }
        return all
    }

    // MARK: The answer

    /// Not in Library, not in the freezer, not hidden, not a part of an app, a photo library or a package manager's folder.
    static func isOrdinary(_ path: String, home: URL) -> Bool {
        guard path.hasPrefix(home.path + "/") else { return false }
        let parts = path.dropFirst(home.path.count + 1).split(separator: "/")
        guard parts.first != "Library", !Workspace.freezerNames.contains(String(parts.first ?? "")), !parts.contains(where: { $0.hasPrefix(".") || $0 == "node_modules" || $0 == "Pods" }) else { return false }
        return !parts.dropLast().contains { $0.contains(".") && closed.contains(($0 as NSString).pathExtension.lowercased()) }
    }
    static let closed: Set<String> = ["app", "bundle", "framework", "photoslibrary", "photolibrary", "musiclibrary", "tvlibrary", "imovielibrary", "fcpbundle", "xcodeproj", "xcworkspace", "xcassets", "utm", "pvm", "vmwarevm",
                                              "sparsebundle", "logicx", "band", "pages", "numbers", "key", "rtfd", "docset", "xcarchive", "playground", "appiconset", "imageset", "lproj"]

    private static let code: Set<String> = ["js", "ts", "jsx", "tsx", "mjs", "cjs", "vue", "css", "scss", "php", "swift", "py", "java", "kt", "dart", "go", "rs", "c", "h", "m", "mm", "cpp", "cs", "rb", "json", "map", "lock", "yml", "yaml", "xml", "sh", "html", "class", "o", "pyc", "stub", ""]

    private func items(_ paths: [String], _ q: SmartQuery) -> [CleanItem] {
        let named = q.parts.contains { if case .text = $0.rule { true } else { false } }
        var out: [CleanItem] = [], projects: [String: Bool] = [:]
        /// Inside a git repository a picture or a document belongs to the code.
        func isInProject(_ folder: String) -> Bool {
            if let known = projects[folder] { return known }
            let is_ = folder.count > workspace.home.path.count
                && (access(folder + "/.git", F_OK) == 0 || isInProject((folder as NSString).deletingLastPathComponent))
            projects[folder] = is_
            return is_
        }
        for path in paths {
            var st = stat()
            // Files that live only in iCloud take no space here, and removing them would remove them everywhere.
            guard Self.isOrdinary(path, home: workspace.home) else { continue }
            let url = URL(filePath: path), folder = url.deletingLastPathComponent()
            if !named || Self.code.contains(url.pathExtension.lowercased()), isInProject(folder.path) { continue }
            guard lstat(path, &st) == 0, st.st_flags & UInt32(SF_DATALESS) == 0 else { continue }
            let kind = st.st_mode & S_IFMT
            guard kind == S_IFREG || (kind == S_IFDIR && LargeFileScanner.isBundle(url)) else { continue }
            let used = LastUse.date(path, modified: Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec)), accessed: Date(timeIntervalSince1970: Double(st.st_atimespec.tv_sec)))
            let size = kind == S_IFREG ? Int64(st.st_blocks) * 512 : (try? TreeWalker.measure(url).size) ?? 0
            out.append(CleanItem(url: url, kind: .largeFile, name: url.lastPathComponent, group: "Fayllar",
                                 note: .plain(folder.path.replacingOccurrences(of: workspace.home.path, with: "~")), size: size, lastUsed: used, verdict: .review))
        }
        // Only what really answers counts towards the limit, or a wide question would push the right file out.
        guard out.count > Self.most else { return out }
        let index = SearchIndex(items: out, home: workspace.home)
        return index.search(q).prefix(Self.most).map(\.item)
    }
}

/// When a person last had to do with a file. The disk's own "last read" is no guide: backups, indexing and other tools read files too.
enum LastUse {
    static func date(_ path: String, modified: Date, accessed: Date) -> Date {
        guard let item = MDItemCreate(nil, path as CFString) else { return max(modified, accessed) }
        let known = [kMDItemLastUsedDate!, kMDItemDateAdded!].compactMap { MDItemCopyAttribute(item, $0) as? Date }
        return known.isEmpty ? max(modified, accessed) : max(modified, known.max()!)
    }
    /// Only what the person opened, as Finder tells it.
    static func opened(_ url: URL) -> Date? { MDItemCreate(nil, url.path as CFString).flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date } }
}
