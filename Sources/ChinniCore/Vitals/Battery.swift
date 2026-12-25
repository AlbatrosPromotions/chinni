import Foundation
import IOKit
import IOKit.ps

public struct BatteryState: Sendable, Equatable {
    /// 0 to 100.
    public var charge: Int
    public var isPluggedIn: Bool
    public var isCharging: Bool
    public var isFull: Bool
    /// Until empty, or until full while charging. nil while macOS is still working it out.
    public var minutes: Int?
    public var cycles: Int?
    /// Watts going in (positive) or out (negative).
    public var watts: Double?
    public var adapterWatts: Int?
    public init(charge: Int, isPluggedIn: Bool, isCharging: Bool, isFull: Bool = false, minutes: Int? = nil, cycles: Int? = nil,
                watts: Double? = nil, adapterWatts: Int? = nil) {
        self.charge = charge; self.isPluggedIn = isPluggedIn; self.isCharging = isCharging; self.isFull = isFull
        self.minutes = minutes; self.cycles = cycles; self.watts = watts; self.adapterWatts = adapterWatts
    }

    /// nil on a Mac without a battery.
    static func read() -> BatteryState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
              let d = list.lazy.compactMap({ IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] })
                .first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }),
              let now = d[kIOPSCurrentCapacityKey] as? Int, let full = d[kIOPSMaxCapacityKey] as? Int, full > 0 else { return nil }
        let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue, charging = d[kIOPSIsChargingKey] as? Bool ?? false
        var b = BatteryState(charge: min(100, now * 100 / full), isPluggedIn: plugged, isCharging: charging, isFull: d[kIOPSIsChargedKey] as? Bool ?? false)
        let left = d[charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int ?? -1
        if charging || !plugged, left > 0 { b.minutes = left }
        if plugged, let a = IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() as? [String: Any] { b.adapterWatts = a[kIOPSPowerAdapterWattsKey] as? Int }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            func value(_ key: String) -> Int? { IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0)?.takeRetainedValue() as? Int }
            b.cycles = value("CycleCount")
            if let v = value("Voltage"), let a = value("InstantAmperage") ?? value("Amperage"), a != 0 { b.watts = Double(v) * Double(a) / 1e6 }
        }
        return b
    }
}

/// Changes over months, so it is asked for once.
public struct BatteryHealth: Sendable, Equatable {
    /// Share of the original capacity, exactly as System Settings shows it.
    public var capacity: Int?
    /// macOS advises a service.
    public var needsService: Bool
    public init(capacity: Int?, needsService: Bool) { self.capacity = capacity; self.needsService = needsService }

    static func read() -> BatteryHealth? {
        Shell.run("/usr/sbin/system_profiler", ["SPPowerDataType", "-json"], limit: 10).flatMap { parse(Data($0.utf8)) }
    }
    static func parse(_ json: Data) -> BatteryHealth? {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any], let parts = root["SPPowerDataType"] as? [[String: Any]],
              let h = parts.lazy.compactMap({ $0["sppower_battery_health_info"] as? [String: Any] }).first else { return nil }
        let capacity = (h["sppower_battery_health_maximum_capacity"] as? String).flatMap { Int($0.filter(\.isNumber)) }
        let word = h["sppower_battery_health"] as? String
        guard capacity != nil || word != nil else { return nil }
        return BatteryHealth(capacity: capacity, needsService: word.map { !["Good", "Normal"].contains($0) } ?? false)
    }
}
