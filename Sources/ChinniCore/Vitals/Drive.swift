import Foundation
import IOKit

/// What the built-in drive says about its own wear.
public struct DriveHealth: Sendable, Equatable {
    /// Share of the life the maker planned for, already used. It can pass 100 and the drive goes on working.
    public var worn: Int
    public var written: Int64
    /// The drive itself reports trouble.
    public var warns: Bool
    public init(worn: Int, written: Int64, warns: Bool) { self.worn = worn; self.written = written; self.warns = warns }

    static func parse(_ b: [UInt8]) -> DriveHealth? {
        guard b.count >= 64, b[1] != 0 || b[2] != 0 else { return nil }
        let units = b[48..<56].reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        // Counted in thousands of 512-byte blocks. Bits 0, 2 and 3 are: spare running out, unreliable, read only.
        return DriveHealth(worn: Int(b[5]), written: Int64(clamping: units.multipliedReportingOverflow(by: 512_000).partialValue), warns: b[0] & 0b1101 != 0)
    }

    static func read() -> DriveHealth? {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IONVMeBlockStorageDevice"), &it) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            if let page = smart(of: s), let h = parse(page) { return h }
        }
        return nil
    }

    private struct SMART {
        var reserved: UnsafeMutableRawPointer?
        var query: (@convention(c) (UnsafeMutableRawPointer?, REFIID, UnsafeMutablePointer<LPVOID?>?) -> HRESULT)?
        var retain: (@convention(c) (UnsafeMutableRawPointer?) -> ULONG)?
        var release: (@convention(c) (UnsafeMutableRawPointer?) -> ULONG)?
        var version: UInt16 = 0, revision: UInt16 = 0
        var read: (@convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> IOReturn)?
    }

    private static func smart(of service: io_service_t) -> [UInt8]? {
        let client = CFUUIDGetConstantUUIDWithBytes(nil, 0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F, 0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F)
        let wanted = CFUUIDGetConstantUUIDWithBytes(nil, 0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF, 0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6)
        // kIOCFPlugInInterfaceID is a macro Swift does not see.
        let plugInID = CFUUIDGetConstantUUIDWithBytes(nil, 0xC2, 0x44, 0xE8, 0x58, 0x10, 0x9C, 0x11, 0xD4, 0x91, 0xD4, 0x00, 0x50, 0xE4, 0xC6, 0x42, 0x6F)
        var plug: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>?, score: Int32 = 0
        guard IOCreatePlugInInterfaceForService(service, client, plugInID, &plug, &score) == KERN_SUCCESS, let plug else { return nil }
        defer { IODestroyPlugInInterface(plug) }
        var raw: LPVOID?
        guard plug.pointee?.pointee.QueryInterface(plug, CFUUIDGetUUIDBytes(wanted), &raw) == S_OK, let raw else { return nil }
        let table = raw.assumingMemoryBound(to: UnsafeMutablePointer<SMART>.self).pointee
        defer { _ = table.pointee.release?(raw) }
        var page = [UInt8](repeating: 0, count: 512)
        return table.pointee.read?(raw, &page) == KERN_SUCCESS ? page : nil
    }
}

/// How fast the disk fills. One figure a day is enough.
public struct DiskHistory: Sendable, Equatable {
    public struct Day: Sendable, Equatable {
        /// Days since 1970, in this person's calendar.
        public var day: Int
        public var free: Int64
        public init(day: Int, free: Int64) { self.day = day; self.free = free }
    }
    public private(set) var days: [Day]
    public init(_ days: [Day] = []) { self.days = days.sorted { $0.day < $1.day } }

    /// The last look of a day stands for that day.
    public mutating func note(_ free: Int64, on day: Int) {
        // A clock that was wrong for a while would otherwise leave days from the future.
        days.removeAll { $0.day >= day }
        days.append(Day(day: day, free: free))
        if days.count > 90 { days.removeFirst(days.count - 90) }
    }
    public static func day(_ date: Date = .now, _ calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: Date(timeIntervalSince1970: 0)), to: calendar.startOfDay(for: date)).day ?? 0
    }

    public enum Forecast: Sendable, Equatable {
        /// This many more days of watching are needed.
        case learning(days: Int)
        /// The disk does not fill, or so slowly that a date would mean nothing.
        case steady
        case fills(inDays: Int, perDay: Int64)
    }

    /// Days on which much was cleared away say nothing about how fast things pile up, so they are left out.
    /// So is one single big day: a program of 14 GB installed once is not installed again tomorrow. Two such days are a habit, and count.
    public func forecast(total: Int64) -> Forecast {
        let recent = days.tail { $0.day > (days.last?.day ?? 0) - 30 }
        let enough = 5
        guard let first = recent.first, let last = recent.last, last.day - first.day >= enough else {
            return .learning(days: enough - ((recent.last?.day ?? 0) - (recent.first?.day ?? 0)))
        }
        var steps = zip(recent, recent.dropFirst()).filter { $1.free - $0.free < total / 50 }.map { (filled: $0.free - $1.free, days: $1.day - $0.day) }
        let usual = steps.map { $0.filled / Int64($0.days) }.sorted()[safe: steps.count / 2] ?? 0
        let big = steps.indices.filter { steps[$0].filled > max(4 * max(0, usual) * Int64(steps[$0].days), total / 100) }
        if big.count == 1, steps.reduce(0, { $0 + $1.days }) - steps[big[0]].days >= enough - 1 { steps.remove(at: big[0]) }
        let span = steps.reduce(0) { $0 + $1.days }
        guard span >= enough - 1 else { return .learning(days: enough - span) }
        let perDay = steps.reduce(0) { $0 + $1.filled } / Int64(span)
        guard perDay > 0, last.free / perDay <= 365 else { return .steady }
        return .fills(inDays: Int(last.free / perDay), perDay: perDay)
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

private extension Array {
    /// The longest tail whose every element fits.
    func tail(while fits: (Element) -> Bool) -> ArraySlice<Element> { self[(lastIndex { !fits($0) }.map { $0 + 1 } ?? startIndex)...] }
}
