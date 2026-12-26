import ChinniCore
import SwiftUI

/// "Umumiy": the cube is the menu, the figure above it says what can go, and one button below does the next thing.
struct CubeHome: View {
    @Environment(AppModel.self) private var app
    @Environment(Updates.self) private var updates
    @State private var hand = CubeHand()
    /// Under the pointer. The cube and the names each tell of themselves, and neither may wipe out what the other said.
    @State private var overCube: CubePart?
    @State private var overName: CubePart?
    /// Where the arrow keys are.
    @State private var key: CubePart?
    @FocusState private var hasKeys: Bool
    @State private var isConfirming = false
    @State private var showsFailures = false
    @AppStorage(AccessNote.hidden) private var noteIsHidden = false

    var body: some View {
        // What is moved or erased is counted by the work itself, so the screen asks it a few times a second.
        let isCounting = [.cleaning, .erasing].contains(app.cubeStage)
        TimelineView(.animation(minimumInterval: 0.2, paused: !isCounting)) { _ in
            GeometryReader { geo in page(CubeLayout(geo.size)) }
        }
        .ignoresSafeArea()
        .focusable()
        .focusEffectDisabled()
        .focused($hasKeys)
        .onKeyPress(keys: [.downArrow, .rightArrow], phases: [.down, .repeat]) { _ in walk(1) }
        .onKeyPress(keys: [.upArrow, .leftArrow], phases: [.down, .repeat]) { _ in walk(-1) }
        .onKeyPress(keys: [.space, .return], phases: .down) { _ in
            guard let key else { return .ignored }
            open(key)
            return .handled
        }
        .onKeyPress(.escape) {
            guard key != nil else { return .ignored }
            key = nil
            return .handled
        }
        .onAppear { hasKeys = true }
        .confirmClean(isPresented: $isConfirming, section: .home)
        .sheet(isPresented: $showsFailures) {
            let failures = app[.home].outcome.failures
            FailureSheet(failures: failures, retry: failures.contains(where: \.canRetry) ? { showsFailures = false; app.retry(.home) } : nil) { showsFailures = false }
                .presentationBackground(.dialog)
        }
    }

    private func page(_ at: CubeLayout) -> some View {
        let facts = app.cube, stage = app.cubeStage, spots = CubeBody.labels(facts, in: CubeCamera(size: at.size)), lit = key ?? overName ?? overCube
        return ZStack {
            CubeView(facts: facts, hover: lit, hand: hand) { p in menu(p).map(open) }
                .accessibilityHidden(true)
                .onContinuousHover { phase in
                    if case .active(let p) = phase { point(hand.point(at: p)) } else { point(hand.point(at: nil)) }
                }
            names(facts, spots, lit, at)
                .opacity(stage == .asking ? 0 : 1)
                .allowsHitTesting(stage != .asking)
                .accessibilityHidden(stage == .asking)
            CubeTitle(stage: stage, lit: lit, showFailures: { showsFailures = true })
                .frame(width: min(620, at.size.width - 360))
                .position(x: at.middle, y: at.title)
            Group {
                CubeFoot(stage: stage, at: at, confirm: { isConfirming = true })
                corners(at)
            }
            .environment(\.isByTheCube, true)
        }
        .animation(.easeInOut(duration: 0.3), value: stage)
    }

    private func names(_ facts: CubeFacts, _ spots: [CubePart: CGPoint], _ lit: CubePart?, _ at: CubeLayout) -> some View {
        ForEach(app.cubeMenu, id: \.self) { p in
            let spot = spots[p] ?? .zero, side = p.nameSide
            Color.clear
                .frame(width: 0, height: 0)
                .overlay(alignment: side.alignment) {
                    CubeName(part: p, figure: app.figure(p), isLit: lit == p, isKeyed: key == p && hasKeys, onBlue: p == .disk && facts.full >= 0.4) { open(p) }
                        .fixedSize()
                        .onHover { isOver in
                            if isOver { overName = p; key = nil } else if overName == p { overName = nil }
                        }
                }
                .position(x: spot.x + side.shift.width, y: spot.y + side.shift.height)
                .animation(.spring(duration: 0.6), value: spot)
        }
    }

