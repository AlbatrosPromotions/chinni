import AppKit
import AVFAudio
import ChinniCore
import Observation
import SwiftUI

/// The music of Cubeam. It follows what the app is doing, and is heard only by somebody who is here: with the app in front, its window seen and a hand on the Mac now and then.
/// Where another app plays something or a call is on, it waits.
@MainActor @Observable
final class Music {
    static let shared = Music()
    private static let off = "music.off", level = "music.level"
    /// The eye rests on a list for a while, but music for an empty chair only keeps the Mac awake.
    private static let patience = 60.0

    var isOn = !UserDefaults.standard.bool(forKey: off) { didSet { UserDefaults.standard.set(!isOn, forKey: Self.off); settle() } }
    /// 0…1, as the slider has it.
    var level = UserDefaults.standard.object(forKey: level) as? Double ?? 0.75 { didSet { UserDefaults.standard.set(level, forKey: Self.level); settle() } }
    /// Somebody else is to be heard now.
    private(set) var isWaiting = false

    @ObservationIgnored private var moment: MusicMoment?
    /// The light is for one clean-up: coming back to a page that still says so does not earn it twice.
    @ObservationIgnored private var isLit = false
    @ObservationIgnored private var isAlone = false
    @ObservationIgnored private var isAway = false
    @ObservationIgnored private var changed = 0.0
    @ObservationIgnored private var watch: Task<Void, Never>?
    @ObservationIgnored private let player = MusicPlayer()

    private init() {
        for name in [NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification, NSWindow.didChangeOcclusionStateNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.settle() } }
        }
    }

    /// nil where there is to be none.
    func follow(_ moment: MusicMoment?) {
        switch moment {
        case .looking, .cleaning, .erasing: isLit = false
        case .free where isLit: return follow(.rest)
        case .free: isLit = true
        default: break
        }
        self.moment = moment
        // Whoever has only watched the erasing is there to hear how it ends.
        (changed, isAway) = (ProcessInfo.processInfo.systemUptime, false)
        player.follow(moment ?? .rest)
        settle()
    }

    private var isHere: Bool {
        #if DEBUG
        // A test copy is never in front.
        if StayBehind.isOn { return MusicPlayer.isMute }
        #endif
        return NSApp.isActive && NSApp.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) }
    }

    private func settle() {
        let wanted = isOn && level > 0 && moment != nil && isHere
        if wanted, watch == nil { watch = Task { [weak self] in while !Task.isCancelled, let self { await self.look(); try? await Task.sleep(for: .seconds(2), tolerance: .seconds(0.3)) } } }
        if !wanted {
            watch?.cancel()
            watch = nil
            (isAlone, isAway) = (false, false)
        }
        // Work is worth hearing also while nobody touches anything.
        let isWork = [.looking, .cleaning, .erasing].contains(moment)
        let plays = wanted && isAlone && (!isAway || isWork)
        // As it is heard, not as it is reckoned: half way up is about half as loud.
        player.play(plays ? Float(level * level) : 0, leaving: !wanted ? 0.5 : 2.5)
    }

    /// Asked every two seconds, and only while there is something to play.
    private func look() async {
        let (others, isSilent) = await Task.detached(priority: .utility) { (Loudspeaker.others(), Loudspeaker.isSilent()) }.value
        guard !Task.isCancelled else { return }
        let wasAlone = isAlone, isBusy = !others.isEmpty || NSWorkspace.shared.isVoiceOverEnabled
        // A short ping from a messenger does not stop what is being played.
        isAlone = !isSilent && (!isBusy || wasAlone && !hadOthers)
        hadOthers = isBusy
        if isWaiting != (isBusy && !isAlone) { isWaiting.toggle() }
        let wasAway = isAway
        isAway = min(ProcessInfo.processInfo.systemUptime - changed, CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .init(rawValue: ~0)!)) > Self.patience
        #if DEBUG
        if MusicPlayer.isMute, wasAlone != isAlone || wasAway != isAway { MusicPlayer.say("alone: \(isAlone), others: \(others), silent: \(isSilent), away: \(isAway)") }
        #endif
        settle()
    }
    @ObservationIgnored private var hadOthers = false
}

extension AppModel {
    /// What the music tells of now. The page decides, and where it has nothing to say, whatever is being cleaned elsewhere.
    var moment: MusicMoment? {
        let model: SectionModel, stage: CubeStage
        switch page {
        // Nobody is greeted with music: here there is no button yet to turn it off.
        case .welcome: return nil
        case .home: (model, stage) = (self[.home], cubeStage)
        case .part(let p): (model, stage) = (main(p), self.stage(p))
        case .search, .assistant, .history:
            model = self[current]
            stage = work(of: model) ?? (model.phase == .scanning ? .scanning : .found)
        }
        switch stage {
        case .scanning: return .looking
        case .cleaning: return .cleaning
        case .erasing: return .erasing
        case .asking: return .waiting
        case .trash: return model.outcome.removed.isEmpty ? .rest : .waiting
        // The light is for room that macOS really counts, as the words are.
        case .free: return model.outcome.room.map { $0.after > $0.before } == true ? .free : .rest
        case .start, .found:
            if sections.values.contains(where: { $0.phase == .cleaning }) { return .cleaning }
            return sections.values.contains(where: \.isErasing) ? .erasing : .rest
        }
    }
}

struct FollowedByMusic: ViewModifier {
    @Environment(AppModel.self) private var app
    func body(content: Content) -> some View {
        content.onChange(of: app.moment, initial: true) { Music.shared.follow(app.moment) }
    }
}

