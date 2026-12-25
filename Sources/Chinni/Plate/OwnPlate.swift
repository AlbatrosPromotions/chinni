import ChinniCore
import Foundation
import Observation
import simd

/// The plate of this Mac and how it is doing. The window and the menu bar share it through the main app's settings.
@MainActor @Observable
final class OwnPlate {
    static let shared = OwnPlate()
    let naqsh: Naqsh
    private(set) var life: PlateLife
    /// Goes up with a cleaning, so that a word about the plate is said once.
    private(set) var isFirst = false

    var style: PlateStyle { PlateStyle(naqsh) }

    @ObservationIgnored private let store: UserDefaults?
    @ObservationIgnored private var read: Data?
    var isPretend: Bool { store == nil }
    private static let key = "plate.life"

    private init() {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        naqsh = env["CHINNI_NAQSH"].map { Naqsh(seed: Data($0.utf8)) } ?? .ofThisMac
        // A pretend plate, `CHINNI_PLATE=12` clean days or `CHINNI_PLATE=dusty`, is never written down. Neither is one of a sandbox.
        if env["CHINNI_PLATE"] != nil || env["CHINNI_SANDBOX"] != nil {
            store = nil
            life = env["CHINNI_PLATE"].map(PlateLife.pretend) ?? PlateLife()
            return
        }
        #else
        naqsh = .ofThisMac
        #endif
        store = BarControl.isHelper ? UserDefaults(suiteName: BarControl.mainID) : .standard
        life = PlateLife()
        reload()
    }

    /// The other of the two may have written since.
    private func reload() {
        guard let d = store?.data(forKey: Self.key), d != read, let l = try? JSONDecoder().decode(PlateLife.self, from: d) else { return }
        read = d
        if l != life { life = l }
    }
    func catchUp() { reload() }
    private func change(_ body: (inout PlateLife) -> Void) {
        reload()
        var l = life
        body(&l)
        guard l != life else { return }
        life = l
        if let store, let d = try? JSONEncoder().encode(l) { store.set(d, forKey: Self.key) }
    }

    func look(at disk: DiskSpace) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["CHINNI_PLATE"] != nil { return }
        #endif
        change { $0.look(at: disk) }
    }
    /// Something was cleaned.
    func wipe(_ disk: DiskSpace) {
        isFirst = !life.isWiped
        change { $0.wipe(disk) }
    }
}

#if DEBUG
extension PlateLife {
    static func pretend(_ word: String) -> PlateLife {
        var p = PlateLife()
        let disk = DiskSpace(total: 1000, free: 400), start = Date(timeIntervalSinceNow: -100 * 86_400)
        guard word != "new" else { return p }
        p.wipe(disk, now: start)
        let days = Double(word) ?? 9
        p.look(at: disk, now: start.addingTimeInterval(days * 86_400))
        if word == "dusty" { p.look(at: DiskSpace(total: 1000, free: 330), now: start.addingTimeInterval(days * 86_400 + 60)) }
        return p
    }
}
#endif

extension PlateStyle {
    init(_ n: Naqsh) {
        let c = n.colors
        self.init(motif: Self.ownMotif, glaze: c.main, accent: c.second, flower: c.third, body: c.body, naqsh: n)
    }
    static let ownMotif = 10

    /// For the panel, where every bar is a reading: red or brown ones would look like a warning beside the orange that is one.
    var calm: PlateStyle {
        func isWarm(_ c: SIMD3<Float>) -> Bool { c.x > max(c.y, c.z) }
        var s = self
        if isWarm(glaze) { s.glaze = isWarm(accent) ? Self.home.glaze : accent }
        return s
    }
}

extension Naqsh {
    /// The main colour carries white lettering on buttons, and the third one is always the lightest, so it also shows on a painted ground.
    var colors: (main: SIMD3<Float>, second: SIMD3<Float>, third: SIMD3<Float>, body: SIMD3<Float>) {
        let milk: SIMD3<Float> = [0.968, 0.958, 0.932], cream: SIMD3<Float> = [0.950, 0.905, 0.800], snow: SIMD3<Float> = [0.955, 0.964, 0.955]
        return switch (school, isSecondMix) {
        case (.rishton, false): ([0.070, 0.190, 0.560], [0.060, 0.500, 0.570], [0.800, 0.460, 0.130], milk)
        case (.rishton, true): ([0.010, 0.330, 0.420], [0.090, 0.200, 0.550], [0.780, 0.420, 0.140], milk)
        case (.gijduvon, false): ([0.270, 0.130, 0.060], [0.200, 0.400, 0.130], [0.860, 0.580, 0.110], cream)
        case (.gijduvon, true): ([0.070, 0.235, 0.135], [0.450, 0.160, 0.080], [0.870, 0.610, 0.130], cream)
        case (.xorazm, false): ([0.055, 0.135, 0.430], [0.180, 0.470, 0.740], [0.270, 0.690, 0.680], snow)
        case (.xorazm, true): ([0.020, 0.265, 0.270], [0.090, 0.270, 0.590], [0.160, 0.650, 0.630], snow)
        case (.shahrisabz, false): ([0.500, 0.085, 0.070], [0.100, 0.280, 0.500], [0.870, 0.570, 0.120], cream)
        case (.shahrisabz, true): ([0.340, 0.060, 0.095], [0.720, 0.230, 0.100], [0.890, 0.630, 0.170], milk)
        }
    }
}