    private func corners(_ at: CubeLayout) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                CubeWord(title: tr("Qidiruv"), keys: "⌘F") { go(.search); app.search.focus += 1 }
                Spacer()
                CubeWord(title: tr("Yordamçi"), keys: "⌘K") { go(.assistant); app.assistant.focus += 1 }
                if FeedbackModel.address != nil { FeedbackButton() }
                LanguageMenu()
                SettingsButton()
            }
            // Beside the three buttons of the window, and level with them.
            .padding(.leading, 72)
            .padding(.trailing, 10)
            .frame(height: 30)
            Spacer()
            HStack(alignment: .bottom) {
                if app.asksForAccess, !noteIsHidden { AccessNote().frame(width: 216).transition(.opacity) }
                Spacer()
                if updates.isWaiting { UpdateNote(version: updates.version) { updates.isShown = true }.frame(width: 216).disabled(app.working > 0).transition(.opacity) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .animation(.spring(duration: 0.5), value: updates.isWaiting)
        .animation(.spring(duration: 0.5), value: app.asksForAccess && !noteIsHidden)
    }

    private func point(_ p: CubePart?) {
        let p = p.flatMap(menu)
        if p != overCube { overCube = p }
        // Whoever takes the mouse again has left the keys.
        if p != nil, key != nil { key = nil }
    }
    private func menu(_ p: CubePart) -> CubePart? { app.cubeMenu.contains(p) ? p : nil }
    private func walk(_ step: Int) -> KeyPress.Result {
        let menu = app.cubeMenu
        guard !menu.isEmpty, app.cubeStage != .asking else { return .ignored }
        key = key.flatMap(menu.firstIndex).map { menu[($0 + step + menu.count) % menu.count] } ?? (step > 0 ? menu.first : menu.last)
        return .handled
    }
    private func open(_ p: CubePart) {
        guard app.cubeStage != .asking, let s = p.section else { return }
        withAnimation(.easeInOut(duration: 0.35)) { app.open(row: s) }
    }
    private func go(_ s: Section) { withAnimation(.easeInOut(duration: 0.35)) { app.current = s } }
}

/// Where the words stand, so that every state is the same on the left and on the right.
struct CubeLayout {
    let size: CGSize
    init(_ size: CGSize) { self.size = size }
    var isSmall: Bool { size.height < 700 }
    var middle: CGFloat { size.width / 2 }
    /// The middle of the figure above the cube.
    var title: CGFloat { isSmall ? 64 : 72 }
    /// Between the lowest name and the button.
    var line: CGFloat { size.height - (isSmall ? 78 : 92) }
    var button: CGFloat { size.height - (isSmall ? 38 : 46) }
}

private extension CubePart {
    var nameSide: (alignment: Alignment, shift: CGSize) {
        switch self {
        case .junk, .large: (.trailing, CGSize(width: -14, height: 0))
        case .agents, .developer: (.leading, CGSize(width: 14, height: 0))
        case .ice, .back: (.bottom, CGSize(width: 0, height: 0))
        case .apps: (.top, CGSize(width: 0, height: 6))
        case .disk: (.center, .zero)
        }
    }
}

