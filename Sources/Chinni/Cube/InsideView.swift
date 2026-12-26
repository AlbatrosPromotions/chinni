import ChinniCore
import SwiftUI

/// The words around an opened piece: what can go and why, and one button that does it. The rest is one press away, in the lists.
struct InsideView: View {
    let part: CubePart
    /// Handed down, so that the words can never be about another page than the cube beside them.
    let open: InsideModel.List?
    let touch: CubeTouch
    let at: CubeLayout
    @Environment(AppModel.self) private var app
    @FocusState private var hasKeys: Bool
    @State private var isConfirming = false
    @State private var isFreezing = false
    @State private var showsFailures = false

    var body: some View {
        let stage = app.stage(part), list = stage == .found ? open : nil
        ZStack {
            if let list {
                InsideList(part: part, list: list, at: at).transition(.opacity)
            } else if let facts = app.insideFacts {
                names(facts, stage)
                    .opacity(stage == .asking ? 0 : 1)
                    .allowsHitTesting(stage != .asking)
                    .accessibilityHidden(stage == .asking)
                    .transition(.opacity)
            }
            InsideTitle(part: part, stage: stage, list: list, spot: list == nil ? touch.spot : nil) { showsFailures = true }
                .frame(width: min(620, at.size.width - 360))
                .position(x: at.middle, y: at.title)
            InsideFoot(part: part, stage: stage, list: list, at: at) { if part == .ice { isFreezing = true } else { isConfirming = true } }
            corners(stage, list)
        }
        .environment(\.isByTheCube, true)
        .animation(.easeInOut(duration: 0.3), value: stage)
        .animation(.easeInOut(duration: 0.3), value: list)
        .focusable(list == nil)
        .focusEffectDisabled()
        .focused($hasKeys)
        .onKeyPress(keys: [.downArrow, .rightArrow], phases: [.down, .repeat]) { _ in walk(1) }
        .onKeyPress(keys: [.upArrow, .leftArrow], phases: [.down, .repeat]) { _ in walk(-1) }
        .onKeyPress(.space) { tick() }
        .onKeyPress(.return) {
            guard list == nil, let spot = keyed else { return .ignored }
            app.open(spot)
            return .handled
        }
        .onKeyPress(.escape) {
            if touch.key != nil { touch.key = nil } else { app.goBack() }
            return .handled
        }
        .onAppear { hasKeys = true }
        .onChange(of: list) { if list == nil { hasKeys = true } }
        .sheet(isPresented: $isConfirming) {
            // The question stays about the list it was asked on.
            let section = part.section ?? .junk
            ConfirmSheet(section: section, parts: app.asked(part, in: list)) { parts in
                isConfirming = false
                app.clean(part, parts)
            } cancel: { isConfirming = false }
            .presentationBackground(.dialog)
        }
        .sheet(isPresented: $isFreezing) {
            FreezeSheet(items: app.freezer.picked(in: list)) {
                isFreezing = false
                let from = list
                app.inside.show(nil)
                app.freezePicked(in: from)
            } cancel: { isFreezing = false }
            .presentationBackground(.dialog)
        }
        .sheet(isPresented: $showsFailures) {
            let failures = app.main(part).outcome.failures
            FailureSheet(failures: failures, retry: part != .ice && failures.contains(where: \.canRetry) ? { showsFailures = false; app.retry(part.section ?? .junk) } : nil) { showsFailures = false }
                .presentationBackground(.dialog)
        }
        #if DEBUG
        .task(id: stage == .found) {
            let env = ProcessInfo.processInfo.environment
            guard env["CHINNI_CONFIRM"] != nil, stage == .found, env["CHINNI_WALK"]?.hasPrefix("home") != true else { return }
            try? await Task.sleep(for: .seconds(2))
            if part == .ice { isFreezing = true } else { isConfirming = true }
        }
        #endif
    }

    // MARK: Names

