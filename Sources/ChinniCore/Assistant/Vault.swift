import Foundation
import Security

/// Keeps the person's own key in this Mac's Keychain and nowhere else. It is never shown again, not synced to iCloud, not written to any log.
public struct Vault: Sendable {
    private let service: String
    public init(service: String) { self.service = service }
    /// Named after the app itself, so that a test copy with another bundle id never touches the installed Cubeam's key.
    public static let live = Vault(service: "\(Bundle.main.bundleIdentifier ?? "uz.chinni.app").assistant")

    private func query(_ p: AIProvider) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: p.rawValue, kSecAttrSynchronizable: false]
    }

    /// False when macOS did not let it be written.
    public func save(_ key: String, for p: AIProvider) -> Bool {
        remove(p)
        var q = query(p)
        q[kSecValueData] = Data(PastedKey.clean(key).utf8)
        q[kSecAttrLabel] = "Cubeam: \(p.name)"
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
    /// Only looks whether it is there, so macOS has nothing to ask about.
    public func has(_ p: AIProvider) -> Bool {
        var q = query(p)
        q[kSecReturnAttributes] = true
        return SecItemCopyMatching(q as CFDictionary, nil) == errSecSuccess
    }
    public func key(_ p: AIProvider) -> String? {
        var q = query(p), found: CFTypeRef?
        q[kSecReturnData] = true
        guard SecItemCopyMatching(q as CFDictionary, &found) == errSecSuccess, let d = found as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    public func remove(_ p: AIProvider) { SecItemDelete(query(p) as CFDictionary) }
}

/// What the questions of each month cost, as far as the providers' price lists say. Only sums are kept.
public struct Spending: Sendable, Equatable {
    /// "2026-12" and dollars.
    public private(set) var months: [String: Double]
    public init(_ months: [String: Double] = [:]) { self.months = months }

    private static func month(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }
    public func total(_ date: Date = .now) -> Double { months[Self.month(date)] ?? 0 }
    public mutating func add(_ dollars: Double, at date: Date = .now) {
        guard dollars.isFinite, dollars > 0 else { return }
        months[Self.month(date), default: 0] += dollars
        // A year is enough to look back on.
        for old in months.keys.sorted().dropLast(12) { months[old] = nil }
    }
}