/// The name of a piece with its figure under it. It is the button of that section for the keys and for VoiceOver.
private struct CubeName: View {
    let part: CubePart
    let figure: String
    let isLit: Bool
    let isKeyed: Bool
    let onBlue: Bool
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let side: HorizontalAlignment = switch part { case .junk, .large: .trailing; case .agents, .developer: .leading; default: .center }
        Button(action: action) {
            VStack(alignment: side, spacing: 1) {
                Text(part.section?.rowTitle ?? "").font(.ui(.body, .medium))
                    .foregroundStyle(onBlue ? AnyShapeStyle(.white) : isLit ? AnyShapeStyle(CubeInk.mark) : AnyShapeStyle(CubeInk.strong))
                if !figure.isEmpty {
                    Text(figure).font(.ui(.note, digits: true)).contentTransition(.numericText())
                        .foregroundStyle(onBlue ? AnyShapeStyle(.white.opacity(0.92)) : AnyShapeStyle(CubeInk.soft))
                }
            }
            .padding(8)
            .overlay { if isKeyed { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(CubeInk.mark, lineWidth: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .animation(.easeOut(duration: 0.18), value: isLit)
        .accessibilityLabel(part.section?.rowTitle ?? "")
        .accessibilityValue(figure)
    }
}

/// The figure above the cube and one line under it.
private struct CubeTitle: View {
    let stage: CubeStage
    let lit: CubePart?
    let showFailures: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        let m = app[.home]
        VStack(spacing: 5) {
            Text(title(m))
                .font(.ui(fitting: 34, .light, digits: true))
                .foregroundStyle(CubeInk.strong)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.3), value: app.pendingSize)
                .accessibilityAddTraits(.isHeader)
            under(m)
                .font(.ui(.body))
                .foregroundStyle(CubeInk.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // Always there, so that nothing moves when the line has nothing to say.
                .frame(height: 20)
        }
    }

    private func title(_ m: SectionModel) -> String {
        let o = m.outcome, pending = app.pendingSize
        switch stage {
        case .start:
            guard let at = app.lookedAt(.home) else { return tr("Hali tekşirilmagan") }
            let days = Int(Date.now.timeIntervalSince(at) / 86_400)
            return days > 0 ? tr("\(days) kun tekşirilmagan") : tr("Bugun tekşirilgan")
        case .scanning: return pending > 0 ? tr("\(Format.size(pending)) ortiqça") : tr("Tekşirilmoqda")
        case .found:
            if pending > 0 { return tr("\(Format.size(pending)) ortiqça") }
            guard app.unlooked.isEmpty else { return tr("Tekşiruv tugamagan") }
            // What only the person can judge is still there, so this is no moment to call it clean.
            return app.undecidedSize > 0 ? tr("Heç narsa tanlanmagan") : tr("Hammasi toza")
        case .cleaning, .erasing:
            guard let p = m.meter?.progress else { return stage == .erasing ? tr("Savatdan öçirilmoqda") : tr("Supurilmoqda") }
            let size = Format.progress(p.bytes, of: p.total)
            return size.done + " " + size.rest
        case .trash: return o.removed.isEmpty ? tr("Heç narsa köçirilmadi") : tr("\(Format.size(o.trashed.reduce(0) { $0 + $1.item.size })) Savatda")
        case .asking: return tr("Butunlay öçirilsinmi?")
        // "Free" is said only when macOS really counts more room than before.
        case .free: return o.room.map { $0.after > $0.before } == true ? tr("\(Format.size(o.bytes)) böşadi") : tr("\(Format.size(o.bytes)) öçirildi")
        }
    }

    @ViewBuilder private func under(_ m: SectionModel) -> some View {
        if let lit, stage != .asking {
            Text(app.detail(lit))
        } else {
            switch stage {
            case .start:
                Text(app.history.forecast.warning ?? tr("Siz tasdiqlamagunça heç narsa öçmaydi"))
            case .scanning:
                Text(m.progress.path.isEmpty ? " " : m.progress.path.replacingOccurrences(of: app.workspace.home.path, with: "~")).truncationMode(.middle)
            case .found:
                if let notice = m.notice { Text(notice.text) }
                else if app.pendingSize == 0, app.unlooked.isEmpty, app.undecidedSize > 0 { Text(tr("\(Format.size(app.undecidedSize)) bor, nimasi öçişini bölimlarda özingiz tanlaysiz")) }
                else { Looked() }
            case .cleaning, .erasing:
                if let meter = m.meter { Text(count(meter)) }
            case .trash, .free:
                HStack(spacing: 10) {
                    Text(m.notice?.text ?? (stage == .free ? room(m.outcome) : m.outcome.removed.isEmpty ? " " : direct(m.outcome)))
                    if !m.outcome.failures.isEmpty {
                        Button(tr("\(m.outcome.failures.count) tasi joyida qoldi"), action: showFailures).buttonStyle(CubeLinkStyle())
                    }
                }
            case .asking:
                let things = m.phase == .done ? m.outcome.trashed : app.waiting
                Text(tr("\(things.count) ta narsani qaytarib bölmaydi. Savatdagi boşqa fayllaringizga tegilmaydi."))
            }
        }
    }

    private func count(_ meter: EraseMeter) -> String {
        let p = meter.progress
        if meter.wasStopped { return tr("Hozirgi narsa tugagaç töxtaydi") }
        let done = stage == .erasing ? tr("\(p.count) tadan \(p.finished) tasi öçdi") : tr("\(p.count) tadan \(p.finished) tasi tayyor")
        guard let s = meter.secondsLeft(at: AppModel.uptime) else { return done }
        return done + ", " + (s < 60 ? tr("\(s) soniya qoldi") : tr("\(Int((Double(s) / 60).rounded(.up))) daqiqa qoldi"))
    }
    /// Some things never lie in the Trash, and their room is free already.
    private func direct(_ o: Outcome) -> String {
        let trash = o.trashed.reduce(0) { $0 + $1.item.size }, rest = tr("Joy hali böşamadi")
        return o.bytes > trash ? tr("\(Format.size(o.bytes - trash)) darhol öçdi. \(rest)") : rest
    }
    private func room(_ o: Outcome) -> String {
        o.room.flatMap { $0.after > $0.before ? tr("Böş joy: \(Format.size($0.before)) edi, endi \(Format.size($0.after)).") : nil } ?? " "
    }

    /// When the Mac was read, once that is no longer news, and the way to read it again.
    private struct Looked: View {
        @Environment(AppModel.self) private var app
        var body: some View {
            if app.isLooking(.home) { LookingNow() } else {
                TimelineView(.everyMinute) { now in
                    HStack(spacing: 12) {
                        if let at = app.lookedAt(.home), now.date.timeIntervalSince(at) > 10 * 60 { Text(Format.looked(at, now: now.date)) }
                        // With nothing to clean the button below says it.
                        if app.pendingSize > 0 { Button(tr("Qayta tekşiriş")) { app.scan(.home) }.buttonStyle(CubeLinkStyle()) }
                    }
                }
            }
        }
    }
}

/// The one button, at most one more on each side of it, and a line above for what is on its way.
private struct CubeFoot: View {
    let stage: CubeStage
    let at: CubeLayout
    let confirm: @MainActor @Sendable () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        let m = app[.home]
        ZStack {
            line(m).frame(width: 420).position(x: at.middle, y: at.line)
            main(m).position(x: at.middle, y: at.button)
            HStack(spacing: CubeButtonStyle.width + 24) {
                HStack { left(m) }.frame(maxWidth: .infinity, alignment: .trailing)
                HStack { right(m) }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(CubeSideStyle())
            .position(x: at.middle, y: at.button)
        }
        .disabled(m.isReturning)
    }

