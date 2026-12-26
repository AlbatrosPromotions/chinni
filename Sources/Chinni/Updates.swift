import ChinniCore
import Sparkle
import SwiftUI

/// Looks for a new version when the app opens. Nothing is downloaded until the person agrees.
/// Sparkle does the checking, the signature and the swap; this class only turns its steps into something to show.
@MainActor @Observable
final class Updates: NSObject {
    enum Stage: Equatable {
        case idle, checking, upToDate, available, downloading, verifying(Double), waiting, installing, failed(String)
    }

    private(set) var stage = Stage.idle
    private(set) var version = ""
    private(set) var notes: [String] = []
    var isShown = false
    /// Restarting must never cut a clean-up short.
    @ObservationIgnored var isAppBusy: () -> Bool = { false }

    @ObservationIgnored private var updater: SPUUpdater?
    @ObservationIgnored private var answer: ((SPUUserUpdateChoice) -> Void)?
    @ObservationIgnored private var stop: (() -> Void)?
    /// Changes thousands of times a second, so the window looks at it a few times a second instead of following it.
    @ObservationIgnored private(set) var pace = DownloadPace(at: now)
    /// Bytes, as the list of versions promises.
    private(set) var size: Int64 = 0
    /// Goes on while the clock on the wall is being set.
    static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.3.0" }
    var isWaiting: Bool { stage == .available }

    func start() {
        // A bare debug binary, or a build made without the public key, has nothing to update from.
        guard updater == nil, let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String, !key.isEmpty else { return }
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
        updater.userAgentString = "Chinni/\(Self.current)"
        do { try updater.start() } catch { return NSLog("Chinni updater: \(error)") }
        self.updater = updater
        if updater.automaticallyChecksForUpdates { updater.checkForUpdatesInBackground() }
    }

    var canCheck: Bool { updater != nil }

    func check() {
        isShown = true
        if stage != .available { updater?.checkForUpdates() }
    }
    func install() {
        pace = DownloadPace(total: size, at: Self.now)
        stage = .downloading
        reply(.install)
    }
    func skip() {
        close()
        reply(.skip)
    }
    /// Closes the window. A found update stays in the sidebar.
    func close() {
        isShown = false
        stop?()
        stop = nil
        if stage != .available { stage = .idle }
    }

    private func reply(_ choice: SPUUserUpdateChoice) {
        let answer = answer
        self.answer = nil
        if choice != .install { stage = .idle }
        answer?(choice)
    }

    private static func explain(_ error: Error) -> String {
        let e = error as NSError
        guard e.domain == SUSparkleErrorDomain else { return tr("Yangilab bölmadi. Hozirgi versiya joyida turibdi.") }
        switch Int32(e.code) {
        case 1003, 1005, 4001, 4012: return tr("Cubeam özi turgan joyda yangilana olmaydi. Uni Applications papkasiga köçirib, qayta oçing.")
        case 1000, 1002, 2001: return tr("Internetga ulanib bölmadi. Keyinroq yana urinib köring.")
        case 3000, 3001, 3002: return tr("Yuklangan faylning imzosi tasdiqlanmadi, şuning uçun u örnatilmadi. Hozirgi versiya joyida turibdi.")
        default: return tr("Yangilab bölmadi. Hozirgi versiya joyida turibdi.")
        }
    }

