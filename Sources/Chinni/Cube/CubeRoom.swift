import ChinniCore
import SwiftUI

/// Where the pointer and the keys are. The cube and the names each tell of themselves, and neither may wipe out what the other said.
@MainActor @Observable
final class CubeTouch {
    var overCube: CubeHit?
    var overName: CubeHit?
    var key: CubeHit?
    var lit: CubeHit? { key ?? overName ?? overCube }
    var piece: CubePart? { if case .piece(let p) = lit { p } else { nil } }
    var spot: InsideFacts.Spot? { if case .spot(let s) = lit { s } else { nil } }

    func point(_ hit: CubeHit?) {
        if hit != overCube { overCube = hit }
        // Whoever takes the mouse again has left the keys.
        if hit != nil, key != nil { key = nil }
    }
    func name(_ hit: CubeHit, _ isOver: Bool) {
        if isOver { overName = hit; key = nil } else if overName == hit { overName = nil }
    }
    func forget() { (overCube, overName, key) = (nil, nil, nil) }
}

/// The one room of the cube. It is the same cube beside the greeting, on "Umumiy" and on the page of each of its pieces, and only the words around it change.
struct CubeRoom: View {
    @Environment(AppModel.self) private var app
    @State private var hand = CubeHand()
    @State private var touch = CubeTouch()

    var body: some View {
        // What is moved or erased is counted by the work itself, so the screen asks it a few times a second.
        let page = app.page, model = app[app.isWelcome ? .home : app.current]
        TimelineView(.animation(minimumInterval: 0.2, paused: model.phase != .cleaning && !model.isErasing && app.openPart.map { ![.cleaning, .erasing].contains(app.stage($0)) } ?? true)) { _ in
            GeometryReader { geo in
                let at = CubeLayout(geo.size)
                ZStack {
                    CubeView(facts: app.cube, inside: app.insideFacts, days: app.days, hover: touch.lit, hand: hand, press: press)
                        .accessibilityHidden(true)
                        .onContinuousHover { phase in
                            if case .active(let p) = phase { touch.point(hand.point(at: p).flatMap(known)) } else { touch.point(hand.point(at: nil)) }
                        }
                    Group {
                        switch page {
                        case .welcome: WelcomeView()
                        case .home: CubeHome(touch: touch, at: at)
                        case .part(let part): InsideView(part: part, open: app.inside.list, touch: touch, at: at)
                        case .history: HistoryView(at: at)
                        case .search: SearchView(model: app[.search], at: at)
                        case .assistant: AssistantView(model: app[.assistant], at: at)
                        }
                    }
                    .id("\(page)\(app.language)")
                    .transition(.words)
                }
            }
        }
        .ignoresSafeArea()
        .modifier(FollowedByMusic())
        .onChange(of: page) { touch.forget(); app.inside.asks = false }
        .onChange(of: app.inside.list) { touch.forget() }
    }

    /// Only what leads somewhere lights up.
    private func known(_ hit: CubeHit) -> CubeHit? {
        guard case .piece(let p) = hit else { return hit }
        guard app.isAtCube else { return nil }
        return app.cubeMenu.contains(p) ? hit : nil
    }
    private func press(_ hit: CubeHit) {
        switch hit {
        case .piece(let p): if known(hit) != nil { app.open(p) }
        case .spot(let s): app.open(s)
        }
    }
}

private extension AnyTransition {
    /// The words of the next page come when the pieces have nearly found their places.
    static var words: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.35).delay(0.45)), removal: .opacity.animation(.easeIn(duration: 0.15)))
    }
}

