import Foundation

/// Which file it is, whatever its name: another one that took the same name in the Trash has another mark.
public struct FileMark: Sendable, Equatable, Codable {
    let node: UInt64, born: Int64

    init?(_ url: URL) {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return nil }
        node = UInt64(st.st_ino)
        born = Int64(st.st_birthtimespec.tv_sec) * 1_000_000_000 + Int64(st.st_birthtimespec.tv_nsec)
    }
}

/// What this app has put into the Trash and nobody has erased yet, remembered until the Trash is emptied, even after the app was closed.
public enum TrashLedger {
    private struct Line: Codable {
        struct Move: Codable { let from: String, to: String, mark: FileMark }
        let name: String, size: Int64, simulator: String?, moves: [Move]
    }

    public static func file(in w: Workspace, id: String) -> URL { w.library.appending(path: "Application Support/\(id)/trash.json") }

    /// A frozen project is not kept here: before its folder is erased the frozen copy has to be read through, and that is the freezer's work.
    public static func holds(_ removed: Removed) -> Bool {
        if case .project = removed.item.kind { return false }
        return !removed.moves.isEmpty && removed.moves.allSatisfy { $0.mark != nil }
    }

    /// The same folder may have been cleaned more than once: one line for it, with all that lies in the Trash of it.
    public static func merged(_ removed: [Removed]) -> [Removed] {
        var out: [Removed] = [], place: [String: Int] = [:]
        for r in removed {
            guard let i = place[r.item.id] else { place[r.item.id] = out.count; out.append(r); continue }
            let new = r.moves.filter { !out[i].moves.contains($0) }
            guard !new.isEmpty else { continue }
            var item = out[i].item
            item.size += r.item.size
            out[i] = Removed(item: item, moves: out[i].moves + new)
        }
        return out
    }

    /// What can be erased now, without what has gone from the Trash since.
    public static func load(_ file: URL) -> [Removed] {
        guard let data = try? Data(contentsOf: file), let lines = try? JSONDecoder().decode([Line].self, from: data) else { return [] }
        return merged(lines.map { line in
            let moves = line.moves.map { Removed.Move(from: URL(filePath: $0.from), to: URL(filePath: $0.to), mark: $0.mark) }
            let item = CleanItem(url: moves.first?.from ?? URL(filePath: "/"), kind: line.simulator.map { .simulator(id: $0) } ?? .junk, name: line.name, group: "", size: line.size, verdict: .review)
            return Removed(item: item, moves: moves)
        }.filter { holds($0) && !$0.isGone })
    }

    public static func save(_ removed: [Removed], to file: URL) {
        let lines = removed.filter(holds).map { r in
            Line(name: r.item.name, size: r.item.size, simulator: { if case .simulator(let id) = r.item.kind { id } else { nil } }(),
                 moves: r.moves.compactMap { m in m.mark.map { .init(from: m.from.path, to: m.to.path, mark: $0) } })
        }
        guard !lines.isEmpty else { try? FileManager.default.removeItem(at: file); return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(lines).write(to: file, options: .atomic)
    }
}