    #if DEBUG
    /// `CHINNI_UPDATE=available` shows a stage without a server.
    func pretend(_ name: String) {
        guard name != "install" else { return }
        version = "0.4.0"
        notes = ["Disk tölib borayotganini oldindan aytadi", "Katta fayllar röyxati ikki barobar tez oçiladi", "Kiçik xatolar tuzatildi"]
        // `CHINNI_NOTES=docs/releases/0.6.0` shows what the next version will really say.
        if let file = ProcessInfo.processInfo.environment["CHINNI_NOTES"], let text = try? String(contentsOfFile: file + (Language.current == .uz ? "" : ".\(Language.current.rawValue)") + ".txt", encoding: .utf8) {
            version = (file as NSString).lastPathComponent
            notes = text.split(whereSeparator: \.isNewline).map(String.init)
        }
        size = 18_947_000
        pace = DownloadPace(total: size, at: Self.now)
        stage = switch name {
        case "downloading", "silent": .downloading
        case "verifying": .verifying(0.7)
        case "waiting": .waiting
        case "installing": .installing
        case "uptodate": .upToDate
        case "failed": .failed("Internetga ulanib bölmadi. Keyinroq yana urinib köring.")
        default: .available
        }
        isShown = name != "note"
        guard stage == .downloading else { return pace.add(size, at: Self.now) }
        Task {
            while pace.received < size {
                try? await Task.sleep(for: .seconds(0.05))
                if name == "silent", pace.received > size / 3 { return }
                pace.add(min(size - pace.received, .random(in: 40_000...160_000)), at: Self.now)
            }
            for i in 0...20 { stage = .verifying(Double(i) / 20); try? await Task.sleep(for: .seconds(0.1)) }
            stage = .installing
        }
    }
    #endif
}

extension Updates: SPUUserDriver {
    // Info.plist already answers this, so Sparkle does not ask.
    func show(_ request: SPUUpdatePermissionRequest) async -> SUUpdatePermissionResponse {
        SUUpdatePermissionResponse(automaticUpdateChecks: true, sendSystemProfile: false)
    }
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        stage = .checking
        stop = cancellation
    }
    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        stop = nil
        answer = reply
        version = item.displayVersionString
        size = Int64(clamping: item.contentLength)
        // Uzbek is the ordinary description, which versions before the languages also show.
        let translated = item.propertiesDictionary["notes-\(Language.current.rawValue)"] as? String
        notes = (translated ?? item.itemDescription ?? "").split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-• ").union(.whitespaces)) }.filter { !$0.isEmpty }
        stage = .available
        #if DEBUG
        // The update test has nobody to press the button.
        if ProcessInfo.processInfo.environment["CHINNI_UPDATE"] == "install" {
            isShown = true
            Task { try? await Task.sleep(for: .seconds(1.5)); install() }
        }
        #endif
    }
    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}
    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
        stop = nil
        stage = .upToDate
        acknowledgement()
    }
    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
        stop = nil
        NSLog("Chinni updater: \(error)")
        stage = .failed(Self.explain(error))
        isShown = true
        acknowledgement()
    }
    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        stop = cancellation
        pace = DownloadPace(total: size, at: Self.now)
        stage = .downloading
    }
    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) { pace.expect(Int64(clamping: length)) }
    func showDownloadDidReceiveData(ofLength length: UInt64) { pace.add(Int64(clamping: length), at: Self.now) }
    func showDownloadDidStartExtractingUpdate() {
        stop = nil
        stage = .verifying(0)
    }
    func showExtractionReceivedProgress(_ progress: Double) { stage = .verifying(min(1, max(0, progress))) }
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        Task {
            // Said aloud, or the window would look stuck.
            while isAppBusy() {
                if stage != .waiting { stage = .waiting }
                try? await Task.sleep(for: .seconds(0.5))
            }
            stage = .installing
            try? await Task.sleep(for: .seconds(1.2))
            // macOS refuses to quit an app while a sheet is open.
            isShown = false
            try? await Task.sleep(for: .seconds(0.5))
            while isAppBusy() { try? await Task.sleep(for: .seconds(0.5)) }
            reply(.install)
        }
    }
    func showInstallingUpdate(withApplicationTerminated terminated: Bool, retryTerminatingApplication retry: @escaping () -> Void) {}
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }
    func showUpdateInFocus() { isShown = true }
    func dismissUpdateInstallation() {
        answer = nil
        stop = nil
        switch stage {
        case .upToDate, .failed: break // Still being read.
        default:
            stage = .idle
            isShown = false
        }
    }
}

// MARK: Views

/// The quiet notice in the sidebar.
struct UpdateNote: View {
    let version: String
    let open: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false

