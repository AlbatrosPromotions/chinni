import CryptoKit
import Foundation
import IOKit

/// The ornament of one Mac. Everything on its plate follows from these choices, and they follow from the Mac itself,
/// so the same Mac gets the same plate again after the app was removed or macOS was installed anew.
///
/// People will know their plate by heart. Never reorder the cases below and never change how `init(seed:)` reads the seed:
/// `NaqshTests` holds a few plates still. New cases would change plates too, so new variety needs new bytes of the seed.
public struct Naqsh: Equatable, Hashable, Sendable {
    /// Colours after four schools of Uzbek pottery.
    public enum School: Int, CaseIterable, Sendable { case rishton, gijduvon, xorazm, shahrisabz }
    /// The big motif on the rim. It gives the plate its name.
    public enum Rim: Int, CaseIterable, Sendable { case anor, bodom, qalampir, lola, qochqor, atirgul, paxta }
    /// The band on the wall of the plate.
    public enum Wall: Int, CaseIterable, Sendable { case islimi, ilon, zanjira, tolqin, marjon, panjara }
    /// What fills the well.
    public enum Well: Int, CaseIterable, Sendable { case girih, gulbarg, quyosh, mehrob, kosagul, yulduz }
    /// The rosette in the very middle.
    public enum Heart: Int, CaseIterable, Sendable { case lens, round, tulip, swirl }
    /// Which part is painted solid, with the pattern left white in it.
    public enum Ground: Int, CaseIterable, Sendable { case none, rim, wall, well }
    /// The narrow borders between the parts.
    public enum Edge: Int, CaseIterable, Sendable { case line, beads, teeth, scallops }
    /// The small thing between two big motifs on the rim.
    public enum Between: Int, CaseIterable, Sendable { case drop, sprig, star, dots }

    public var school: School
    /// Each school has two ways of mixing its colours.
    public var isSecondMix: Bool
    public var rim: Rim
    public var wall: Wall
    public var well: Well
    public var heart: Heart
    public var ground: Ground
    public var edge: Edge
    public var between: Between
    /// How many times the middle repeats.
    public var fold: Int
    /// How many waves the lip has; none for a round plate.
    public var lobes: Int
    /// For small differences of the hand.
    public var hand: UInt64

    static let folds = [8, 9, 10, 12, 7, 11]
    static let lips = [32, 24, 40, 0]

    public init(seed: Data) {
        // One byte or two for each choice, at fixed places.
        let d = Array(SHA256.hash(data: Data("Chinni lagan 1".utf8) + seed))
        func pick<T>(_ all: [T], _ at: Int) -> T { all[(Int(d[at]) << 8 | Int(d[at + 1])) % all.count] }
        school = pick(School.allCases, 0)
        isSecondMix = pick([false, true], 2)
        rim = pick(Rim.allCases, 4)
        wall = pick(Wall.allCases, 6)
        well = pick(Well.allCases, 8)
        heart = pick(Heart.allCases, 10)
        ground = pick(Ground.allCases, 12)
        edge = pick(Edge.allCases, 14)
        between = pick(Between.allCases, 16)
        fold = pick(Self.folds, 18)
        lobes = pick(Self.lips, 20)
        hand = d[22..<28].reduce(0) { $0 << 8 | UInt64($1) }
    }

    /// How many plates differ from one another by more than the hand.
    public static let kinds = School.allCases.count * 2 * Rim.allCases.count * Wall.allCases.count * Well.allCases.count * Heart.allCases.count
        * Ground.allCases.count * Edge.allCases.count * Between.allCases.count * folds.count * lips.count

    /// The one of this Mac. The hardware identifier is read here, hashed, and goes nowhere else.
    public static let ofThisMac = Naqsh(seed: thisMac ?? Data("no identifier".utf8))

    private static var thisMac: Data? {
        let entry = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard entry != 0 else { return nil }
        defer { IOObjectRelease(entry) }
        return (IORegistryEntryCreateCFProperty(entry, kIOPlatformUUIDKey as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String).map { Data($0.utf8) }
    }
}

// MARK: Words

public extension Naqsh {
    /// "Rişton anori": colours of one town, fruit of its rim.
    var name: Phrase { "\(school.name) \(rim.ofSchool)" }
}

public extension Naqsh.School {
    var name: Phrase {
        switch self {
        case .rishton: "Rişton"
        case .gijduvon: "Ğijduvon"
        case .xorazm: "Xorazm"
        case .shahrisabz: "Şahrisabz"
        }
    }
    var story: Phrase {
        switch self {
        case .rishton: "Rişton kulollari ranglarida: lojuvard, firuza va jigarrang."
        case .gijduvon: "Ğijduvon kulollari ranglarida: töq jigarrang, yaşil va sariq."
        case .xorazm: "Xorazm kulollari ranglarida: töq kök, havorang va firuza."
        case .shahrisabz: "Şahrisabz kulollari ranglarida: qizil, sariq va kök."
        }
    }
}

public extension Naqsh.Rim {
    /// With the ending that belongs to the town before it.
    var ofSchool: Phrase {
        switch self {
        case .anor: "anori"
        case .bodom: "bodomi"
        case .qalampir: "qalampiri"
        case .lola: "lolasi"
        case .qochqor: "qöçqoragi"
        case .atirgul: "atirguli"
        case .paxta: "paxtasi"
        }
    }
    var name: Phrase {
        switch self {
        case .anor: "Anor"
        case .bodom: "Bodom"
        case .qalampir: "Qalampir"
        case .lola: "Lola"
        case .qochqor: "Qöçqorak"
        case .atirgul: "Atirgul"
        case .paxta: "Paxta"
        }
    }
    var meaning: Phrase {
        switch self {
        case .anor: "Tökinlik belgisi"
        case .bodom: "Uzoq umr va salomatlik"
        case .qalampir: "Yomonlikdan asraydi"
        case .lola: "Poklik belgisi"
        case .qochqor: "Kuç va jasorat"
        case .atirgul: "Tinçlik va gözallik"
        case .paxta: "Özbek çinnisining taniş guli"
        }
    }
}

public extension Naqsh.Wall {
    var name: Phrase {
        switch self {
        case .islimi: "Islimi"
        case .ilon: "Ilon izi"
        case .zanjira: "Zanjira"
        case .tolqin: "Tölqin"
        case .marjon: "Marjon"
        case .panjara: "Panjara"
        }
    }
    var meaning: Phrase {
        switch self {
        case .islimi: "Uzluksiz ösadigan novda"
        case .ilon: "Yomon közdan asraydi"
        case .zanjira: "Bir-biriga örilgan halqalar"
        case .tolqin: "Aylanib oqadigan suv"
        case .marjon: "Ipga tizilgan munçoq"
        case .panjara: "Ganç derazalardagi töqima"
        }
    }
}

public extension Naqsh.Well {
    var name: Phrase {
        switch self {
        case .girih: "Girih"
        case .gulbarg: "Gulbarg"
        case .quyosh: "Quyoş"
        case .mehrob: "Mehrob"
        case .kosagul: "Kosagul"
        case .yulduz: "Yulduz"
        }
    }
    var meaning: Phrase {
        switch self {
        case .girih: "Boşi ham, oxiri ham yöq tugun"
        case .gulbarg: "Bir-birini quçgan doiralar"
        case .quyosh: "Ortadan taralgan nurlar"
        case .mehrob: "Aylana turgan ravoqlar"
        case .kosagul: "Qatma-qat oçilgan gul"
        case .yulduz: "Kökdagi eng yoruğ nuqta"
        }
    }
}