    private func names(_ facts: InsideFacts, _ stage: CubeStage) -> some View {
        let words = app.names(part, facts), all = InsideBody.labels(facts, size: at.size)
        return ZStack {
            ForEach(all.filter { words[$0.spot] != nil }, id: \.spot) { l in
                InsideName(words: words[l.spot]!, side: l.side, isLit: touch.spot == l.spot, isKeyed: keyed == l.spot && hasKeys, isOpen: stage == .found, room: room(l),
                           open: { app.open(l.spot) }, tick: { tick(l.spot) }, hover: { touch.name(.spot(l.spot), $0) }, menu: { menu(l.spot) })
                    .position(l.at)
            }
            // Without reasons the cube is whole, and one line under it says why.
            if facts.parts.isEmpty, facts.layers.isEmpty, stage == .found || stage == .start || stage == .scanning, let word = alone(stage) {
                Text(word).font(.ui(.body, .medium)).foregroundStyle(CubeInk.strong).position(x: at.middle, y: InsideBody.foot(facts, size: at.size) + 22)
            }
        }
        // They come when the pieces have found their places, and with every new folder again.
        .id(facts.depth)
        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.3).delay(0.35)), removal: .opacity.animation(.easeIn(duration: 0.1))))
    }
    /// How much room there is between a name and the edge of the window.
    private func room(_ l: InsideBody.Label) -> CGFloat {
        switch l.side { case .left: l.at.x - 16; case .right: at.size.width - l.at.x - 16; default: 260 }
    }
    private func alone(_ stage: CubeStage) -> String? { stage == .found && part != .disk && part != .ice ? part.section?.rowTitle : nil }

    @ViewBuilder private func menu(_ spot: InsideFacts.Spot) -> some View {
        if case .layer(let id) = spot, let url = app.map.layers.first(where: { $0.id == id })?.node?.url {
            Button(MapText.reveal) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
    }

    // MARK: Corners

    private func corners(_ stage: CubeStage, _ list: InsideModel.List?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                BackButton(title: app.backTitle) { app.goBack() }
                Spacer()
                if list == nil {
                    if part == .agents { WatchBell().buttonStyle(CubeLinkStyle()).padding(.horizontal, 10) }
                    if part == .disk, stage != .scanning { CubeWord(title: tr("Tarix")) { withAnimation(.easeInOut(duration: 0.35)) { app.showHistory() } } }
                    if stage == .found, hasList { CubeWord(title: tr("Hammasi")) { withAnimation(.easeInOut(duration: 0.35)) { app.inside.show(.all) } } }
                } else { FindField(text: Bindable(app.inside).query).padding(.top, 14) }
            }
            // Beside the three buttons of the window, and level with them.
            .padding(.leading, 78)
            .padding(.trailing, 14)
            .frame(height: 30)
            Spacer()
        }
    }
    private var hasList: Bool {
        switch part { case .disk: !app.map.isEmpty; case .ice: app.freezer.projects?.isEmpty == false; default: app.lists(part).contains { !app[$0].items.isEmpty } }
    }

    // MARK: Keys

    private var keyed: InsideFacts.Spot? { if case .spot(let s) = touch.key { s } else { nil } }
    private func walk(_ step: Int) -> KeyPress.Result {
        guard app.stage(part) == .found, app.inside.list == nil, let facts = app.insideFacts else { return .ignored }
        let words = app.names(part, facts), all = InsideBody.labels(facts, size: at.size).map(\.spot).filter { words[$0] != nil }
        guard !all.isEmpty else { return .ignored }
        let now = keyed.flatMap(all.firstIndex)
        touch.key = .spot(now.map { all[($0 + step + all.count) % all.count] } ?? (step > 0 ? all[0] : all[all.count - 1]))
        return .handled
    }
    private func tick() -> KeyPress.Result {
        guard app.inside.list == nil, let spot = keyed else { return .ignored }
        tick(spot)
        return .handled
    }
    private func tick(_ spot: InsideFacts.Spot) {
        let all = app.shelves(part)
        guard app.stage(part) == .found else { return }
        if case .part(let i) = spot, all.indices.contains(i) { withAnimation(.snappy(duration: 0.25)) { app.toggle(all[i]) } } else { app.open(spot) }
    }
}

extension InsideBody {
    /// The lowest point of a cube that has come to rest.
    static func foot(_ facts: InsideFacts, size: CGSize) -> CGFloat {
        var facts = facts
        facts.view = .page
        let body = rest(facts, size: size), camera = CubeCamera(size: size)
        return body.stands.map { body.reach($0, in: camera).maxY }.max() ?? size.height / 2
    }
}