    var body: some View {
        let mark = Palette.mark(scheme)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("Cubeam \(version) çiqdi")).font(.ui(.note, .semibold)).foregroundStyle(mark)
                Text(tr("Nima yangiligini körib, xohlasangiz yangilang"))
                    .font(.ui(.small))
                    .foregroundStyle(.soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(mark.opacity(hovering ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .padding(.bottom, 10)
    }
}

struct UpdateSheet: View {
    @Environment(Updates.self) private var updates

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).display(.medium)
            Text(detail).font(.ui(.body)).foregroundStyle(.soft).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            switch updates.stage {
            case .available where !updates.notes.isEmpty: notes.padding(.top, 18)
            case .checking: ProgressLine(done: nil).padding(.top, 22)
            case .downloading, .verifying, .waiting, .installing: UpdateProgress().padding(.top, 22)
            default: EmptyView()
            }
            buttons.frame(minHeight: 34).padding(.top, 24)
        }
        .padding(28)
        .frame(width: 480, alignment: .leading)
        .interactiveDismissDisabled()
        .animation(.easeOut(duration: 0.2), value: updates.stage)
    }

    private var title: String {
        switch updates.stage {
        case .idle, .checking: tr("Yangi versiya qidirilmoqda")
        case .upToDate: tr("Sizda eng yangi versiya")
        case .available: tr("Cubeam \(updates.version) çiqdi")
        case .downloading: tr("Yuklanmoqda")
        case .verifying: tr("Fayl tekşirilmoqda")
        case .waiting: tr("Tozalaş tugaşi kutilmoqda")
        case .installing: tr("Örnatilmoqda")
        case .failed: tr("Yangilanmadi")
        }
    }
    private var detail: String {
        switch updates.stage {
        case .idle, .checking: tr("Bir neça soniya")
        case .upToDate: tr("Cubeam \(Updates.current)")
        case .available: tr("Sizda \(Updates.current). Yangilaş ixtiyoriy.") + (updates.size > 0 ? " " + tr("Yuklanadigan hajm: \(Format.size(updates.size)).") : "")
        case .downloading: tr("Cubeam \(updates.version)")
        case .verifying: tr("Fayl butunligi va imzosi tekşirilib, oçilmoqda.")
        case .waiting: tr("Tozalaş tugaşi bilan yangi versiya özi örnatiladi.")
        case .installing: tr("Ilova özi yopilib, yangi versiyada qayta oçiladi.")
        case .failed(let why): why
        }
    }

    private var notes: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(updates.notes, id: \.self) { note in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(.soft).frame(width: 4, height: 4).offset(y: -3)
                        Text(note).font(.ui(.body)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: 290)
        .fixedSize(horizontal: false, vertical: true)
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder private var buttons: some View {
        HStack(spacing: 12) {
            switch updates.stage {
            case .available:
                VStack(alignment: .leading, spacing: 1) {
                    Button(tr("Bu versiyani ötkazib yuboriş")) { updates.skip() }.buttonStyle(.words).font(.ui(.note))
                    Text(tr("Keyingisi çiqqunça taklif qilinmaydi")).font(.ui(.small)).foregroundStyle(.soft)
                }
                Spacer()
                Button(tr("Keyinroq")) { updates.close() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(tr("Yangilaş")) { updates.install() }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
            case .idle, .checking, .downloading:
                Spacer()
                Button(tr("Bekor qiliş")) { updates.close() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
            case .verifying, .waiting, .installing:
                EmptyView()
            case .upToDate, .failed:
                Spacer()
                Button(tr("Yopiş")) { updates.close() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
            }
        }
    }
}

/// From the first byte to the restart: how much has come, how fast, how long still, and which step it is on.
/// One layout for all the steps, so that nothing jumps when one follows another.
private struct UpdateProgress: View {
    @Environment(Updates.self) private var updates

    var body: some View {
        // Also moves on when nothing arrives: that is when the speed has to go away.
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let now = Updates.now, pace = updates.pace, line = line(pace)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    amount(pace)
                    Spacer(minLength: 12)
                    // The line then counts the checking, which has nothing to do with the megabytes beside it.
                    if updates.stage == .downloading, let line { Text(line.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .down).locale(Format.locale))).font(.ui(.body, .medium)).foregroundStyle(.soft) }
                }
                ProgressLine(done: line).padding(.top, 10)
                HStack {
                    Text(left(pace, now)).lineLimit(1)
                    Spacer(minLength: 12)
                    Text(right(pace, now)).lineLimit(1)
                }
                .font(.ui(.note)).foregroundStyle(.soft).frame(height: 16).padding(.top, 9)
            }
            .monospacedDigit()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.updatesFrequently)
        }
        UpdateSteps(current: step).padding(.top, 20)
    }

    private var step: Int {
        switch updates.stage {
        case .downloading: 0
        case .verifying: 1
        default: 2
        }
    }
    private func line(_ pace: DownloadPace) -> Double? {
        switch updates.stage {
        // An empty line looks broken while the server is still being reached.
        case .downloading: pace.received == 0 ? nil : pace.done
        case .verifying(let done): done
        default: nil
        }
    }
    private func amount(_ pace: DownloadPace) -> some View {
        let p = Format.progress(pace.received, of: updates.stage == .downloading ? pace.total : nil)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(p.done).display(.large)
            Text(p.rest).font(.ui(.strong, .medium)).foregroundStyle(.soft)
        }
    }
    private func left(_ pace: DownloadPace, _ now: TimeInterval) -> String {
        guard updates.stage == .downloading else { return tr("Yuklab bölindi") }
        if pace.isSilent(at: now) { return tr("Internetdan javob kutilmoqda") }
        if pace.received == 0 { return tr("Ulanmoqda") }
        guard let speed = pace.speed(at: now) else { return "" }
        let rate = Format.rate(speed)
        return "\(rate.number)\u{00A0}\(rate.unit)"
    }
    private func right(_ pace: DownloadPace, _ now: TimeInterval) -> String {
        guard updates.stage == .downloading, let s = pace.secondsLeft(at: now) else { return "" }
        return s < 60 ? tr("\(s) soniya qoldi") : tr("\(Int((Double(s) / 60).rounded(.up))) daqiqa qoldi")
    }
}

