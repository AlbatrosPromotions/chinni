import CoreWLAN
import Darwin
import Foundation
import SystemConfiguration

public struct NetworkState: Sendable, Equatable {
    public enum Link: Sendable, Equatable { case none, wifi, cable, other }
    /// How the air between this Mac and the router is protected.
    public enum Security: Sendable, Equatable { case open, old, good, unknown }
    public var link = Link.none
    public var security = Security.unknown
    /// "WPA3" and the like.
    public var securityName: String?
    /// macOS tells it only to those who may know where the Mac is. That is not worth asking for.
    public var wifiName: String?
    /// 0 to 1.
    public var signal: Double?
    /// Megabits a second between the Mac and the router.
    public var rate: Double?
    public var address: String?
    public var hasTunnel = false
    /// The box this Mac reaches the internet through, and who turns names into addresses for it.
    public var router: String?
    public var names: [String] = []
    /// Bytes a second.
    public var down = 0.0, up = 0.0
    public init(link: Link = .none, security: Security = .unknown, securityName: String? = nil, signal: Double? = nil, rate: Double? = nil,
                address: String? = nil, hasTunnel: Bool = false, down: Double = 0, up: Double = 0) {
        self.link = link; self.security = security; self.securityName = securityName; self.signal = signal; self.rate = rate
        self.address = address; self.hasTunnel = hasTunnel; self.down = down; self.up = up
    }
}

/// What passes through the links just now, for a number that has to follow at once: the whole look at the Mac comes only every two seconds.
public struct Flow: Sendable {
    private let links: Set<UInt32>
    private var looks: [(at: Double, down: Double, up: Double)] = []
    /// Asking macOS for its links takes a moment, so not on the main thread.
    public init() {
        links = Set(NetworkMeter.links().map { if_nametoindex($0) }.filter { $0 > 0 })
        _ = read()
    }
    /// Bytes a second over about the last second.
    public mutating func read() -> (down: Double, up: Double) {
        let now = Clock.awake, passed = NetworkMeter.passed(through: links)
        return add(now, passed.down, passed.up)
    }
    init(links: Set<UInt32>) { self.links = links }
    mutating func add(_ at: Double, _ down: Double, _ up: Double) -> (down: Double, up: Double) {
        looks.append((at, down, up))
        while looks.count > 2, at - looks[1].at > 0.95 { looks.removeFirst() }
        guard let first = looks.first, at - first.at > 0.05 else { return (0, 0) }
        // A link that went away takes its count with it.
        return (max(0, down - first.down) / (at - first.at), max(0, up - first.up) / (at - first.at))
    }
}

/// One queue owns it.
final class NetworkMeter {
    private var last: (at: Double, received: UInt64, sent: UInt64)?
    private let store = SCDynamicStoreCreate(nil, "Chinni" as CFString, nil, nil)

    func read() -> NetworkState {
        var s = NetworkState()
        let global = store.flatMap { SCDynamicStoreCopyValue($0, "State:/Network/Global/IPv4" as CFString) as? [String: Any] }
        let primary = global?["PrimaryInterface"] as? String
        let service = (global?["PrimaryService"] as? String).flatMap { id in store.flatMap { SCDynamicStoreCopyValue($0, "State:/Network/Service/\(id)/IPv4" as CFString) as? [String: Any] } }
        s.address = (service?["Addresses"] as? [String])?.first
        s.router = global?["Router"] as? String
        s.names = store.flatMap { SCDynamicStoreCopyValue($0, "State:/Network/Global/DNS" as CFString) as? [String: Any] }?["ServerAddresses"] as? [String] ?? []

        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        let kinds = Dictionary(interfaces.compactMap { i -> (String, String)? in
            guard let name = SCNetworkInterfaceGetBSDName(i) as String?, let kind = SCNetworkInterfaceGetInterfaceType(i) as String? else { return nil }
            return (name, kind)
        }, uniquingKeysWith: { a, _ in a })
        let counted = Self.counters()
        s.hasTunnel = primary.map { $0.hasPrefix("utun") || $0.hasPrefix("ppp") || $0.hasPrefix("ipsec") } ?? false
        // Behind a tunnel the figures of the real link still count.
        let real = primary.flatMap { kinds[$0] == nil ? nil : $0 } ?? kinds.keys.sorted().first { counted[$0].map { $0.up && $0.received > 0 } ?? false }
        if let primary {
            let kind = real.flatMap { kinds[$0] }
            s.link = kind == kSCNetworkInterfaceTypeIEEE80211 as String ? .wifi : kind == kSCNetworkInterfaceTypeEthernet as String ? .cable : .other
            _ = primary
        }
        if s.link == .wifi, let w = CWWiFiClient.shared().interface(withName: real) {
            (s.security, s.securityName) = Self.name(w.security())
            s.wifiName = w.ssid()
            let dB = w.rssiValue()
            if dB != 0 { s.signal = min(1, max(0, Double(dB + 90) / 50)) }
            if w.transmitRate() > 0 { s.rate = w.transmitRate() }
        }

        let physical = counted.filter { kinds[$0.key] != nil }.values
        let now = ProcessInfo.processInfo.systemUptime
        let received = physical.reduce(0) { $0 + $1.received }, sent = physical.reduce(0) { $0 + $1.sent }
        if let last, now - last.at > 0.2 {
            // A link that went away takes its count with it.
            s.down = received >= last.received ? Double(received - last.received) / (now - last.at) : 0
            s.up = sent >= last.sent ? Double(sent - last.sent) / (now - last.at) : 0
        }
        last = (now, received, sent)
        return s
    }

