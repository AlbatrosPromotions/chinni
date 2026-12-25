import Foundation
import UniformTypeIdentifiers

/// The kinds a person tells big files apart by.
public enum FileSort: CaseIterable, Sendable {
    case video, picture, sound, archive, image, app, document, other

    public var title: Phrase {
        switch self {
        case .video: "Videolar"
        case .picture: "Suratlar"
        case .sound: "Musiqa va ovoz"
        case .archive: "Arxivlar"
        case .image: "Örnatiş fayllari va disk obrazlari"
        case .app: "Ilovalar va virtual kompyuterlar"
        case .document: "Hujjatlar"
        case .other: "Boşqa fayllar"
        }
    }

    /// By the ending of the name alone: nothing is opened.
    public static func of(_ url: URL) -> FileSort {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "iso", "dmg", "img", "ipsw", "pkg", "mpkg", "sparsebundle", "sparseimage": return .image
        case "app", "pvm", "utm", "vmwarevm", "vmdk", "vdi", "qcow2": return .app
        case "rar", "7z", "xz", "zst", "tar", "tgz": return .archive
        case "mkv", "webm", "ts": return .video
        default: break
        }
        guard let type = UTType(filenameExtension: ext) else { return .other }
        if type.conforms(to: .audiovisualContent) { return type.conforms(to: .audio) ? .sound : .video }
        if type.conforms(to: .image) { return .picture }
        if type.conforms(to: .archive) { return .archive }
        if type.conforms(to: .content) { return .document }
        return .other
    }
}

/// How a list is laid out. What the person chose stays for that section.
public enum ListOrder: String, CaseIterable, Sendable {
    case size, date, name, kind

    /// Caches stay under the worktree they belong to. The scanners give everything by size already.
    public func sorted(_ items: [CleanItem]) -> [CleanItem] {
        guard self == .date || self == .name else { return items }
        let ids = Set(items.map(\.id)), isUnder = { (i: CleanItem) in i.parentID.map(ids.contains) == true }
        let under = Dictionary(grouping: items.filter(isUnder), by: { $0.parentID! })
        return items.filter { !isUnder($0) }.sorted(by: comes).flatMap { [$0] + (under[$0.id] ?? []) }
    }
    public func comes(_ a: CleanItem, _ b: CleanItem) -> Bool {
        switch self {
        case .size, .kind: a.size > b.size
        // Without a date nobody can say that it is old.
        case .date: (a.lastUsed ?? .distantFuture, b.size) < (b.lastUsed ?? .distantFuture, a.size)
        case .name: a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}
