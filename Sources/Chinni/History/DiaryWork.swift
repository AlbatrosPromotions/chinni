import ChinniCore
import Foundation
import IOKit.ps

/// Keeps the diary of the disk going without a window: one quiet look a day, asked for by the menu bar or by the daily watch.
enum DiaryWork {
    static let argument = "--diary"
    /// The person's own "no" to the daily look.
    static let off = "diary.off"
    /// When the disk was last read, so that nobody has to open the diary to learn whether a page is due.
    static let read = "diary.read"

    static func keeper(in w: Workspace) -> DiaryKeeper { DiaryKeeper(DiskDiary.file(in: w, id: BarControl.mainID)) }
    static var onBattery: Bool { IOPSGetProvidingPowerSourceType(nil)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey }

    /// Only a diary the person began by looking at the disk once is carried on.
    static func isDue(_ d: UserDefaults = .standard) -> Bool {
        !d.bool(forKey: off) && DiaryRule.isDue(d.object(forKey: read) as? Date, onBattery: onBattery, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    /// Adds what has just been read to the diary, and today's free space to the levels the forecast is made from.
    static func write(_ found: (reading: DiskReading, arrivals: [Arrival]), in w: Workspace) async throws -> (diary: DiskDiary, levels: DiskHistory) {
        let store = BarStore()
        var levels = store.history
        levels.note(found.reading.free, on: DiskHistory.day(found.reading.at))
        store.history = levels
        let diary = try await keeper(in: w).keep(found.reading, arrivals: found.arrivals, levels: levels)
        UserDefaults.standard.set(found.reading.at, forKey: read)
        return (diary, levels)
    }

    @discardableResult static func keepIfDue(in w: Workspace) async -> Bool {
        // Without full access the walk could raise a question out of nowhere. Then the page waits until the app is open.
        guard isDue(), AppModel.hasFullAccess() else { return false }
        return await keeper(in: w).readAlone {
            let since = keeper(in: w).load().since()
            guard let disk = DiskSpace.current(at: w.home),
                  let found = try? await DiskMapScanner(w, fullAccess: true).read(since: since, disk: disk, isQuiet: true, progress: { _ in }) else { return false }
            return (try? await write((found.reading, found.arrivals), in: w)) != nil
        } ?? false
    }

    /// `Chinni --diary`: no window, no Dock icon, never longer than a quarter of an hour.
    static func keepAndQuit() -> Never {
        TreeWalker.forbidCloudDownloads()
        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 900) { exit(1) }
        var workspace = Workspace.live
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["CHINNI_SANDBOX"] { workspace = .sandbox(URL(filePath: path)) }
        #endif
        Task.detached(priority: .background) { [workspace] in exit(await keepIfDue(in: workspace) ? 0 : 1) }
        dispatchMain()
    }
}
