import AVFAudio
import Foundation
import Testing
@testable import ChinniCore

@Suite struct MusicTests {
    private func play(_ walk: inout MusicWalk, _ n: Int) -> [MusicWalk.Piece] { (0..<n).map { _ in walk.next() } }
    /// Until a place is reached, counted in sixteenths.
    private func wait(_ walk: inout MusicWalk, for at: Int, most: Int = 400) -> Int? { (0..<most).first { _ in _ = walk.next(); return walk.at == at }.map { $0 + 1 } }

    @Test func darkGoesRoundUntilSomethingHappens() {
        var w = MusicWalk()
        let all = play(&w, 3000)
        #expect(all.allSatisfy { (64..<192).contains($0.at) })
        #expect(all.filter { $0.over?.from == 0 }.count == 3000 / 128)
    }

    @Test func cleaningIsCalledAtOnceAndFallsOnTheBeat() throws {
        for before in 0..<130 {
            var w = MusicWalk()
            _ = play(&w, before)
            w.want(.cleaning)
            // One sixteenth to go over, unless a seam is just being played, eight for the three notes.
            #expect(try #require(wait(&w, for: 320)) <= 17)
        }
    }

    @Test func dropEndsWithItsBar() throws {
        var w = MusicWalk(.cleaning)
        _ = play(&w, 8 + 5)
        #expect(w.at == 325)
        w.want(.waiting)
        let all = play(&w, 11)
        #expect(all.last?.at == 335 && all.last?.over?.at == 575 && w.at == 576)
        #expect(all.dropLast().allSatisfy { $0.over == nil })
    }

    @Test func longWorkStaysInItsDrop() {
        var w = MusicWalk(.cleaning), e = MusicWalk(.erasing)
        #expect(play(&w, 4000).dropFirst(8).allSatisfy { (320..<576).contains($0.at) })
        #expect(play(&e, 4000).dropFirst(8).allSatisfy { (768..<1008).contains($0.at) })
    }

    @Test func lightComesOnceAndRunsOutIntoTheDark() throws {
        var w = MusicWalk(.erasing)
        _ = play(&w, 50)
        w.want(.free)
        #expect(try #require(wait(&w, for: 1024)) <= 13)
        // The page is left in the middle of it.
        w.want(.rest)
        let all = play(&w, 2000)
        #expect(all.prefix(128).map(\.at) == Array(1024..<1152))
        #expect(all.dropFirst(128).prefix(64).map(\.at) == Array(0..<64))
        #expect(all.dropFirst(128).allSatisfy { $0.at < 192 })
    }

    /// The three notes come down on what is true by then, not on what was true when they began.
    @Test func quickErasingGoesStraightToTheLight() {
        var w = MusicWalk(.erasing)
        _ = play(&w, 3)
        w.want(.free)
        let all = play(&w, 6)
        #expect(all.map(\.at) == [763, 764, 765, 766, 767, 1024])
        #expect(all[4].over?.at == 1023)
    }

    @Test func leavingBeforeTheLightDoesNotLoseIt() {
        var w = MusicWalk(.free)
        w.want(.rest)
        w.begin()
        #expect(w.isAtCall && play(&w, 9).last?.at == 1024)
    }

    /// Every way from every place, whatever is wanted next: never out of the music, never off the beat.
    @Test func neverLosesItsWay() {
        var seed: UInt64 = 7
        func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) % n }
        for _ in 0..<300 {
            var w = MusicWalk(MusicMoment.allCases[random(6)])
            for _ in 0..<40 {
                w.want(MusicMoment.allCases[random(6)])
                for p in play(&w, random(60)) {
                    #expect((0..<MusicWalk.steps).contains(p.at))
                    if let o = p.over {
                        #expect((0..<MusicWalk.steps).contains(o.at) && o.from >= 0 && o.to <= 1 && o.from < o.to)
                        if o.to == 1 { #expect((p.at + 1) % 4 == 0 || MusicWalk.Part(p.at) != .cleaning && MusicWalk.Part(p.at) != .erasing) }
                    }
                }
            }
        }
    }

    private static let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/Music/Cubeam.m4a").standardizedFileURL

    /// A jump lands on its own frame, not on one beside it. Sample for sample it is never the same: AAC keeps no hiss, only how much of it there was,
    /// and the decoder makes it anew in every drum hit, also without any jump.
    @Test func jumpsLandExactly() throws {
        let steady = try MusicReader(Self.file), jumping = try MusicReader(Self.file), a = MusicReader.buffer(), b = MusicReader.buffer()
        for at in 0..<MusicWalk.steps {
            try steady.fill(a, with: .init(at: at), from: 1, to: 1)
            guard [0, 64, 312, 319, 575, 760, 1016, 1024, 1151].contains(at) else { continue }
            try jumping.fill(b, with: .init(at: at), from: 1, to: 1)
            for c in 0..<2 {
                let x = a.floatChannelData![c], y = b.floatChannelData![c], inner = 8..<MusicWalk.step - 8
                func off(by shift: Int) -> Float { inner.reduce(0) { let d = x[$1 + shift] - y[$1]; return $0 + d * d } }
                let here = off(by: 0)
                #expect((-8...8).allSatisfy { $0 == 0 || off(by: $0) > 2 * here })
                #expect(here < 0.02 * inner.reduce(0) { $0 + x[$1] * x[$1] })
            }
        }
    }

    /// A whole clean-up as it is heard. `CHINNI_MUSIC_FILE=/path.wav` keeps it.
    @Test func wholeCleanUpHasNoClicks() throws {
        let reader = try MusicReader(Self.file), buffer = MusicReader.buffer()
        let kept = ProcessInfo.processInfo.environment["CHINNI_MUSIC_FILE"].map { URL(filePath: $0) }
        let out = try kept.map { try AVAudioFile(forWriting: $0, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: MusicWalk.rate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 24], commonFormat: .pcmFormatFloat32, interleaved: false) }
        var w = MusicWalk(), last: [Float] = [0, 0], inside: Float = 0, seams: Float = 0, peak: Float = 0
        for (moment, seconds) in [(MusicMoment.rest, 10.0), (.looking, 6), (.rest, 5), (.cleaning, 7), (.waiting, 7), (.erasing, 5), (.free, 26)] {
            w.want(moment)
            for _ in 0..<Int(seconds * MusicWalk.rate / Double(MusicWalk.step)) {
                try reader.fill(buffer, with: w.next(), from: 0.5625, to: 0.5625)
                for c in 0..<2 {
                    let x = buffer.floatChannelData![c]
                    seams = max(seams, abs(x[0] - last[c]))
                    for n in 1..<MusicWalk.step { inside = max(inside, abs(x[n] - x[n - 1])); peak = max(peak, abs(x[n])) }
                    last[c] = x[MusicWalk.step - 1]
                }
                try out?.write(from: buffer)
            }
        }
        #expect(seams <= inside && peak < 0.9)
    }
}