/// Plays it, on a queue of its own. Without anything to play the loudspeaker is let go of, so that the Mac can sleep.
final class MusicPlayer: @unchecked Sendable {
    /// Pieces that lie ready, a little under half a second.
    private static let ahead = 3
    private static let piece = Double(MusicWalk.step) / MusicWalk.rate

    // All of it belongs to the queue.
    private let queue = DispatchQueue(label: "music", qos: .userInitiated)
    private var walk = MusicWalk(), reader: MusicReader?
    private var engine: AVAudioEngine?, node = AVAudioPlayerNode()
    private var buffers: [AVAudioPCMBuffer] = [], turn = 0, waiting = 0
    /// Goes up when the loudspeaker is let go of: what the old one still has to say does not count.
    private var life = 0
    private var loud: Float = 0, aim: Float = 0, pace: Float = 0
    private var observer: (any NSObjectProtocol)?
    private var failures = 0
    private var isBroken: Bool { failures > 2 }

    #if DEBUG
    /// `CHINNI_MUSIC=mute`: everything works, and nothing is heard. Without it a debug build has no music at all.
    static let isMute = ProcessInfo.processInfo.environment["CHINNI_MUSIC"] == "mute"
    fileprivate static func say(_ s: String) { FileHandle.standardError.write(Data("Music \(String(format: "%.1f", ProcessInfo.processInfo.systemUptime)): \(s)\n".utf8)) }
    #endif

    /// Told once for each change: the light would begin again if it were asked for again.
    func follow(_ moment: MusicMoment) {
        // What nobody could hear counts only as long as it is true.
        queue.async { [self] in if engine == nil { walk = MusicWalk(moment) } else { walk.want(moment) } }
    }

    func play(_ loud: Float, leaving seconds: Double) {
        queue.async { [self] in
            let goal = isBroken ? 0 : loud
            guard goal != aim else { return }
            pace = abs(goal - self.loud) / Float(max(1, (goal > 0 ? 1 : seconds) / Self.piece))
            aim = goal
            if aim > 0, engine == nil { begin() }
        }
    }

    private func begin() {
        do {
            if reader == nil {
                guard let url = Self.file else { throw CocoaError(.fileNoSuchFile) }
                reader = try MusicReader(url)
                buffers = (0...Self.ahead).map { _ in MusicReader.buffer() }
            }
            let engine = AVAudioEngine()
            node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: MusicReader.format)
            #if DEBUG
            if Self.isMute { engine.mainMixerNode.outputVolume = 0 }
            #endif
            // Nobody waits for a sound of this kind, so the Mac is woken for it a quarter as often.
            if let unit = engine.outputNode.audioUnit {
                var frames: UInt32 = 2048
                AudioUnitSetProperty(unit, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &frames, UInt32(MemoryLayout<UInt32>.size))
            }
            // Headphones were put on or taken off.
            observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
                guard let self else { return }
                queue.async { self.changeOver() }
            }
            walk.begin()
            #if DEBUG
            if Self.isMute { Self.say("begins at bar \(Double(walk.at) / 16)") }
            #endif
            loud = walk.isAtCall ? aim : 0
            self.engine = engine
            try engine.start()
            feed()
            node.play()
        } catch {
            // Asked again in two seconds, but not for ever.
            failures += 1
            aim = 0
            end()
        }
    }

    private func end() {
        life += 1
        #if DEBUG
        if Self.isMute { Self.say("ends") }
        #endif
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        node.stop()
        engine?.stop()
        engine = nil
        waiting = 0
        loud = 0
    }

    private func changeOver() {
        guard engine != nil else { return }
        end()
        if aim > 0 { begin() }
    }

    private func feed() {
        guard engine != nil, let reader else { return }
        while waiting < Self.ahead {
            if loud == 0, aim == 0 {
                if waiting == 0 { end() }
                return
            }
            let next = loud < aim ? min(aim, loud + pace) : max(aim, loud - pace), buffer = buffers[turn], life = life
            turn = (turn + 1) % buffers.count
            let piece = walk.next()
            #if DEBUG
            if Self.isMute, let over = piece.over, over.from == 0 { Self.say("bar \(Double(piece.at) / 16) to \(Double(over.at) / 16), loudness \(loud)") }
            #endif
            do { try reader.fill(buffer, with: piece, from: loud, to: next) } catch {
                failures += 1
                aim = 0
                return end()
            }
            loud = next
            waiting += 1
            node.scheduleBuffer(buffer, completionCallbackType: .dataConsumed) { [weak self] _ in
                guard let self else { return }
                queue.async {
                    guard self.life == life else { return }
                    self.waiting -= 1
                    self.feed()
                }
            }
        }
    }

    private static var file: URL? {
        if let url = Bundle.main.url(forResource: "Cubeam", withExtension: "m4a") { return url }
        #if DEBUG
        return URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Resources/Music/Cubeam.m4a").standardizedFileURL
        #else
        return nil
        #endif
    }
}

/// On and off, in the corner of "Umumiy": whoever does not want to hear it must not have to look for this.
struct MusicButton: View {
    @State private var music = Music.shared
    @State private var hovering = false
    var body: some View {
        let says = music.isOn ? tr("Musiqani töxtatiş") : tr("Musiqani yoqiş")
        Button { music.isOn.toggle() } label: {
            Image(systemName: music.isOn ? "speaker.wave.2" : "speaker.slash")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 22)
                .background(.primary.opacity(hovering ? 0.09 : 0.05), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(music.isOn && music.isWaiting ? says + "\n" + tr("Boşqa ilovada ovoz bor, musiqa kutib turibdi") : says)
        .accessibilityLabel(tr("Musiqa"))
        .accessibilityValue(music.isOn ? tr("Yoqilgan") : tr("Öçiq"))
    }
}
