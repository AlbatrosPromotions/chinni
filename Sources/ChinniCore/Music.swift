import Accelerate
import AVFAudio
import CoreAudio
import Foundation

/// What is happening in the app, as far as its music is concerned.
public enum MusicMoment: Sendable, CaseIterable { case rest, looking, cleaning, waiting, erasing, free }

/// One piece of music, 72 bars long, in which a clean-up is told: dark while nothing happens, rising while the app looks, a first drop while things go to the Trash,
/// a lone voice while their room is not free yet, a second drop while they are erased, and light once there is more room.
/// Three rising notes stand before each drop and before the light, and that is how the music goes over.
///
/// This only decides what is played next, a sixteenth of a bar at a time. The music itself is never changed: it is one file, and only the places in it are chosen.
public struct MusicWalk: Sendable {
    /// A sixteenth of a bar at 112.5 beats a minute.
    public static let step = 6400, rate = 48_000.0, steps = 72 * bar
    static let bar = 16

    enum Part: Equatable {
        case rest, looking, call, cleaning, waiting, erasing, free
        init(_ at: Int) {
            self = switch at {
            case ..<192: .rest
            case ..<312: .looking
            case 312..<320, 760..<768, 1016..<1024: .call
            case ..<576: .cleaning
            case ..<760: .waiting
            case ..<1016: .erasing
            default: .free
            }
        }
        var isLoud: Bool { self == .cleaning || self == .erasing }
    }

    public struct Piece: Equatable, Sendable {
        /// Which sixteenth of the music.
        public var at: Int
        /// Another place that comes in over it, and how far that has got at the beginning and at the end of this piece.
        public var over: Over?
        public struct Over: Equatable, Sendable { public var at: Int, from: Float, to: Float }
    }
    private struct Turn { var to: Int, length: Int, done = 0 }

    public private(set) var at: Int
    private(set) var wish: MusicMoment
    private var turn: Turn?

    public init(_ wish: MusicMoment = .rest) {
        self.wish = wish
        at = Self.door(wish)
    }

    public mutating func want(_ m: MusicMoment) {
        // The light is heard once it has been earned, however soon the page is left.
        if wish == .free, m == .rest { return }
        wish = m
    }
    /// After a silence. What was left in the middle is not taken up again.
    public mutating func begin() { self = MusicWalk(wish) }
    /// The next thing to be heard is one of the calls, and it must not be faded in.
    public var isAtCall: Bool { Part(at) == .call }

    /// Where a moment is entered from another.
    private static func door(_ m: MusicMoment) -> Int {
        switch m {
        case .rest: 64
        case .looking: 192
        case .cleaning: 312
        case .waiting: 576
        case .erasing: 760
        case .free: 1016
        }
    }
    /// Where the three notes come down.
    private static func ground(_ m: MusicMoment) -> Int { [.cleaning, .erasing, .free].contains(m) ? door(m) + 8 : door(m) }

    public mutating func next() -> Piece {
        if turn == nil { turn = wanted() }
        var piece = Piece(at: at)
        at = (at + 1) % Self.steps
        if var t = turn {
            let whole = Float(t.length)
            piece.over = .init(at: t.to - t.length + t.done, from: Float(t.done) / whole, to: Float(t.done + 1) / whole)
            t.done += 1
            turn = t.done < t.length ? t : nil
            if turn == nil { at = t.to }
        }
        // It is played to its end and then runs on into the dark by itself.
        if wish == .free, Part(at) == .free { wish = .rest }
        return piece
    }

    /// Whether it is time to go elsewhere. The new place is reached exactly on a beat, with its first note at full strength.
    private func wanted() -> Turn? {
        let here = Part(at)
        func go(_ to: Int, over length: Int, on grid: Int) -> Turn? { (at + length) % grid == 0 ? Turn(to: to, length: length) : nil }
        // Always sung to the end, and it comes down on whatever is true by then.
        if here == .call { return Self.ground(wish) == at + 1 ? nil : go(Self.ground(wish), over: 1, on: 8) }
        let door = Self.door(wish)
        switch (here, wish) {
        // Round and round, each time over the seam of two phrases.
        case (.rest, .rest): return at + 8 == 192 ? Turn(to: 64, length: 8) : nil
        case (.looking, .looking): return at + 1 == 256 ? Turn(to: 192, length: 1) : nil
        case (.cleaning, .cleaning): return at + 1 == 576 ? Turn(to: 320, length: 1) : nil
        case (.waiting, .waiting): return at + 1 == 704 ? Turn(to: 576, length: 1) : nil
        case (.erasing, .erasing): return at + 1 == 1008 ? Turn(to: 880, length: 1) : nil
        case (.free, .rest): return nil
        // Whoever has pressed a button hears it at once, but no beat is broken.
        case (_, .cleaning), (_, .erasing): return go(door, over: 1, on: here.isLoud || here == .free ? 4 : 1)
        case (_, .free): return go(door, over: 1, on: 4)
        // A drop ends with its bar, and its echo is already in what follows.
        case (_, .waiting): return here.isLoud ? go(door, over: 1, on: Self.bar) : go(door, over: 8, on: 4)
        case (_, .looking): return go(door, over: 4, on: 4)
        case (_, .rest): return go(door, over: 8, on: here.isLoud ? 8 : 4)
        }
    }

