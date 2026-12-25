import AppKit
import ChinniCore
import SwiftUI

/// The needles of one card, drawn up to a given moment. Changing `grown` in an animation lets the frost run in or melt away.
private struct FrostCanvas: View, Animatable {
    let frost: Frost
    var grown: Double
    nonisolated var animatableData: Double { get { grown } set { grown = newValue } }

    var body: some View {
        Canvas(opaque: false, rendersAsynchronously: false) { c, _ in
            guard grown > 0.001 else { return }
            let until = Float(grown * 1.06)
            var paths = [Path(), Path(), Path()], young = Path()
            for n in frost.needles where n.birth <= until {
                let i = n.width > 0.62 ? 0 : n.width > 0.36 ? 1 : 2
                let a = CGPoint(x: CGFloat(n.from.x), y: CGFloat(n.from.y)), b = CGPoint(x: CGFloat(n.to.x), y: CGFloat(n.to.y))
                paths[i].move(to: a); paths[i].addLine(to: b)
                if grown < 0.98, until - n.birth < 0.07 { young.move(to: a); young.addLine(to: b) }
            }
            for (i, look) in [(1.5, 0.95), (1.0, 0.78), (0.7, 0.56)].enumerated() {
                c.stroke(paths[i], with: .color(.white.opacity(look.1)), style: StrokeStyle(lineWidth: look.0, lineCap: .round))
            }
            c.stroke(young, with: .color(.white), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
        }
    }
}

/// Drops that run down the card while its ice melts.
private struct Drops: View {
    let size: CGSize
    let seed: UInt64
    var body: some View {
        TimelineView(.animation) { time in
            Canvas { c, _ in
                var dice = Frost.Dice(state: seed)
                let now = time.date.timeIntervalSinceReferenceDate
                for _ in 0..<9 {
                    let x = CGFloat(dice.between(0.05, 0.95)) * size.width, wide = CGFloat(dice.between(1.6, 3.4)), period = Double(dice.between(1.5, 3.4)), start = Double(dice.next())
                    let t = (now / period + start).truncatingRemainder(dividingBy: 1)
                    // Hangs, lets go, runs.
                    let y = CGFloat(pow(t, 2.6)) * (size.height + 14) - 4, tail = min(16, CGFloat(t * t) * 22)
                    var trail = Path()
                    trail.move(to: CGPoint(x: x, y: y - tail)); trail.addLine(to: CGPoint(x: x, y: y))
                    c.stroke(trail, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.55)]), startPoint: CGPoint(x: x, y: y - tail), endPoint: CGPoint(x: x, y: y)), lineWidth: wide * 0.8)
                    c.fill(Path(ellipseIn: CGRect(x: x - wide, y: y - wide, width: wide * 2, height: wide * 2.5)), with: .color(.white.opacity(0.85)))
                    c.fill(Path(ellipseIn: CGRect(x: x - wide * 0.5, y: y - wide * 0.1, width: wide, height: wide * 1.4)), with: .color(Color(red: 0.50, green: 0.70, blue: 0.86).opacity(0.75)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// One frozen project: a block of ice with the name showing through. The pointer melts a clear spot into the frost, like a finger on a window.
struct IceCard: View {
    let item: Frozen
    let fate: FreezerModel.Fate?
    let isFresh: Bool
    let isFree: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = 0.0
    @State private var pointer: CGPoint?
    @State private var warmth = 0.0
    private let frost: Frost

    static let size = CGSize(width: 226, height: 138)
    private static var known: [String: Frost] = [:]

    init(item: Frozen, fate: FreezerModel.Fate?, isFresh: Bool, isFree: Bool) {
        self.item = item; self.fate = fate; self.isFresh = isFresh; self.isFree = isFree
        // The same project always freezes in the same pattern.
        if let f = Self.known[item.name] { frost = f } else {
            frost = .card([Float(Self.size.width), Float(Self.size.height)], seed: item.name.utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 })
            Self.known[item.name] = frost
        }
    }

    private var ice: Double {
        switch fate {
        case .melting(let p): 1 - p.share
        case .back: 0
        default: 1
        }
    }
    private var isBack: Bool { if case .back = fate { true } else { false } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous), dark = scheme == .dark
        ZStack(alignment: .topLeading) {
            shape.fill(LinearGradient(colors: dark ? [Color(red: 0.180, green: 0.285, blue: 0.400), Color(red: 0.095, green: 0.160, blue: 0.255)]
                                      : [Color(red: 0.800, green: 0.890, blue: 0.955), Color(red: 0.640, green: 0.775, blue: 0.885)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .opacity(0.25 + 0.75 * ice)
                .background(dark ? Color(red: 0.075, green: 0.092, blue: 0.150) : Color(red: 0.995, green: 0.995, blue: 0.992), in: shape)
                .animation(.easeOut(duration: 0.4), value: ice)
            // Light lying across the block.
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.30), .init(color: .white.opacity(dark ? 0.07 : 0.30), location: 0.36),
                                   .init(color: .white.opacity(dark ? 0.03 : 0.14), location: 0.52), .init(color: .white.opacity(0), location: 0.56)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(ice)
            FrostCanvas(frost: frost, grown: grown)
                .opacity(dark ? 0.62 : 0.95)
                .mask { window }
                .allowsHitTesting(false)
            if case .melting = fate, !reduceMotion { Drops(size: Self.size, seed: 5).mask { LinearGradient(stops: [.init(color: .white.opacity(0.15), location: 0.42), .init(color: .white, location: 0.60)], startPoint: .leading, endPoint: .trailing) } }
            content
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.34 : 0.95), .white.opacity(dark ? 0.06 : 0.35)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2).opacity(0.3 + 0.7 * ice) }
        .overlay { shape.strokeBorder(dark ? .white.opacity(0.08) : Color(red: 0.24, green: 0.42, blue: 0.58).opacity(0.18)) }
        .shadow(color: (dark ? .black : Color(red: 0.16, green: 0.33, blue: 0.48)).opacity(dark ? 0.32 : 0.20), radius: 9, y: 5)
        .contentShape(shape)
        .onContinuousHover { phase in
            if case .active(let p) = phase {
                pointer = p
                if warmth == 0 { withAnimation(.easeOut(duration: 0.7)) { warmth = 1 } }
            } else { withAnimation(.easeIn(duration: 1.6)) { warmth = 0 } }
        }
        .contextMenu {
            if !isBack {
                Button(tr("Finderʼda körsatiş")) { NSWorkspace.shared.activateFileViewerSelecting([item.archive]) }
                if item.isTaken { Button(tr("Soliştiriş va ortiqça nusxani oliş")) { app.dropSpare(item) }.disabled(!isFree) }
            }
        }
        .onAppear {
            guard ice > 0 else { grown = 0; return }
            if isFresh, !reduceMotion { withAnimation(.easeInOut(duration: 2.0).delay(0.35)) { grown = 1 } } else { grown = 1 }
        }
        #if DEBUG
        // A picture of the spot a pointer would melt.
        .onAppear { if ProcessInfo.processInfo.environment["CHINNI_WARM"] != nil { pointer = CGPoint(x: 176, y: 44); warmth = 1 } }
        #endif
        .onChange(of: ice) { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) { grown = ice } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(item.name)
    }

    /// Thick at the edges, thin over the words, and gone where the pointer warms it.
    private var window: some View {
        ZStack {
            Rectangle().fill(RadialGradient(stops: [.init(color: .white.opacity(0.20), location: 0), .init(color: .white.opacity(0.34), location: 0.45), .init(color: .white, location: 1)],
                                            center: UnitPoint(x: 0.40, y: 0.42), startRadius: 0, endRadius: 150))
            if let pointer {
                Circle().fill(RadialGradient(colors: [.black, .black.opacity(0.85), .clear], center: .center, startRadius: 0, endRadius: 46))
                    .frame(width: 92, height: 92)
                    .scaleEffect(0.35 + 0.65 * warmth)
                    .opacity(warmth)
                    .position(pointer)
                    .blendMode(.destinationOut)
            }
        }
        .compositingGroup()
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(item.name).font(.ui(.lead, .semibold)).lineLimit(1).truncationMode(.middle)
            subtitle.font(.ui(.note, digits: true)).foregroundStyle(.primary.opacity(0.72)).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
            Spacer(minLength: 0)
            HStack(alignment: .center) {
                foot
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var subtitle: Text {
        switch fate {
        case .failed(let why): Text(why).foregroundStyle(Warn())
        case .back(let url, let isElsewhere): Text(isElsewhere ? tr("Yangi joyga qöyildi: \(place(url))") : tr("Joyiga qaytdi: \(place(url.deletingLastPathComponent()))"))
        default:
            if item.isTaken { Text(tr("Eski joyida şu nomli papka turibdi")) }
            else if let r = item.record { Text("\(Format.size(r.took)) → \(Format.size(item.archiveSize))") }
            else { Text(Format.size(item.archiveSize)) }
        }
    }
    private func place(_ url: URL) -> String { url.path.replacingOccurrences(of: app.workspace.home.path, with: "~") }

    @ViewBuilder private var foot: some View {
        switch fate {
        case .melting(let p):
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(p.step == .checking ? tr("Soliştirilmoqda") : tr("Eritilmoqda")).font(.ui(.note, .medium))
                    Spacer()
                    Button { app.freezer.stop() } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 20, height: 20).background(.primary.opacity(0.10), in: Circle()).contentShape(Circle()) }
                        .buttonStyle(.plain).help(tr("Töxtatiş")).accessibilityLabel(tr("Töxtatiş"))
                }
                GeometryReader { g in
                    Capsule().fill(.primary.opacity(0.12)).overlay(alignment: .leading) { Capsule().fill(Palette(.freezer).mark(scheme)).frame(width: g.size.width * p.share) }
                }
                .frame(height: 4)
                .animation(.easeOut(duration: 0.2), value: p.share)
            }
        case .comparing:
            ProgressView().controlSize(.small)
            Text(tr("Soliştirilmoqda")).font(.ui(.note, .medium)).padding(.leading, 4)
            Spacer()
        case .back(let url, _):
            Image(systemName: "checkmark.circle.fill").font(.system(size: 15)).foregroundStyle(Palette(.freezer).mark(scheme)).transition(.scale.combined(with: .opacity))
            Spacer()
            Button(tr("Finderʼda körsatiş")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }.buttonStyle(IceButtonStyle())
        default:
            Text(Format.ago(item.record?.frozenAt).map { tr("Muzda: \($0)") } ?? "").font(.ui(.small)).foregroundStyle(.primary.opacity(0.62)).lineLimit(1)
            Spacer(minLength: 6)
            Button(tr("Qaytariş")) { app.thaw(item) }.buttonStyle(IceButtonStyle()).disabled(!isFree)
        }
    }
}

/// Small and solid, so that it stays readable on ice.
struct IceButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(.note, .semibold))
            .foregroundStyle(scheme == .dark ? .white : Color(red: 0.10, green: 0.24, blue: 0.37))
            .padding(.horizontal, 13)
            .frame(height: 28)
            .background(scheme == .dark ? Color(red: 0.27, green: 0.37, blue: 0.49).opacity(hovering ? 1 : 0.92) : .white.opacity(hovering ? 1 : 0.90), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(scheme == .dark ? 0.16 : 0.9)) }
            .shadow(color: .black.opacity(scheme == .dark ? 0.2 : 0.10), radius: 4, y: 2)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: hovering)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}
