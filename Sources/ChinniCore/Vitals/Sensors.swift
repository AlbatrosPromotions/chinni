import Foundation
import IOKit

/// Temperatures, fans and power draw. macOS has no public call for these, so everything is looked up by name at run time
/// and is simply absent where a Mac, or a later macOS, does not answer.
public struct SensorReading: Sendable, Equatable {
    /// Celsius.
    public var chip: Double?, battery: Double?, drive: Double?
    /// Turns a minute. Empty on Macs without fans.
    public var fans: [Double] = []
    /// What the whole Mac draws, in watts.
    public var watts: Double?
    public init(chip: Double? = nil, battery: Double? = nil, drive: Double? = nil, fans: [Double] = [], watts: Double? = nil) {
        self.chip = chip; self.battery = battery; self.drive = drive; self.fans = fans; self.watts = watts
    }
}

/// One queue owns it.
final class Sensors {
    private let hid = HIDThermometers()
    private let smc = SMC()

    func read() -> SensorReading {
        let t = hid?.read() ?? []
        var r = Self.sort(t)
        if r.chip == nil { r.chip = ["TC0P", "TC0D", "TC0E", "TC0F"].lazy.compactMap { self.smc?.number($0) }.first(where: Self.isLikely) }
        if r.battery == nil { r.battery = smc?.number("TB0T").flatMap { Self.isLikely($0) ? $0 : nil } }
        if let n = smc?.number("FNum"), n > 0 {
            r.fans = (0..<Int(min(n, 4))).compactMap { smc?.number("F\($0)Ac") }.filter { $0 >= 0 && $0 < 20_000 }
        }
        r.watts = watts()
        return r
    }
    func watts() -> Double? { smc?.number("PSTR").flatMap { $0 > 0.05 && $0 < 1000 ? $0 : nil } }

    /// The names differ from chip to chip. Several spots on the chip are averaged into one honest figure.
    static func sort(_ all: [(name: String, value: Double)]) -> SensorReading {
        func mean(_ fits: (String) -> Bool) -> Double? {
            let v = all.filter { isLikely($0.value) && fits($0.name) }.map(\.value)
            return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
        }
        return SensorReading(chip: mean { $0.contains("tdie") } ?? mean { $0.contains("MTR Temp") || $0.hasPrefix("SOC") },
                             battery: mean { $0.hasPrefix("gas gauge battery") },
                             drive: mean { $0.hasPrefix("NAND") })
    }
    /// A sensor that sleeps answers 0 or something absurd.
    static func isLikely(_ t: Double) -> Bool { t > 5 && t < 130 }
}

private final class HIDThermometers {
    private typealias Create = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias Match = @convention(c) (CFTypeRef, CFDictionary) -> Int32
    private typealias Services = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias Property = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias Event = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias Value = @convention(c) (CFTypeRef, Int32) -> Double

    private let client: CFTypeRef
    private let event: Event, value: Value
    private var named: [(String, CFTypeRef)] = []

    init?() {
        func find<T>(_ name: String, _ type: T.Type) -> T? {
            dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
        }
        guard let create = find("IOHIDEventSystemClientCreate", Create.self), let match = find("IOHIDEventSystemClientSetMatching", Match.self),
              let services = find("IOHIDEventSystemClientCopyServices", Services.self), let property = find("IOHIDServiceClientCopyProperty", Property.self),
              let event = find("IOHIDServiceClientCopyEvent", Event.self), let value = find("IOHIDEventGetFloatValue", Value.self),
              let client = create(nil)?.takeRetainedValue() else { return nil }
        self.client = client
        self.event = event
        self.value = value
        // Apple's own page for sensors, and the usage for temperature.
        _ = match(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        for s in services(client)?.takeRetainedValue() as? [CFTypeRef] ?? [] {
            guard let name = property(s, "Product" as CFString)?.takeRetainedValue() as? String,
                  ["tdie", "MTR Temp", "SOC", "gas gauge battery", "NAND"].contains(where: name.contains) else { continue }
            named.append((name, s))
        }
    }

    func read() -> [(name: String, value: Double)] {
        named.compactMap { name, s in
            guard let e = event(s, 15, 0, 0)?.takeRetainedValue() else { return nil }
            return (name, value(e, 15 << 16))
        }
    }
}

/// The controller that runs the fans. It is only ever read.
private final class SMC {
    // The layout the driver expects, 80 bytes.
    private struct Version { var major: UInt8 = 0, minor: UInt8 = 0, build: UInt8 = 0, reserved: UInt8 = 0, release: UInt16 = 0 }
    private struct Limits { var version: UInt16 = 0, length: UInt16 = 0, cpu: UInt32 = 0, gpu: UInt32 = 0, memory: UInt32 = 0 }
    private struct Info { var size: UInt32 = 0, type: UInt32 = 0, attributes: UInt8 = 0, pad: (UInt8, UInt8, UInt8) = (0, 0, 0) }
    private struct Parameter {
        var key: UInt32 = 0
        var version = Version()
        var limits = Limits()
        var info = Info()
        var result: UInt8 = 0, status: UInt8 = 0, command: UInt8 = 0
        var index: UInt32 = 0
        var bytes: (UInt64, UInt64, UInt64, UInt64) = (0, 0, 0, 0)
    }

    private var connection: io_connect_t = 0
    private var infos: [String: Info] = [:]

    init?() {
        guard MemoryLayout<Parameter>.stride == 80 else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }
    deinit { IOServiceClose(connection) }

    private func call(_ p: Parameter) -> Parameter? {
        var input = p, output = Parameter(), size = 80
        guard IOConnectCallStructMethod(connection, 2, &input, 80, &output, &size) == KERN_SUCCESS, output.result == 0 else { return nil }
        return output
    }

    func number(_ name: String) -> Double? {
        var p = Parameter()
        p.key = name.utf8.reduce(0) { $0 << 8 | UInt32($1) }
        if infos[name] == nil {
            p.command = 9
            guard let i = call(p)?.info else { return nil }
            infos[name] = i
        }
        guard let info = infos[name] else { return nil }
        p.info = info
        p.command = 5
        guard let out = call(p) else { return nil }
        return withUnsafeBytes(of: out.bytes) { b in
            let type = withUnsafeBytes(of: info.type.bigEndian) { String(decoding: $0, as: UTF8.self) }
            switch type {
            case "flt ": return Double(b.loadUnaligned(as: Float.self))
            case "ui8 ": return Double(b[0])
            // Intel Macs: fixed point, high byte first.
            case "sp78": return Double(Int16(bitPattern: UInt16(b[0]) << 8 | UInt16(b[1]))) / 256
            case "fpe2": return Double(UInt16(b[0]) << 8 | UInt16(b[1])) / 4
            default: return nil
            }
        }
    }
}