    /// How loud the music is at a place. The drops are twelve decibels above the dark, too much beside somebody's work, so they give up some of it.
    public static func level(_ at: Int) -> Float {
        let db: Float = switch Part(at) {
        // The end of the light still rings in the first four bars.
        case .rest: at < 64 ? -4 * (1 - Float(at) / 64) : 0
        case .looking: -3
        case .call, .free: -4
        case .cleaning, .waiting, .erasing: -5
        }
        return pow(10, db / 20)
    }
}

/// Reads the music from its file a sixteenth at a time: as a whole it would take 59 MB of memory.
public final class MusicReader {
    public static let format = AVAudioFormat(standardFormatWithSampleRate: MusicWalk.rate, channels: 2)!
    /// Two, for the moments in which two places are heard.
    private var files: [(file: AVAudioFile, next: Int)]
    private let other = MusicReader.buffer()

    public static func buffer() -> AVAudioPCMBuffer { AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(MusicWalk.step))! }

    public init(_ url: URL) throws {
        files = try (0..<2).map { _ in (try AVAudioFile(forReading: url), 0) }
        guard files[0].file.processingFormat == Self.format, files[0].file.length == AVAudioFramePosition(MusicWalk.steps * MusicWalk.step) else { throw CocoaError(.fileReadCorruptFile) }
    }

    /// Fills the buffer with one piece, as loud as `from` at its beginning and `to` at its end.
    public func fill(_ buffer: AVAudioPCMBuffer, with piece: MusicWalk.Piece, from: Float, to: Float) throws {
        // Whoever has read up to here goes on: a jump within the file costs a little.
        let i = files[1].next == piece.at && files[0].next != piece.at ? 1 : 0
        try read(piece.at, i, into: buffer)
        shape(buffer, piece.at) { from + (to - from) * $0 }
        guard let over = piece.over else { return }
        try read(over.at, 1 - i, into: other)
        shape(other, over.at) { from + (to - from) * $0 }
        for c in 0..<2 {
            let a = buffer.floatChannelData![c], b = other.floatChannelData![c]
            // Two places that have nothing to do with each other are as loud together as each alone.
            for n in 0..<MusicWalk.step {
                let way = (over.from + (over.to - over.from) * Float(n) / Float(MusicWalk.step)) * .pi / 2
                a[n] = a[n] * cos(way) + b[n] * sin(way)
            }
        }
    }

    private func read(_ at: Int, _ i: Int, into buffer: AVAudioPCMBuffer) throws {
        let file = files[i].file, need = AVAudioFrameCount(MusicWalk.step)
        files[i].next = -1
        let start = AVAudioFramePosition(at * MusicWalk.step)
        if file.framePosition != start { file.framePosition = start }
        try file.read(into: buffer, frameCount: need)
        guard buffer.frameLength == need else { throw CocoaError(.fileReadCorruptFile) }
        files[i].next = (at + 1) % MusicWalk.steps
    }

    private func shape(_ buffer: AVAudioPCMBuffer, _ at: Int, _ loud: (Float) -> Float) {
        var a = MusicWalk.level(at) * loud(0)
        let b = MusicWalk.level((at + 1) % MusicWalk.steps) * loud(1)
        var slope = (b - a) / Float(MusicWalk.step)
        for c in 0..<2 {
            let x = buffer.floatChannelData![c], start = a
            vDSP_vrampmul(x, 1, &a, &slope, x, 1, vDSP_Length(MusicWalk.step))
            a = start
        }
    }
}

/// Whether anybody would hear it, and who else is heard.
public enum Loudspeaker {
    /// Whoever else plays something, or listens: then a call is on.
    public static func others() -> Set<pid_t> {
        let me = getpid()
        return Idle.sounding().subtracting([me, ProcessTable.responsible.map { $0(me) } ?? me])
    }
    /// Muted, or turned all the way down. Then the music need not be played at all.
    public static func isSilent() -> Bool {
        func read<T: BitwiseCopyable>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ start: T) -> T? {
            var a = AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain), value = start, size = UInt32(MemoryLayout<T>.size)
            return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr ? value : nil
        }
        guard let device = read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, AudioObjectID(0)), device != 0 else { return true }
        if read(device, kAudioDevicePropertyMute, kAudioObjectPropertyScopeOutput, UInt32(0)) == 1 { return true }
        return read(device, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioObjectPropertyScopeOutput, Float32(1)) == 0
    }
}