    private struct Count { var received: UInt64 = 0, sent: UInt64 = 0, up = false }

    /// Real links, not tunnels inside them.
    static func links() -> Set<String> { Set((SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []).compactMap { SCNetworkInterfaceGetBSDName($0) as String? }) }

    /// 64-bit counters; the ones from `getifaddrs` start over every 4 GB.
    private static func each(_ body: (if_msghdr2) -> Void) {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0], size = 0
        guard sysctl(&mib, 6, nil, &size, nil, 0) == 0 else { return }
        var raw = [UInt8](repeating: 0, count: size), i = 0
        guard sysctl(&mib, 6, &raw, &size, nil, 0) == 0 else { return }
        raw.withUnsafeBytes { b in
            while i + MemoryLayout<if_msghdr>.size <= size {
                let head = b.loadUnaligned(fromByteOffset: i, as: if_msghdr.self)
                guard head.ifm_msglen > 0 else { break }
                if Int32(head.ifm_type) == RTM_IFINFO2, i + MemoryLayout<if_msghdr2>.size <= size { body(b.loadUnaligned(fromByteOffset: i, as: if_msghdr2.self)) }
                i += Int(head.ifm_msglen)
            }
        }
    }
    private static func counters() -> [String: Count] {
        var out: [String: Count] = [:]
        each { m in
            var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
            if if_indextoname(UInt32(m.ifm_index), &name) != nil {
                out[ProcessTable.string(name)] = Count(received: m.ifm_data.ifi_ibytes, sent: m.ifm_data.ifi_obytes, up: m.ifm_flags & IFF_RUNNING != 0)
            }
        }
        return out
    }
    /// Turning a number into a name costs more than all the counting, so whoever asks often asks by number.
    static func passed(through links: Set<UInt32>) -> (down: Double, up: Double) {
        var out = (down: 0.0, up: 0.0)
        each { m in if links.contains(UInt32(m.ifm_index)) { out.down += Double(m.ifm_data.ifi_ibytes); out.up += Double(m.ifm_data.ifi_obytes) } }
        return out
    }

    static func name(_ s: CWSecurity) -> (NetworkState.Security, String?) {
        switch s {
        case .none, .oweTransition: (.open, nil)
        case .WEP, .dynamicWEP: (.old, "WEP")
        case .wpaPersonal, .wpaEnterprise, .wpaPersonalMixed, .wpaEnterpriseMixed: (.old, "WPA")
        case .wpa2Personal, .personal, .wpa2Enterprise, .enterprise: (.good, "WPA2")
        case .wpa3Personal, .wpa3Enterprise, .wpa3Transition: (.good, "WPA3")
        case .OWE: (.good, "OWE")
        default: (.unknown, nil)
        }
    }

    /// nil when macOS does not say.
    static func firewallIsOn() -> Bool? {
        Shell.run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"], limit: 5).flatMap {
            $0.contains("State = 0") ? false : $0.contains("State = ") ? true : nil
        }
    }
}

public enum WiFi {
    /// Waits for the radio, which may take a second or more.
    public static func turn(on: Bool) async -> Bool {
        await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async { c.resume(returning: (try? CWWiFiClient.shared().interface()?.setPower(on)) != nil) }
        }
    }
}