/// The name of a reason beside its piece, with how much there is and a tick for all of it.
struct InsideName: View {
    struct Words: Equatable {
        let title: String, figure: String
        /// nil where there is nothing to tick.
        let tick: TickState?
        /// On the disk the figure stands beside the name.
        var isInLine = false
    }
    let words: Words
    let side: InsideBody.Label.Side
    let isLit: Bool, isKeyed: Bool
    /// Leads to its list.
    let isOpen: Bool
    let room: CGFloat
    let open: () -> Void, tick: () -> Void, hover: (Bool) -> Void
    let menu: AnyView

    init(words: Words, side: InsideBody.Label.Side, isLit: Bool, isKeyed: Bool, isOpen: Bool, room: CGFloat, open: @escaping () -> Void, tick: @escaping () -> Void, hover: @escaping (Bool) -> Void, @ViewBuilder menu: () -> some View) {
        (self.words, self.side, self.isLit, self.isKeyed, self.isOpen, self.room) = (words, side, isLit, isKeyed, isOpen, room)
        (self.open, self.tick, self.hover, self.menu) = (open, tick, hover, AnyView(menu()))
    }

    var body: some View {
        Color.clear.frame(width: 0, height: 0).overlay(alignment: alignment) {
            HStack(spacing: 6) {
                if side == .right || side == .below { box }
                name
                if side == .left { box } else if side == .below { box.hidden() }
            }
            .frame(maxWidth: room, alignment: alignment)
            .fixedSize()
            .overlay { if isKeyed { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(CubeInk.mark, lineWidth: 2) } }
            .onHover(perform: hover)
        }
    }

    private var alignment: Alignment { switch side { case .left: .trailing; case .right: .leading; case .above: .bottom; case .below: .top; case .upon, .clear: .center } }
    private var text: HorizontalAlignment { switch side { case .left: .trailing; case .right: .leading; default: .center } }

    private var name: some View {
        Button(action: open) {
            let layout = words.isInLine ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 7)) : AnyLayout(VStackLayout(alignment: text, spacing: 1))
            layout {
                Text(words.title).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle).frame(maxWidth: max(80, room - 60), alignment: Alignment(horizontal: text, vertical: .center)).fixedSize()
                    .foregroundStyle(side == .upon ? AnyShapeStyle(Color([0.03, 0.10, 0.28])) : isLit ? AnyShapeStyle(CubeInk.mark) : AnyShapeStyle(CubeInk.strong))
                Text(words.figure).font(.ui(.note, digits: true)).contentTransition(.numericText())
                    .foregroundStyle(side == .upon ? AnyShapeStyle(Color([0.03, 0.10, 0.28])) : AnyShapeStyle(CubeInk.soft))
            }
            .padding(.vertical, words.isInLine ? 4 : 6)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(isOpen)
        .focusable(false)
        .contextMenu { menu }
        .animation(.easeOut(duration: 0.18), value: isLit)
        .accessibilityLabel(words.title)
        .accessibilityValue(words.figure)
    }
    @ViewBuilder private var box: some View {
        if let state = words.tick {
            Button(action: tick) {
                Tick(isOn: state != .off, isMixed: state == .mixed).padding(6).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(isOpen)
            .focusable(false)
            .accessibilityLabel(words.title)
            .accessibilityAddTraits(state == .on ? .isSelected : [])
        }
    }
}

private struct BackButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                Text(title).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220, alignment: .leading).fixedSize()
            }
            .frame(height: 28)
        }
        .buttonStyle(CubeLinkStyle())
        .keyboardShortcut("[", modifiers: .command)
        .accessibilityLabel(tr("Orqaga") + ", " + title)
    }
}

private struct FindField: View {
    @Binding var text: String
    @FocusState private var isOn: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(CubeInk.soft)
            TextField(tr("Qidiruv"), text: $text, prompt: .noPrompt).textFieldStyle(.plain).font(.ui(.body)).hint(tr("Qidiruv"), isShown: text.isEmpty).focused($isOn)
                .onKeyPress(.escape) {
                    guard !text.isEmpty else { return .ignored }
                    text = ""
                    return .handled
                }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(CubeInk.soft) }.buttonStyle(.plain).accessibilityLabel(tr("Tozalaş"))
            }
        }
        .padding(.horizontal, 12)
        .frame(width: 214, height: 34)
        .background(.white.opacity(scheme == .dark ? 0.09 : 0.55), in: Capsule())
        .contentShape(Capsule())
        .onTapGesture { isOn = true }
    }
}

