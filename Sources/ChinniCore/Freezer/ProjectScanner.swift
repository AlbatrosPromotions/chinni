import Compression
import Darwin
import Foundation

public struct OldProject: Identifiable, Sendable, Equatable {
    public let url: URL
    public let name: String
    /// The folder it lies in, with "~" for the home folder.
    public let place: String
    public let kind: String?
    /// Room that comes back when it goes.
    public let size: Int64
    /// What the archive will take, guessed from samples.
    public let frozenSize: Int64
    public let lastUsed: Date
    /// Why it cannot be frozen now.
    public let blocked: Phrase?
    public var id: String { url.path }
    public var gain: Int64 { max(0, size - frozenSize) }

    public enum Age: Int, CaseIterable, Sendable {
        case halfYear, months, recent
        public var title: Phrase {
            switch self {
            case .halfYear: "Yarim yildan beri tegilmagan"
            case .months: "Ikki oydan beri tegilmagan"
            case .recent: "Yaqinda işlatilgan"
            }
        }
    }
    public var age: Age {
        let days = -lastUsed.timeIntervalSinceNow / 86_400
        return days >= 180 ? .halfYear : days >= 60 ? .months : .recent
    }
    #if DEBUG
    /// For pictures: a small pretend project as large as a real one.
    package func grown(_ times: Double) -> OldProject {
        OldProject(url: url, name: name, place: place, kind: kind, size: Int64(Double(size) * times), frozenSize: Int64(Double(frozenSize) * times), lastUsed: lastUsed, blocked: blocked)
    }
    #endif
}

/// Finds projects in the home folder and tells how long nobody has worked on them.
public struct ProjectScanner: Sendable {
    static let smallest: Int64 = 5_000_000
    static let inUse: Phrase = "Hozir işlatilmoqda"
    /// A program stands in the folder or keeps one of its files open.
    static func isInUse(_ folder: URL) -> Bool { isInUse(folder, busy: WorktreeScanner.workingDirectories(), open: .now()) }
    private static func isInUse(_ folder: URL, busy: [String], open: OpenFiles) -> Bool {
        let real = SafetyGuard.canonical(folder).path
        return busy.contains { $0 == real || $0.hasPrefix(real + "/") } || open.touch(folder)
    }

    let workspace: Workspace
    public init(_ workspace: Workspace) { self.workspace = workspace }

    /// By what a project is known, in the order of asking: a Unity project also has a solution file, a Flutter one also a Podfile.
    private static let marks: [(file: String, kind: String)] = [
        ("ProjectSettings", "Unity"), ("project.godot", "Godot"), ("pubspec.yaml", "Flutter"), ("Package.swift", "Swift"), (".xcodeproj", "Xcode"), ("Cargo.toml", "Rust"),
        ("go.mod", "Go"), ("composer.json", "PHP"), ("package.json", "JavaScript"), ("pyproject.toml", "Python"), ("requirements.txt", "Python"), ("Gemfile", "Ruby"),
        ("build.gradle", "Gradle"), ("build.gradle.kts", "Gradle"), ("settings.gradle", "Gradle"), ("pom.xml", "Java"), ("CMakeLists.txt", "C++"),
    ]
    /// The Mac's own folders are never a project themselves, whatever lies in them.
    static let ordinary: Set<String> = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public", "Sites", "Applications"]
    private static let closed: Set<String> = ["Library", "node_modules", "vendor", "Pods", "DerivedData", "build", "dist", "target"]
    private static let deepest = 5

    public func scan(progress: @escaping ProgressHandler) async throws -> [OldProject] {
        let meter = ProgressMeter(progress), folders = try find(meter)
        let world = World(workspace, repositories: folders)
        return try await concurrentMap(folders) { folder -> OldProject? in
            meter.note(path: folder.path)
            let r = try read(folder)
            guard r.size >= Self.smallest else { return nil }
            meter.note(path: folder.path, bytes: r.size, items: 1)
            let ratio = Self.ratio(of: r.samples), frozen = Int64(Double(r.whole) * ratio)
            let why = world.obstacle(to: folder) ?? (Double(frozen) > Double(r.size) * Freezer.worth ? "Siqişdan foyda yöq, içi allaqaçon siqilgan" : nil)
            return OldProject(url: folder, name: folder.lastPathComponent, place: folder.deletingLastPathComponent().path.replacingOccurrences(of: workspace.home.path, with: "~"),
                              kind: Self.kind(of: folder), size: r.size, frozenSize: frozen, lastUsed: max(r.newest, Self.lastWork(in: folder, home: workspace.home)), blocked: why)
        }.compactMap { $0 }.sorted { ($1.blocked == nil ? 0 : 1, $0.size) > ($0.blocked == nil ? 0 : 1, $1.size) }
    }