/// Something joined to this Mac: headphones, a mouse, an outside disk.
public struct Gadget: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable { case headphones, mouse, keyboard, trackpad, phone, disk, other }
    public var id: String
    public var name: String
    public var kind: Kind
    /// Lowest charge among its parts, 0 to 100. The case of a pair of earphones counts apart. nil when the device does not say.
    public var charge: Int?
    public var caseCharge: Int?
    public var isCharging = false
    /// Maker and model as Bluetooth numbers them.
    var model: String?
    /// Only for disks.
    public var space: DiskSpace?
    public var volume: URL?
    public init(id: String, name: String, kind: Kind, charge: Int? = nil, caseCharge: Int? = nil, space: DiskSpace? = nil, volume: URL? = nil) {
        self.id = id; self.name = name; self.kind = kind; self.charge = charge; self.caseCharge = caseCharge; self.space = space; self.volume = volume
    }

    /// Time to charge it. macOS warns about a mouse at the same level.
    public var isLow: Bool { charge.map { $0 <= 20 && !isCharging } ?? false }

    static func read() -> [Gadget] {
        var wireless = Shell.run("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"], limit: 10).map { parse(Data($0.utf8)) } ?? []
        if wireless.contains(where: { $0.charge == nil }) { wireless = fill(wireless, from: GadgetCharge.read()) }
        let keys: [URLResourceKey] = [.volumeIsInternalKey, .volumeLocalizedNameKey, .volumeIsBrowsableKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey, .volumeIsLocalKey]
        let disks = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: .skipHiddenVolumes) ?? []).compactMap { u -> Gadget? in
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.volumeIsInternal != true, v.volumeIsBrowsable == true, v.volumeIsLocal == true,
                  let total = v.volumeTotalCapacity, total > 0 else { return nil }
            return Gadget(id: u.path, name: v.volumeLocalizedName ?? u.lastPathComponent, kind: .disk,
                          space: DiskSpace(total: Int64(total), free: Int64(v.volumeAvailableCapacity ?? 0)), volume: u)
        }
        return wireless + disks
    }

    static func parse(_ json: Data) -> [Gadget] {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any], let parts = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }
        return parts.flatMap { $0["device_connected"] as? [[String: Any]] ?? [] }.flatMap { $0 }.compactMap { name, value in
            guard let d = value as? [String: Any] else { return nil }
            func charge(_ key: String) -> Int? { (d["device_batteryLevel\(key)"] as? String).flatMap { Int($0.filter(\.isNumber)) } }
            let kind: Kind = switch d["device_minorType"] as? String {
            case "Headphones", "Headset", "Speaker": .headphones
            case "Mouse": .mouse
            case "Keyboard": .keyboard
            case "Trackpad", "Magic Trackpad": .trackpad
            case "Phone", "Smartphone": .phone
            default: .other
            }
            var g = Gadget(id: d["device_address"] as? String ?? name, name: name, kind: kind,
                           charge: charge("Main") ?? [charge("Left"), charge("Right")].compactMap(\.self).min(), caseCharge: charge("Case"))
            func number(_ key: String) -> Int? { (d[key] as? String).flatMap { Int($0.replacing("0x", with: ""), radix: 16) } }
            if let maker = number("device_vendorID"), let model = number("device_productID") { g.model = "\(maker):\(model)" }
            return g
        }
        .sorted { $0.name < $1.name }
    }

    /// A level goes to a device only when there is no doubt whose it is. Two mice of one name and model stay without one.
    static func fill(_ all: [Gadget], from levels: [GadgetCharge]) -> [Gadget] {
        all.map { g in
            func only(_ mine: (Gadget) -> Bool, _ its: (GadgetCharge) -> Bool) -> GadgetCharge? {
                let found = levels.filter(its)
                return found.count == 1 && all.filter(mine).count == 1 ? found[0] : nil
            }
            guard g.charge == nil else { return g }
            // A device renamed on this Mac may keep its maker's name in the other list.
            let level = only({ $0.name == g.name }, { $0.name == g.name }) ?? g.model.flatMap { m in only({ $0.model == m }, { $0.model == m }) }
            guard let level else { return g }
            var out = g
            out.charge = level.charge; out.isCharging = level.isCharging
            return out
        }
    }
}

/// The list behind macOS's own battery widget. It knows the level of mice and keyboards of other makers, which
/// `system_profiler` leaves out, and needs no permission: macOS asks the device, Cubeam only reads the answer.
struct GadgetCharge: Equatable {
    var name: String
    var model: String?
    var charge: Int
    var isCharging: Bool

    static func read() -> [GadgetCharge] { Shell.run("/usr/bin/pmset", ["-g", "accps", "-xml"], limit: 5).map(parse) ?? [] }

    /// One property list after another, this Mac's own battery among them.
    static func parse(_ text: String) -> [GadgetCharge] {
        text.components(separatedBy: "</plist>").compactMap { part in
            let one = part.trimmingCharacters(in: .whitespacesAndNewlines) + "</plist>"
            guard let d = try? PropertyListSerialization.propertyList(from: Data(one.utf8), format: nil) as? [String: Any],
                  d["Type"] as? String == "Accessory Source", d["Part Identifier"] as? String != "Case", d["Is Present"] as? Bool != false,
                  let name = d["Name"] as? String, !name.isEmpty,
                  // A device that is on is never at 0: it means the level is not known yet.
                  let now = d["Current Capacity"] as? Int, let full = d["Max Capacity"] as? Int, now > 0, now <= full else { return nil }
            var out = GadgetCharge(name: name, charge: now * 100 / full, isCharging: d["Is Charging"] as? Bool ?? false)
            if let maker = d["Vendor ID"] as? Int, let model = d["Product ID"] as? Int { out.model = "\(maker):\(model)" }
            return out
        }
    }
}
