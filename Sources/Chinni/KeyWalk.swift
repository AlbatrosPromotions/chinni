import ChinniCore
import SwiftUI

/// A stop for the arrow keys, and the row of the lazy list that has to be on screen for it.
struct KeyRow: Equatable {
    let id: String
    let place: String
    init(_ id: String, in place: String? = nil) { self.id = id; self.place = place ?? id }

    @MainActor static func of(_ groups: [RowGroup]) -> [KeyRow] { groups.flatMap(\.items).filter { $0.verdict != .blocked }.map { KeyRow($0.id) } }
    @MainActor static func of(_ apps: [InstalledApp], in model: SectionModel) -> [KeyRow] { apps.flatMap { of($0, in: model) } }
    @MainActor static func of(_ app: InstalledApp, in model: SectionModel) -> [KeyRow] {
        (app.app.verdict == .blocked ? [] : [KeyRow(app.id)]) + (model.unfolded.contains(app.id) ? app.leftovers : []).filter { $0.verdict != .blocked }.map { KeyRow($0.id, in: app.id) }
    }
}

extension EnvironmentValues {
    /// The row the keys are at, nil while only the pointer is used.
    @Entry var keyRow: String?
}

/// ↑ and ↓ walk through a list, Return ticks the row, Space shows the file or ticks what cannot be shown, → and ← open and close it. Nothing shows until the first key.
struct KeyWalk: ViewModifier {
    /// Asked at each key, so drawing the list never pays for it.
    let rows: () -> [KeyRow]
    let press: (String) -> Void
    var look: (String) -> Bool = { _ in false }
    var fold: (String, Bool) -> Void = { _, _ in }
    /// Up from the first row. Search goes back to its sentence.
    var leave: (() -> Void)?
    /// Goes up when somebody else hands the keys over. The list takes them by itself when nobody can.
    var enter: Int?
    @State private var at: String?
    @FocusState private var hasKeys: Bool

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content
                .environment(\.keyRow, hasKeys ? at : nil)
                .focusable()
                .focusEffectDisabled()
                .focused($hasKeys)
                .onKeyPress(.downArrow) { move(1, proxy) }
                .onKeyPress(.upArrow) { move(-1, proxy) }
                .onKeyPress(.rightArrow) { turn(true) }
                .onKeyPress(.leftArrow) { turn(false) }
                .onKeyPress(.escape) {
                    guard at != nil else { return .ignored }
                    at = nil
                    leave?()
                    return .handled
                }
                .onKeyPress(keys: [.space, .return], phases: .down) { key in
                    guard let at, rows().contains(where: { $0.id == at }) else { return .ignored }
                    if key.key != .space || !look(at) { press(at) }
                    return .handled
                }
        }
        .onAppear { if enter == nil { hasKeys = true } }
        .onChange(of: enter) {
            at = rows().first?.id
            hasKeys = true
        }
    }

    private func turn(_ open: Bool) -> KeyPress.Result {
        guard let at else { return .ignored }
        fold(at, open)
        return .handled
    }

    private func move(_ step: Int, _ proxy: ScrollViewProxy) -> KeyPress.Result {
        let rows = rows()
        guard !rows.isEmpty else { return .ignored }
        guard let now = rows.firstIndex(where: { $0.id == at }) else {
            at = rows[step > 0 ? 0 : rows.count - 1].id
            show(step > 0 ? 0 : rows.count - 1, rows, step, proxy)
            return .handled
        }
        if now + step < 0, let leave {
            at = nil
            leave()
            return .handled
        }
        let next = min(rows.count - 1, max(0, now + step))
        at = rows[next].id
        show(next, rows, step, proxy)
        return .handled
    }

    /// One row further than asked: going up, the pinned heading of a group would cover the row itself.
    private func show(_ i: Int, _ rows: [KeyRow], _ step: Int, _ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.16)) {
            if i == 0 { proxy.scrollTo(rows[0].place, anchor: .bottom) } else { proxy.scrollTo(rows[min(rows.count - 1, max(0, i + step))].place) }
        }
    }
}

/// The frame around the row the keys are at.
struct KeyMark: ViewModifier {
    let id: String
    var radius: CGFloat = 10
    @Environment(\.keyRow) private var at
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.overlay {
            if at == id { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Palette.mark(scheme), lineWidth: 2).allowsHitTesting(false) }
        }
    }
}