    /// The same questions once more, right before freezing.
    func obstacle(to folder: URL) -> Phrase? { World(workspace, repositories: (try? find(ProgressMeter { _ in })) ?? []).obstacle(to: folder) }

    // MARK: Finding

    private func find(_ meter: ProgressMeter) throws -> [URL] {
        var out: [URL] = []
        var home = stat()
        guard lstat(workspace.home.path, &home) == 0 else { return [] }
        func look(_ folder: URL, _ depth: Int) throws {
            try Task.checkCancellation()
            meter.note(path: folder.path)
            var st = stat()
            guard lstat(folder.path, &st) == 0, st.st_mode & S_IFMT == S_IFDIR, st.st_dev == home.st_dev,
                  let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
            let isOrdinary = depth == 0 && Self.ordinary.contains(folder.lastPathComponent)
            if !isOrdinary, names.contains(".git") {
                // A `.git` file means a worktree or a submodule: it belongs to another project.
                var git = stat()
                if lstat(folder.appending(path: ".git").path, &git) == 0, git.st_mode & S_IFMT == S_IFDIR { out.append(folder) }
                return
            }
            let isMarked = !isOrdinary && names.contains { n in Self.marks.contains { $0.file == n || ($0.file == ".xcodeproj" && n.hasSuffix($0.file)) } }
            let before = out.count
            if depth < Self.deepest {
                for n in names where !n.hasPrefix(".") && !Self.closed.contains(n) && !LargeFileScanner.isOneFile(URL(filePath: n)) { try look(folder.appending(path: n), depth + 1) }
            }
            // A stray package.json above several projects does not make one project of them.
            let inner = out[before...]
            if isMarked, !inner.contains(where: { FileManager.default.fileExists(atPath: $0.appending(path: ".git").path) }) {
                out.removeSubrange(before...)
                out.append(folder)
            }
        }
        for n in (try? FileManager.default.contentsOfDirectory(atPath: workspace.home.path)) ?? []
        where !n.hasPrefix(".") && !Self.closed.contains(n) && n != workspace.freezer.lastPathComponent { try look(workspace.home.appending(path: n), 0) }
        return out.sorted { $0.path < $1.path }
    }

