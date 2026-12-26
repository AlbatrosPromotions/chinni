import CoreAudio
import Darwin
import Foundation

/// Something that holds memory while nobody uses it.
public enum Idler: Sendable, Equatable, Identifiable {
    case app(Program), server(Listener)
    public var id: Running.ID { switch self { case .app(let p): p.id; case .server(let l): l.process } }
    public var memory: Int64 { switch self { case .app(let p): p.memory; case .server(let l): l.memory } }
}

/// Which open apps nobody would miss right now. When in doubt an app is in use.
public enum Idle {
    /// An app that was in front less long ago than this is still being used.
    public static let patience: TimeInterval = 3 * 3600
    /// Shares of one core. Whoever works harder than this in the background is doing something.
    static let still = 0.05

    /// What only the running system knows about apps.
    public struct Signs: Sendable {
        /// Ordinary apps with a window of their own, and when each was last in front.
        public var seen: [pid_t: Date]
        /// Playing or listening, by the app that answers for it.
        public var sounding: Set<pid_t>
        /// Told macOS that something is not written down yet.
        public var unsaved: Set<pid_t>
        public init(seen: [pid_t: Date] = [:], sounding: Set<pid_t> = [], unsaved: Set<pid_t> = []) { self.seen = seen; self.sounding = sounding; self.unsaved = unsaved }
    }

    /// The heaviest first. Those that were found the time `before` keep their places, and a short stir does not throw them out:
    /// on the page of the memory each has a piece of the cube, and a new order would cut the whole cube anew every two seconds.
    public static func find(_ v: Vitals, _ s: Signs, after before: [Idler] = [], now: Date = .now) -> [Idler] {
        let places = Dictionary(before.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        let awake = Set(v.wakers.map(\.pid))
        let apps = v.programs.filter { p in
            guard !p.isSystem, p.tool == nil, !p.bundle.isEmpty, !p.hasGuests, p.id.pid != getpid(), !p.isOwn, let seen = s.seen[p.id.pid] else { return false }
            return now.timeIntervalSince(seen) >= patience && p.cpu < (places[p.id] == nil ? still : still * 4) && !awake.contains(p.id.pid) && !s.sounding.contains(p.id.pid) && !s.unsaved.contains(p.id.pid)
        }
        // A sliver is not worth a question.
        return (apps.map(Idler.app) + Diagnosis.forgotten(v.listeners, now: now).map(Idler.server)).filter { $0.memory >= (places[$0.id] == nil ? 100_000_000 : 80_000_000) }
            .sorted { a, b in
                switch (places[a.id], places[b.id]) {
                case (let x?, let y?): x < y
                case (nil, nil): a.memory > b.memory
                case (let x, _): x != nil
                }
            }
    }

    /// Whether it is worth a sentence of its own.
    public static func isWorth(_ all: [Idler]) -> Bool {
        all.count >= 2 && all.reduce(0) { $0 + $1.memory } >= 500_000_000
    }

    /// Whoever plays or records sound now. Needs no permission: macOS tells who, not what.
    public static func sounding() -> Set<pid_t> {
        func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        }
        func number(_ id: AudioObjectID, _ s: AudioObjectPropertySelector) -> UInt32 {
            var a = address(s), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr ? value : 0
        }
        var all = address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &all, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &all, 0, nil, &size, &ids) == noErr else { return [] }
        return Set(ids.filter { number($0, kAudioProcessPropertyIsRunningOutput) != 0 || number($0, kAudioProcessPropertyIsRunningInput) != 0 }.map {
            // A browser plays through a helper.
            let pid = pid_t(bitPattern: number($0, kAudioProcessPropertyPID))
            return ProcessTable.responsible.map { $0(pid) }.flatMap { $0 > 0 ? $0 : nil } ?? pid
        })
    }

    /// Few apps tell macOS about unsaved work this way. For the others the polite way of closing is the guard: they ask the person themselves.
    public static func isUnsaved(_ pid: pid_t) -> Bool {
        var flags: UInt32 = 0
        return proc_get_dirty(pid, &flags) == 0 && flags & 0x1 != 0 && flags & 0x4 != 0
    }
}
