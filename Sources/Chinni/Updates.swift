import ChinniCore
import Sparkle
import SwiftUI

/// Looks for a new version when the app opens. Nothing is downloaded until the person agrees.
/// Sparkle does the checking, the signature and the swap; this class only turns its steps into something to show.
@MainActor @Observable
final class Updates: NSObject {
    enum Stage: Equatable {
        case idle, checking, upToDate, available, downloading(Double), installing, failed(String)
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
    @ObservationIgnored private var expected: UInt64 = 0
    @ObservationIgnored private var received: UInt64 = 0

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
        stage = .downloading(0)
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
        case 1003, 1005, 4001, 4012: return tr("Çinni özi turgan joyda yangilana olmaydi. Uni Applications papkasiga köçirib, qayta oçing.")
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
        stage = switch name {
        case "downloading": .downloading(0.62)
        case "installing": .installing
        case "uptodate": .upToDate
        case "failed": .failed("Internetga ulanib bölmadi. Keyinroq yana urinib köring.")
        default: .available
        }
        isShown = name != "note"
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
        expected = 0
        received = 0
        stage = .downloading(0)
    }
    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) { expected = length }
    func showDownloadDidReceiveData(ofLength length: UInt64) {
        received += length
        stage = .downloading(expected == 0 ? 0 : min(1, Double(received) / Double(expected)))
    }
    func showDownloadDidStartExtractingUpdate() {
        stop = nil
        stage = .installing
    }
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        stage = .installing
        Task {
            try? await Task.sleep(for: .seconds(0.8))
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
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false

    var body: some View {
        let mark = palette.mark(scheme)
        Button(action: open) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("Çinni \(version) çiqdi")).font(.ui(12, .semibold)).foregroundStyle(mark)
                Text(tr("Nima yangiligini körib, xohlasangiz yangilang"))
                    .font(.ui(11))
                    .foregroundStyle(.secondary)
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
            Text(title).display(24)
            Text(detail).font(.ui(13)).foregroundStyle(.secondary).padding(.top, 6)
                .fixedSize(horizontal: false, vertical: true)
            switch updates.stage {
            case .available where !updates.notes.isEmpty: notes.padding(.top, 18)
            case .downloading(let done): ProgressLine(done: done).padding(.top, 22)
            case .checking, .installing: ProgressLine(done: nil).padding(.top, 22)
            default: EmptyView()
            }
            buttons.padding(.top, 24)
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
        case .available: tr("Çinni \(updates.version) çiqdi")
        case .downloading: tr("Yuklanmoqda")
        case .installing: tr("Örnatilmoqda")
        case .failed: tr("Yangilanmadi")
        }
    }
    private var detail: String {
        switch updates.stage {
        case .idle, .checking: tr("Bir neça soniya")
        case .upToDate: tr("Çinni \(Updates.current)")
        case .available: tr("Sizda \(Updates.current). Yangilaş ixtiyoriy.")
        case .downloading: tr("Çinni \(updates.version)")
        case .installing: tr("Ilova özi yopilib, yangi versiyada qayta oçiladi.")
        case .failed(let why): why
        }
    }

    private var notes: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(updates.notes, id: \.self) { note in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle().fill(.secondary).frame(width: 4, height: 4).offset(y: -3)
                        Text(note).font(.ui(13)).fixedSize(horizontal: false, vertical: true)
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
                Button(tr("Bu versiya kerak emas")) { updates.skip() }
                    .buttonStyle(.plain).font(.ui(12)).foregroundStyle(.secondary)
                Spacer()
                Button(tr("Keyinroq")) { updates.close() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(tr("Yangilaş")) { updates.install() }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
            case .idle, .checking, .downloading:
                Spacer()
                Button(tr("Bekor qiliş")) { updates.close() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
            case .installing:
                EmptyView()
            case .upToDate, .failed:
                Spacer()
                Button(tr("Yopiş")) { updates.close() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
            }
        }
    }
}

/// The same thin line as the disk meter. Without a value it shimmers.
private struct ProgressLine: View {
    let done: Double?
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(.primary.opacity(0.10))
                .overlay(alignment: .leading) {
                    if let done {
                        Capsule().fill(palette.mark(scheme)).frame(width: geo.size.width * done)
                            .animation(.easeOut(duration: 0.25), value: done)
                    } else {
                        TimelineView(.animation(paused: still)) { t in
                            let x = still ? 0.5 : (sin(t.date.timeIntervalSinceReferenceDate * 2.4) + 1) / 2
                            Capsule().fill(palette.mark(scheme)).frame(width: geo.size.width * 0.28)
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