// MARK: The figure and its line

private struct InsideTitle: View {
    let part: CubePart
    let stage: CubeStage
    let list: InsideModel.List?
    let spot: InsideFacts.Spot?
    let showFailures: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        let m = app.main(part)
        VStack(spacing: 5) {
            CubeFigure(title(m)).animation(.snappy(duration: 0.3), value: app.goingSize(part, in: nil))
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
        let o = m.outcome, f = app.freezer
        if let list { return name(list) }
        switch stage {
        case .start: return tr("Hali tekşirilmagan")
        case .scanning: return m.progress.bytesFound > 0 && part != .disk ? tr("\(Format.size(m.progress.bytesFound)) topildi") : tr("Tekşirilmoqda")
        case .found: return found()
        case .cleaning: return part == .ice ? f.current?.name ?? (f.share < 1 ? tr("Yakunlanmoqda") : tr("Muzladi")) : CubeWords.amount(m.meter, isErasing: false)
        case .erasing: return part == .ice ? tr("Muz yana bir tekşirilmoqda") : CubeWords.amount(m.meter, isErasing: true)
        case .trash:
            if part == .ice, o.removed.isEmpty { return f.fresh.isEmpty ? tr("Heç narsa muzlatilmadi") : tr("Bir narsaga qaraş kerak") }
            return o.removed.isEmpty ? tr("Heç narsa köçirilmadi") : tr("\(Format.size(app.trashed(part).reduce(0) { $0 + $1.item.size })) Savatda")
        case .asking: return tr("Butunlay öçirilsinmi?")
        case .free: return part == .ice ? tr("\(o.removed.count) ta loyiha muzda") : CubeWords.free(o)
        }
    }

    private func found() -> String {
        if part == .disk {
            if app.map.isAtTop { return app.map.layers.first(where: \.isFree).map { tr("\(Format.size($0.size)) böş") } ?? MapText.disk }
            return app.map.focus.map { Format.size($0.size) } ?? ""
        }
        if app.isRefused(part) { return tr("Körişga ruxsat yöq") }
        let on = app.goingSize(part, in: nil), all = app.shelves(part).reduce(0) { $0 + $1.size }
        if part == .ice {
            if on > 0 { return tr("\(Format.size(on)) böşaydi") }
            if app.freezer.projects == nil { return tr("\(app.freezer.inside.count) ta loyiha muzda") }
            return all > 0 ? tr("\(Format.size(all)) böşaşi mumkin") : tr("Muzlatadigan loyiha yöq")
        }
        if on > 0 { return tr("\(Format.size(on)) tanlandi") }
        guard all > 0 else { return part == .large ? tr("Hammasi körib çiqildi") : part == .apps ? tr("Hammasi işlatilyapti") : tr("Toza") }
        switch part {
        case .large: return tr("\(Format.size(all)) ni körib çiqing")
        case .apps: return tr("\(Format.size(all)) işlatilmayapti")
        default: return tr("\(Format.size(all)) ni tozalasa böladi")
        }
    }

    private func name(_ list: InsideModel.List) -> String {
        switch list { case .all: tr("Hammasi"); case .reason(let r): r.title.text; case .rest: app.restName(part); case .ice: tr("Muzda") }
    }