    @ViewBuilder private func main(_ m: SectionModel) -> some View {
        Group {
            switch stage {
            case .start: Button(tr("Tekşiriş")) { app.scan(.home) }.keyboardShortcut(.defaultAction).disabled(app.isLooking(.home))
            case .scanning: Button(tr("Töxtatiş")) { app.cancel(.home) }.keyboardShortcut(.cancelAction)
            case .found:
                if app.pendingSize > 0 {
                    // With ⌘: Return alone, pressed twice, would go through the question as well.
                    Button(tr("Tozalaş"), action: confirm).keyboardShortcut(.return, modifiers: .command)
                        .preference(key: CleanCommand.Key.self, value: CleanCommand(title: tr("Tozalaş"), id: Self.command, run: confirm))
                } else { Button(tr("Qayta tekşiriş")) { app.scan(.home) } }
            case .cleaning, .erasing: Button(tr("Töxtatiş")) { m.meter?.stop() }.keyboardShortcut(.cancelAction).disabled(m.meter.map { $0.wasStopped || $0.progress.isOver } ?? true)
            // Without a key: what cannot be brought back is not to be pressed in passing.
            case .trash: if m.outcome.trashed.isEmpty { Button(tr("Tayyor")) { app.finish(.home) }.keyboardShortcut(.defaultAction) } else { Button(tr("Joyni böşatiş")) { app.asksWaiting = true } }
            case .asking: Button(tr("Ha, öçiriş")) { erase(m) }
            case .free: Button(tr("Tayyor")) { app.finish(.home) }.keyboardShortcut(.defaultAction)
            }
        }
        .buttonStyle(CubeButtonStyle())
    }
    private static let command = UUID()

    @ViewBuilder private func left(_ m: SectionModel) -> some View {
        if stage == .trash, !m.outcome.trashed.isEmpty, !m.outcome.isOld {
            Button(tr("Qaytariş")) { app.putBack(.home) }.keyboardShortcut("z").help(tr("Hammasi oldingi joyiga qaytadi"))
        }
    }
    @ViewBuilder private func right(_ m: SectionModel) -> some View {
        switch stage {
        case .start: if app.lookedAt(.home) != nil { Button(tr("Oxirgi natija")) { app.showLastLook() } }
        case .trash: if !m.outcome.trashed.isEmpty { Button(tr("Tayyor")) { app.finish(.home) }.keyboardShortcut(.defaultAction) }
        case .asking: Button(tr("Yöq")) { app.asksWaiting = false }.keyboardShortcut(.cancelAction)
        default: EmptyView()
        }
    }