private struct UpdateSteps: View {
    let current: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 10) {
            step(0, tr("Yuklaş"))
            thread(before: 1)
            step(1, tr("Faylni tekşiriş"))
            thread(before: 2)
            step(2, tr("Örnatiş"))
        }
        .accessibilityElement(children: .combine)
    }

    private func step(_ n: Int, _ name: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: n < current ? "checkmark.circle.fill" : n == current ? "circle.inset.filled" : "circle")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(n <= current ? AnyShapeStyle(Palette.mark(scheme)) : AnyShapeStyle(.faint))
                .contentTransition(.symbolEffect(.replace))
            Text(name).font(.ui(.note, n == current ? .semibold : .regular)).foregroundStyle(n == current ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(n == current ? .isSelected : [])
    }
    private func thread(before n: Int) -> some View {
        Capsule().fill(n <= current ? AnyShapeStyle(Palette.mark(scheme).opacity(0.6)) : AnyShapeStyle(.quaternary)).frame(height: 1)
    }
}

/// The same thin line as the disk meter. Without a value it shimmers.
struct ProgressLine: View {
    let done: Double?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(.primary.opacity(0.10))
                .overlay(alignment: .leading) {
                    if let done {
                        Capsule().fill(Palette.mark(scheme)).frame(width: geo.size.width * done)
                            .animation(.easeOut(duration: 0.25), value: done)
                    } else {
                        TimelineView(.animation(paused: still)) { t in
                            let x = still ? 0.5 : (sin(t.date.timeIntervalSinceReferenceDate * 2.4) + 1) / 2
                            Capsule().fill(Palette.mark(scheme)).frame(width: geo.size.width * 0.28)
                                .offset(x: geo.size.width * 0.72 * x)
                        }
                    }
                }
                .clipShape(Capsule())
        }
        .frame(height: 5)
        .accessibilityElement()
        .accessibilityLabel(done.map { tr("\(Int($0 * 100)) foiz") } ?? tr("Kuting"))
    }
}