    @ViewBuilder private func under(_ m: SectionModel) -> some View {
        if let list { Text(about(list)) } else if let spot, stage == .found, let word = app.detail(spot, of: part) { Text(word) } else {
            switch stage {
            case .start: Text(app.isLooking(m.section) ? tr("Tekşirilmoqda") : m.notice?.text ?? tr("Siz tasdiqlamagunça heç narsa öçmaydi"))
            case .scanning:
                Text(m.progress.path.isEmpty ? tr("Boşlanmoqda") : m.progress.path.replacingOccurrences(of: app.workspace.home.path, with: "~")).truncationMode(.middle)
            case .found:
                HStack(spacing: 12) {
                    Text(m.notice?.text ?? whole)
                    if part == .disk { if app.map.isStale { Text(MapText.stale) } }
                    if m.notice == nil || m.phase == .results {
                        CubeLooked(isLooking: app.isLooking(m.section), at: part == .disk || part == .ice ? nil : m.readAt, canAsk: hasLeft) { app.rescan(part) }
                    }
                }
            case .cleaning, .erasing:
                if part == .ice { Text(stage == .erasing ? " " : app.freezer.isStopping ? tr("Töxtatilmoqda") : app.freezer.step.word).opacity(app.freezer.current == nil ? 0 : 1) }
                else if let meter = m.meter { Text(CubeWords.count(meter, isErasing: stage == .erasing)) }
            case .trash, .free:
                HStack(spacing: 10) {
                    Text(m.notice?.text ?? ended(m.outcome))
                    if !m.outcome.failures.isEmpty { Button(tr("\(m.outcome.failures.count) tasi joyida qoldi"), action: showFailures).buttonStyle(CubeLinkStyle()) }
                }
            case .asking:
                Text(part == .ice ? tr("Loyihalar muzda qoladi, faqat Savatdagi asli öçadi") : tr("\(app.trashed(part).count) ta narsani qaytarib bölmaydi. Savatdagi boşqa fayllaringizga tegilmaydi."))
            }
        }
    }
    /// The big button says it where nothing is left.
    private var hasLeft: Bool { part == .disk || app.shelves(part).contains { $0.size > 0 } }

    private var whole: String {
        let section = part.section?.rowTitle ?? ""
        switch part {
        case .disk:
            guard let root = app.map.path.first else { return section }
            return app.map.isAtTop ? tr("\(section), jami \(Format.size(root.size))") : app.map.focus.map { MapText.name($0) + ", " + MapText.share(Double($0.size) / Double(max(1, root.size))) } ?? section
        case .ice:
            let all = app.shelves(.ice), on = app.freezer.picked.count, count = on > 0 ? on : all.reduce(0) { $0 + $1.count }
            return count > 0 ? tr("\(count) ta eski loyiha muzlatilsa") : app.freezer.projects == nil ? tr("Uzoq vaqt oçilmaganlarini topib, qança joy böşaşini aytaman.") : tr("Git yoki loyiha fayli bor, 5 MB dan katta papkalar qidirildi.")
        default:
            if app.isRefused(part) { return tr("Ruxsat bersangiz, bu yerda nima borligini aytaman") }
            let sum = app.whole(part)
            return sum > 0 ? tr("\(section), jami \(Format.size(sum))") : section
        }
    }
    private func about(_ list: InsideModel.List) -> String {
        let section = part.section?.rowTitle ?? "", all = app.shelves(part)
        switch list {
        case .all:
            if part == .disk { return (app.map.isAtTop ? section : app.map.focus.map(MapText.name) ?? section) + ", " + Format.size((app.map.focus?.size ?? 0) - (app.map.isAtTop ? app.map.layers.first(where: \.isFree)?.size ?? 0 : 0)) }
            if let missed = app.lists(part).lazy.compactMap({ app[$0].missed }).first { return tr("“\(missed)” içida bu yerda tozalanadigan narsa yöq") }
            return section + ", " + Format.size(app.whole(part))
        case .reason(let r): return r.why.text + ", " + Format.size(all.first { $0.id == r }?.size ?? 0)
        case .rest: return app.restWhy(part) + ", " + Format.size(app.rest(part).size)
        case .ice: return tr("Hajmi qisqargan, işi butun") + ", " + tr("\(Format.size(app.freezer.saved)) böşagan")
        }
    }
    private func ended(_ o: Outcome) -> String {
        if part == .ice {
            func pressed(_ list: [Removed]) -> Int64 { list.reduce(0) { n, r in if case .project(let f) = r.item.kind { n + f.archiveSize } else { n } } }
            guard !o.removed.isEmpty else { return " " }
            return tr("\(o.removed.count) ta loyiha: \(Format.size(o.bytes)) edi, muzda \(Format.size(pressed(o.removed))).") + (stage == .trash ? " " + tr("Joy hali böşamadi") : "")
        }
        let how = stage == .free ? CubeWords.room(o) : CubeWords.trash(o)
        // Taking an app away is not cleaning.
        let apps = o.removed.filter { if case .application = $0.item.kind { true } else { false } }
        guard part == .apps, !apps.isEmpty else { return how }
        return (apps.count == 1 ? tr("\(apps[0].item.name) öçirildi") : tr("\(apps.count) ta ilova öçirildi")) + (how == " " ? "" : ". " + how)
    }
}