    private static func kind(of folder: URL) -> String? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return marks.first { m in names.contains { $0 == m.file || (m.file == ".xcodeproj" && $0.hasSuffix(m.file)) } }?.kind
    }

    // MARK: Reading

    private struct Reading { var size: Int64 = 0, whole: Int64 = 0, newest = Date.distantPast, samples: [Sample] = [] }
    /// A place in a file, drawn so that every byte of the project is equally likely.
    struct Sample { var path = "", bytes: Int64 = 0, at = 0.0 }

    /// Folders whose files tools write by themselves; they say nothing about when somebody last worked here.
    private static let byTools: Set<String> = closed.union([".git", ".build", ".next", ".nuxt", ".venv", "venv", "__pycache__", ".gradle", ".turbo", ".dart_tool", ".idea", ".vscode", "Temp", "Logs", "obj", "bin", "storage"])

    private func read(_ root: URL) throws -> Reading {
        var out = Reading(), st = stat()
        guard lstat(root.path, &st) == 0 else { return out }
        let capacity = 128 * 1024, buffer = UnsafeMutableRawPointer.allocate(byteCount: capacity, alignment: 16)
        defer { buffer.deallocate() }
        var pending = [(root.path, false)], links = Set<UInt64>(), newest = 0
        var samples = [Sample](repeating: Sample(), count: 96), dice = Dice(state: 7)
        while let (folder, isByTools) = pending.popLast() {
            try Task.checkCancellation()
            _ = BulkMeasure.list(folder, st.st_dev, buffer, capacity) { e in
                let path = folder + "/" + e.name
                if e.type == VDIR.rawValue { return pending.append((path, isByTools || Self.byTools.contains(e.name))) }
                guard e.type == VREG.rawValue else { return }
                if !isByTools, e.name != ".DS_Store" { newest = max(newest, e.modified) }
                let all = e.bytes + e.shared
                out.whole += all
                if e.links == 1 || links.insert(e.inode).inserted { out.size += e.bytes }
                guard all > 0 else { return }
                let chance = Double(all) / Double(out.whole)
                for i in samples.indices where dice.next() < chance { samples[i] = Sample(path: path, bytes: all, at: dice.next()) }
            }
        }
        out.newest = Date(timeIntervalSince1970: Double(newest))
        out.samples = samples.filter { $0.bytes > 0 }
        return out
    }

    /// Always the same numbers, so the same project always shows the same guess.
    private struct Dice {
        var state: UInt64
        mutating func next() -> Double {
            state &+= 0x9e37_79b9_7f4a_7c15
            var z = state
            z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
            z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
    }

    /// How small the samples become, against the room they take on the disk. Small files are pressed together, as they will be in the archive.
    static func ratio(of samples: [Sample]) -> Double {
        let most = 256 * 1024, small = 64 * 1024
        func press(_ d: Data) -> Int {
            var out = Data(count: d.count)
            let n = out.withUnsafeMutableBytes { o in d.withUnsafeBytes { i in
                compression_encode_buffer(o.bindMemory(to: UInt8.self).baseAddress!, d.count, i.bindMemory(to: UInt8.self).baseAddress!, d.count, nil, COMPRESSION_LZFSE)
            } }
            // Zero means that it did not get smaller.
            return n == 0 ? d.count : n
        }
        var sum = 0.0, count = 0.0, together = Data(), shares = 0.0
        for s in samples {
            let fd = open(s.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            var st = stat(), piece = Data(count: most)
            guard fstat(fd, &st) == 0, st.st_flags & UInt32(SF_DATALESS) == 0 else { continue }
            let n = piece.withUnsafeMutableBytes { pread(fd, $0.baseAddress!, most, off_t(s.at * Double(max(0, st.st_size - off_t(most))))) }
            guard n > 0 else { continue }
            count += 1
            let onDisk = Double(s.bytes) * Double(n) / Double(max(st.st_size, 1))
            if n < small { together += piece.prefix(n); shares += Double(n) / onDisk } else { sum += Double(press(piece.prefix(n))) / onDisk }
        }
        if !together.isEmpty { sum += shares * Double(press(together)) / Double(together.count) }
        return count == 0 ? 1 : min(1, sum / count + 0.01)
    }

    /// The last checkout or commit, or the last conversation with Claude in that folder.
    private static func lastWork(in folder: URL, home: URL) -> Date {
        func modified(_ u: URL) -> Date { ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date) ?? .distantPast }
        var dates = ["HEAD", "logs/HEAD"].map { modified(folder.appending(path: ".git/\($0)")) }
        let key = String(folder.path.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        dates += ((try? FileManager.default.contentsOfDirectory(at: home.appending(path: ".claude/projects/\(key)"), includingPropertiesForKeys: nil)) ?? []).map(modified)
        return dates.max() ?? .distantPast
    }

    // MARK: What stands in the way

    /// Everything on this Mac that may need a project, asked once for all of them.
    private struct World {
        var busy: [String], open: OpenFiles, agents: [(name: String, text: String)], leaning: [(repository: String, on: String)]

        init(_ workspace: Workspace, repositories: [URL]) {
            busy = WorktreeScanner.workingDirectories()
            open = .now()
            let folder = workspace.library.appending(path: "LaunchAgents")
            agents = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "plist" }.compactMap { url in
                guard let data = try? Data(contentsOf: url), let list = try? PropertyListSerialization.propertyList(from: data, format: nil) else { return nil }
                return (url.deletingPathExtension().lastPathComponent, String(describing: list))
            }
            // A clone made with `--shared` keeps no history of its own.
            leaning = repositories.flatMap { r in
                ((try? String(contentsOf: r.appending(path: ".git/objects/info/alternates"), encoding: .utf8)) ?? "").split(separator: "\n").map { (r.path, String($0)) }
            }
        }

        func obstacle(to folder: URL) -> Phrase? {
            let real = SafetyGuard.canonical(folder).path, inside = real + "/"
            if ProjectScanner.isInUse(folder, busy: busy, open: open) { return ProjectScanner.inUse }
            if let agent = agents.first(where: { $0.text.contains(inside) || $0.text.contains(folder.path + "/") }) { return "macOS undan özi foydalanadi: \(agent.name)" }
            if let other = leaning.first(where: { $0.on.hasPrefix(inside) && !$0.repository.hasPrefix(inside) && $0.repository != folder.path }) {
                return "Boşqa loyiha uning git tarixiga tayanadi: \((other.repository as NSString).lastPathComponent)"
            }
            let worktrees = folder.appending(path: ".git/worktrees")
            for name in (try? FileManager.default.contentsOfDirectory(atPath: worktrees.path)) ?? [] {
                guard let text = try? String(contentsOf: worktrees.appending(path: "\(name)/gitdir"), encoding: .utf8) else { continue }
                let link = SafetyGuard.canonical(URL(filePath: text.trimmingCharacters(in: .whitespacesAndNewlines))).path
                if !link.hasPrefix(inside), FileManager.default.fileExists(atPath: link) { return "Taşqarida uning nusxasi bor: \(name)" }
            }
            if (try? folder.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true { return "iCloud bilan sinxronlanadi, boşqa qurilmalardan ham yöqolardi" }
            return nil
        }
    }
}