extension AppModel {
    func open(_ p: CubePart) {
        guard isAtCube, cubeStage != .asking, let s = p.section else { return }
        withAnimation(.easeInOut(duration: 0.35)) { open(row: s) }
    }
    /// A press on a piece of the opened one leads to its list, and beside a list back from it.
    func open(_ spot: InsideFacts.Spot) {
        guard let p = openPart, stage(p) == .found else { return }
        withAnimation(.easeInOut(duration: 0.35)) {
            guard inside.list == nil else { return inside.show(nil) }
            switch spot {
            case .part(let i): let all = shelves(p); if all.indices.contains(i), all[i].size > 0 { inside.show(.reason(all[i].id)) }
            case .rest: if rest(p).count > 0 { inside.show(.rest) }
            case .ice: inside.show(.ice)
            case .tank: break
            case .layer(let id): if let node = map.layers.first(where: { $0.id == id })?.node { map.open(node) } else { inside.show(.all) }
            }
        }
    }
    func goHome() { withAnimation(.easeInOut(duration: 0.35)) { current = .home } }
    /// From a list to its cube, from a folder to the one above it, and from there to the cube of the Mac.
    func goBack() {
        withAnimation(.easeInOut(duration: 0.35)) {
            if inside.list != nil { inside.show(nil) } else if openPart == .disk, !map.isAtTop { map.climb() } else { current = .home }
        }
    }
    var backTitle: String {
        guard let p = openPart else { return "" }
        if inside.list != nil { return p == .disk && !map.isAtTop ? map.focus.map(MapText.name) ?? "" : p.section?.rowTitle ?? "" }
        return p == .disk && !map.isAtTop ? map.above : tr("Kub")
    }
}

/// Words about a clean-up, the same on every page of the cube.
enum CubeWords {
    @MainActor static func amount(_ meter: EraseMeter?, isErasing: Bool) -> String {
        guard let p = meter?.progress else { return isErasing ? tr("Savatdan öçirilmoqda") : tr("Supurilmoqda") }
        let size = Format.progress(p.bytes, of: p.total)
        return size.done + " " + size.rest
    }
    @MainActor static func count(_ meter: EraseMeter, isErasing: Bool) -> String {
        let p = meter.progress
        if meter.wasStopped { return tr("Hozirgi narsa tugagaç töxtaydi") }
        let done = isErasing ? tr("\(p.count) tadan \(p.finished) tasi öçdi") : tr("\(p.count) tadan \(p.finished) tasi tayyor")
        guard let s = meter.secondsLeft(at: AppModel.uptime) else { return done }
        return done + ", " + (s < 60 ? tr("\(s) soniya qoldi") : tr("\(Int((Double(s) / 60).rounded(.up))) daqiqa qoldi"))
    }
    /// Some things never lie in the Trash, and their room is free already.
    static func trash(_ o: Outcome) -> String {
        guard !o.removed.isEmpty else { return " " }
        let trash = o.trashed.reduce(0) { $0 + $1.item.size }, rest = tr("Joy hali böşamadi")
        return o.bytes > trash ? tr("\(Format.size(o.bytes - trash)) darhol öçdi. \(rest)") : rest
    }
    static func room(_ o: Outcome) -> String {
        guard let r = o.room else { return " " }
        guard o.hasMadeRoom else { return tr("macOS bu joyni hali böş deb hisoblamayapti") }
        let before = Format.size(r.before), after = Format.size(r.after)
        // "It was 102 GB, now it is 102 GB" would read as if nothing had happened.
        return before == after ? tr("\(after) böş") : tr("Böş joy: \(before) edi, endi \(after).")
    }
    /// "Free" is said only when macOS really counts more room than before.
    static func free(_ o: Outcome) -> String { o.hasMadeRoom ? tr("\(Format.size(o.bytes)) böşadi") : tr("\(Format.size(o.bytes)) öçirildi") }
}

/// The figure above the cube.
struct CubeFigure: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.ui(fitting: 34, .light, digits: true))
            .foregroundStyle(CubeInk.strong)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText())
            .accessibilityAddTraits(.isHeader)
    }
}

/// What is on its way now, above the button that stops it.
struct CubeProgress: View {
    let name: String, done: Double
    var body: some View {
        VStack(spacing: 8) {
            // A name of any length must not move what is below it.
            Text(name.isEmpty ? " " : tr("Hozir: \(name)")).font(.ui(.note)).foregroundStyle(CubeInk.soft).lineLimit(1).truncationMode(.middle)
            ProgressLine(done: done).frame(width: 300)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// When a list was read, once that is no longer news, and the way to read it again.
struct CubeLooked: View {
    let isLooking: Bool, at: Date?
    /// Where the big button already says it.
    var canAsk = true
    let look: () -> Void
    var body: some View {
        if isLooking { LookingNow() } else {
            TimelineView(.everyMinute) { now in
                HStack(spacing: 12) {
                    if let at, now.date.timeIntervalSince(at) > 10 * 60 { Text(Format.looked(at, now: now.date)) }
                    if canAsk { Button(tr("Qayta tekşiriş"), action: look).buttonStyle(CubeLinkStyle()) }
                }
            }
        }
    }
}