    @ViewBuilder private func line(_ m: SectionModel) -> some View {
        switch stage {
        case .cleaning, .erasing:
            if let p = m.meter?.progress {
                VStack(spacing: 8) {
                    // A name of any length must not move what is below it.
                    Text(p.name.isEmpty ? " " : tr("Hozir: \(p.name)")).font(.ui(.note)).foregroundStyle(CubeInk.soft).lineLimit(1).truncationMode(.middle)
                    ProgressLine(done: p.done).frame(width: 300)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
        // What earlier clean-ups left still takes up room.
        case .start, .found:
            if !app.waiting.isEmpty {
                HStack(spacing: 10) {
                    Text(tr("\(Format.size(app.waitingSize)) Savatda turibdi, joyi hali böşamagan")).foregroundStyle(CubeInk.soft)
                    Button(tr("Joyni böşatiş")) { app.asksWaiting = true }.buttonStyle(CubeLinkStyle())
                }
                .font(.ui(.body))
                .lineLimit(1)
                .fixedSize()
            }
        case .trash where m.outcome.removed.contains(where: { if case .worktree = $0.item.kind { true } else { false } }): WatchOffer()
        default: EmptyView()
        }
    }

    private func erase(_ m: SectionModel) {
        app.asksWaiting = false
        if m.phase == .done { app.eraseTrashed(.home) } else { app.eraseWaiting() }
    }
}

// MARK: Looks

/// Words that lie upon the room of the cube, which is blue, not grey.
struct CubeInk: ShapeStyle {
    let light: SIMD3<Float>, dark: SIMD3<Float>, contrast: SIMD3<Float>, contrastDark: SIMD3<Float>
    func resolve(in e: EnvironmentValues) -> Color {
        let isStrong = e.colorSchemeContrast == .increased
        return Color(e.colorScheme == .dark ? (isStrong ? contrastDark : dark) : (isStrong ? contrast : light))
    }
    static let strong = CubeInk(light: [0.059, 0.110, 0.247], dark: [0.949, 0.965, 1], contrast: [0, 0.02, 0.10], contrastDark: [1, 1, 1])
    static let soft = CubeInk(light: [0.180, 0.240, 0.400], dark: [0.706, 0.769, 0.918], contrast: [0.08, 0.12, 0.25], contrastDark: [0.88, 0.92, 1])
    /// For what can be pressed.
    static let mark = CubeInk(light: [0.090, 0.270, 0.750], dark: [0.640, 0.800, 1], contrast: [0.04, 0.16, 0.55], contrastDark: [0.80, 0.90, 1])
}

struct CubeButtonStyle: ButtonStyle {
    static let width: CGFloat = 176
    static func ground(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color([0.949, 0.965, 1]) : Color([0.110, 0.310, 0.839]) }
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let isDark = scheme == .dark
        configuration.label
            .font(.ui(.lead, .semibold))
            .foregroundStyle(!isEnabled ? AnyShapeStyle(CubeInk.soft) : isDark ? AnyShapeStyle(Color([0.059, 0.110, 0.247])) : AnyShapeStyle(.white))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 14)
            .frame(width: Self.width, height: 46)
            .background {
                Capsule().fill(!isEnabled ? AnyShapeStyle(.white.opacity(isDark ? 0.10 : 0.35)) : AnyShapeStyle(Self.ground(scheme)))
                    .overlay { Capsule().fill(.white.opacity(hovering && isEnabled && !isDark ? 0.12 : 0)) }
                    .opacity(isDark && hovering && isEnabled ? 0.9 : 1)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.2), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

private struct CubeSideStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(.strong, .medium))
            .foregroundStyle(isEnabled ? CubeInk.strong : CubeInk.soft)
            .lineLimit(1)
            .padding(.horizontal, 18)
            .frame(height: 38)
            .background(.white.opacity((scheme == .dark ? 0.10 : 0.38) + (hovering || configuration.isPressed ? 0.10 : 0)), in: Capsule())
            .animation(.easeOut(duration: 0.15), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

private struct CubeLinkStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.fontWeight(.medium).foregroundStyle(CubeInk.mark).underline(hovering).opacity(configuration.isPressed ? 0.6 : 1).contentShape(Rectangle()).pointed($hovering)
    }
}

/// A way to somewhere else, in a corner of the window.
private struct CubeWord: View {
    let title: String
    let keys: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).font(.ui(.body, .medium)).foregroundStyle(hovering ? CubeInk.strong : CubeInk.soft)
                Text(keys).font(.ui(.small)).foregroundStyle(CubeInk.soft).opacity(0.75).accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