extension FreezeProgress.Step {
    var word: String {
        switch self {
        case .looking: tr("Köz yugurtirilmoqda")
        case .pressing: tr("Siqilmoqda, asliga hali tegilmadi")
        case .checking: tr("Asli bilan soliştirilmoqda")
        case .laying, .done: tr("Asli Savatga köçmoqda")
        }
    }
}

// MARK: The button

/// The one button, at most one more on each side of it, and a line above for what is on its way.
private struct InsideFoot: View {
    let part: CubePart
    let stage: CubeStage
    let list: InsideModel.List?
    let at: CubeLayout
    let confirm: @MainActor @Sendable () -> Void
    @Environment(AppModel.self) private var app
    private static let command = UUID()

    var body: some View {
        let m = app.main(part)
        ZStack {
            // The rows of a list pass behind the button, so there is no room for more words.
            if list == nil { line(m).lineLimit(1).fixedSize(horizontal: stage != .cleaning && stage != .erasing, vertical: true).frame(width: 420).position(x: at.middle, y: at.line) }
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
            case .start: Button(tr("Tekşiriş")) { app.scan(m.section) }.keyboardShortcut(.defaultAction).disabled(app.isLooking(m.section))
            case .scanning: Button(tr("Töxtatiş")) { app.cancel(m.section) }.keyboardShortcut(.cancelAction)
            case .found: found(m)
            case .cleaning, .erasing:
                if part == .ice { Button(tr("Töxtatiş")) { app.freezer.stop() }.keyboardShortcut(.cancelAction).disabled(stage == .erasing || app.freezer.isStopping || app.freezer.current == nil) }
                else { Button(tr("Töxtatiş")) { m.meter?.stop() }.keyboardShortcut(.cancelAction).disabled(m.meter.map { $0.wasStopped || $0.progress.isOver } ?? true) }
            // Without a key: what cannot be brought back is not to be pressed in passing.
            case .trash: if app.trashed(part).isEmpty { Button(tr("Tayyor")) { app.finish(m.section) }.keyboardShortcut(.defaultAction) } else { Button(tr("Joyni böşatiş")) { app.inside.asks = true } }
            case .asking: Button(tr("Ha, öçiriş")) { app.inside.asks = false; if part == .ice { app.eraseOriginals() } else { app.eraseTrashed(m.section) } }
            case .free: Button(tr("Tayyor")) { app.finish(m.section) }.keyboardShortcut(.defaultAction)
            }
        }
        .buttonStyle(CubeButtonStyle())
    }

    @ViewBuilder private func found(_ m: SectionModel) -> some View {
        if part == .disk { if app.map.isStale, list == nil { Button(tr("Qayta tekşiriş")) { app.scan(.map) } } }
        else if list == .ice { EmptyView() }
        else if app.isRefused(part) { Button(tr("Ruxsat beriş")) { AccessNote.openSettings() } }
        else if part == .ice, app.freezer.projects == nil { Button(tr("Tekşiriş")) { app.scan(.freezer) }.keyboardShortcut(.defaultAction).disabled(app.isLooking(.freezer)) }
        else {
            let size = app.goingSize(part, in: list), hasSome = list != nil || app.shelves(part).contains { $0.size > 0 }
            if size > 0 || hasSome {
                let isOff = size == 0 || part == .ice && (app.freezer.isBusy || need != nil), word = part == .ice ? tr("Muzlatiş") : isDirect ? tr("Öçiriş") : tr("Savatga")
                // With ⌘: Return alone, pressed twice, would go through the question as well.
                Button(list == nil || size == 0 ? word : word + " " + Format.size(size), action: confirm).keyboardShortcut(.return, modifiers: .command).disabled(isOff)
                    .preference(key: CleanCommand.Key.self, value: isOff ? nil : CleanCommand(title: word, id: Self.command, run: confirm))
            } else { Button(tr("Qayta tekşiriş")) { app.rescan(part) }.disabled(app.isLooking(m.section)) }
        }
    }
    /// Nothing of it would ever lie in the Trash.
    private var isDirect: Bool {
        let all = app.going(part, in: list).flatMap(\.items)
        return !all.isEmpty && all.allSatisfy(\.skipsTrash)
    }
    /// The frozen copy is written while the original is still there. nil when there is room enough for it.
    private var need: Int64? {
        let picked = app.freezer.picked(in: list), need = picked.reduce(0) { $0 + $1.frozenSize } + Freezer.reserve
        return !picked.isEmpty && (app.disk?.free ?? .max) < need ? need : nil
    }

    @ViewBuilder private func left(_ m: SectionModel) -> some View {
        if stage == .trash, part != .ice, !m.outcome.trashed.isEmpty, !m.outcome.isOld {
            Button(tr("Qaytariş")) { app.putBack(m.section) }.keyboardShortcut("z").help(tr("Hammasi oldingi joyiga qaytadi"))
        }
    }
    @ViewBuilder private func right(_ m: SectionModel) -> some View {
        switch stage {
        case .trash: if !app.trashed(part).isEmpty { Button(tr("Tayyor")) { app.finish(m.section) }.keyboardShortcut(.defaultAction) }
        case .asking: Button(tr("Yöq")) { app.inside.asks = false }.keyboardShortcut(.cancelAction)
        default: EmptyView()
        }
    }

    @ViewBuilder private func line(_ m: SectionModel) -> some View {
        switch stage {
        case .cleaning, .erasing:
            if part == .ice { if stage == .cleaning { CubeProgress(name: app.freezer.count > 1 ? tr("\(app.freezer.count) tadan \(app.freezer.place)-loyiha") : "", done: app.freezer.share) } }
            else if let p = m.meter?.progress { CubeProgress(name: p.name, done: p.done) }
        case .found: Group { hint(m) }.font(.ui(.body)).foregroundStyle(CubeInk.soft)
        case .trash, .free:
            if m.outcome.failures.isEmpty {
                if app.own.isFirst, !m.outcome.removed.isEmpty { PlateNews() }
                else if m.outcome.removed.contains(where: { if case .worktree = $0.item.kind { true } else { false } }) { WatchOffer() }
            }
        default: EmptyView()
        }
    }

    /// One thing more that can be done from here.
    @ViewBuilder private func hint(_ m: SectionModel) -> some View {
        if part == .disk {
            if let focus = app.map.focus, let section = app.map.cleaner(home: app.workspace.home) {
                Button(MapText.cleanIn(section.title)) { app.open(section, at: focus.path) }.buttonStyle(CubeLinkStyle())
            } else if app.map.isAtTop, app.asksForAccess, (app.map.map?.closed ?? 0) > 0 {
                Button(MapText.closed) { AccessNote.openSettings() }.buttonStyle(CubeLinkStyle())
            }
        } else if part == .ice, let need {
            Text(tr("Avval \(Format.size(need)) böş joy kerak: nusxa asli turganda yoziladi"))
        } else if part == .large, app[.copies].phase == .scanning {
            HStack(spacing: 10) {
                ProgressView().controlSize(.mini)
                Text(tr("Bir xil fayllar qidirilmoqda"))
                Button(tr("Töxtatiş")) { app.cancel(.copies) }.buttonStyle(CubeLinkStyle())
            }
        } else if part == .large, app[.copies].readAt == nil, !app.isRefused(part) {
            Button(tr("Bir xil fayllarni ham qidiriş")) { app.scan(.copies) }.buttonStyle(CubeLinkStyle())
        } else if part == .large, m.readAt == nil {
            Button(tr("Katta fayllarni ham qidiriş")) { app.scan(.large) }.buttonStyle(CubeLinkStyle())
        } else if !app.isRefused(part), part != .ice || app.freezer.projects != nil, !app.shelves(part).contains(where: { $0.size > 0 }), let next = m.section == .large ? .apps : m.section.next {
            HStack(spacing: 10) {
                Text(tr("Yana joy kerakmi?"))
                Button(next.rowTitle) { withAnimation(.easeInOut(duration: 0.35)) { app.current = next } }.buttonStyle(CubeLinkStyle())
            }
        }
    }
}
