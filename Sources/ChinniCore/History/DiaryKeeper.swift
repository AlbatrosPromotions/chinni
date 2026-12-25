import Foundation

/// The one door to the diary on the disk. The app, the menu bar and the daily look all write through it.
public struct DiaryKeeper: Sendable {
    public let file: URL
    public init(_ file: URL) { self.file = file }

    public func load() -> DiskDiary { DiskDiary.load(file) }

    /// Another process may have written since the reading began, so the page is added to whatever lies on the disk now.
    public func keep(_ reading: DiskReading, arrivals: [Arrival], levels: DiskHistory) async throws -> DiskDiary {
        for _ in 0..<50 {
            let kept: DiskDiary? = try await DiskDiary.alone(file) {
                var diary = load()
                diary.note(reading, arrivals: arrivals, levels: levels)
                try diary.save(file)
                return diary
            }
            if let kept { return kept }
            try await Task.sleep(for: .milliseconds(100))
        }
        return load()
    }

    /// Reading the disk takes a minute or more of quiet work. If one process is at it, another leaves it alone.
    public func readAlone<T>(_ work: () async throws -> T) async rethrows -> T? {
        try await DiskDiary.alone(file.deletingLastPathComponent().appending(path: file.lastPathComponent + ".reading"), work)
    }
}
