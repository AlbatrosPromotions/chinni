import AppKit
import ChinniCore
import SwiftUI

/// What the panel stands on: the air of the main window, calmer, because there is more to read here.
struct BarRoom: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        LinearGradient(colors: scheme == .dark ? [Color([0.078, 0.122, 0.243]), Color([0.039, 0.067, 0.149])] : [Color([0.769, 0.827, 0.945]), Color([0.722, 0.784, 0.929])], startPoint: .top, endPoint: .bottom)
            .frame(width: BarFrame.size.width, height: BarFrame.size.height)
            .accessibilityHidden(true)
    }
}

/// A card among others, as bright as the side buttons of the main window.
struct Pane: ShapeStyle {
    func resolve(in e: EnvironmentValues) -> Color { .white.opacity(e.colorScheme == .dark ? 0.065 : 0.42) }
}

extension BarModel {
    /// The figures behind the small cube.
    var cube: CubeFacts {
        var f = note?.facts ?? CubeFacts()
        (f.isFree, f.looking, f.full, f.waiting) = (false, [], Float(used), Float(Double(waiting) / 1e9))
        if !isForDeveloper { f.hidden.formUnion([.agents, .developer, .ice]) }
        // In steps, or every look would move the cube by a hair.
        f.load = Float((pin?.load ?? load) * 10).rounded() / 10
        f.weight = weight > 0 ? 0.08 + 0.26 * Float(weight * 20).rounded() / 20 : 0
        return f
    }
    /// How much of the Mac is taken by whoever weighs on it: at the held second, or now when the headline is about that.
    private var weight: Double {
        if let pin { return pin.load > 0.5 || pin.isFrozen ? max(0.5, pin.load) : 0 }
        guard isWhole, let v = vitals else { return 0 }
        switch v.diagnosis.cause {
        case .processor, .heat, .housekeeping: return max(0.4, v.load.total)
        case .memory: return Double(v.memory.used) / Double(max(1, v.memory.total))
        default: return 0
        }
    }
    /// How the icon stands. With the panel shut only a light look is taken every now and then.
    var mood: CubeGlyph.Mood {
        if let v = vitals, isWhole {
            switch v.diagnosis.cause { case .processor, .heat, .memory, .disk: return .trouble; default: break }
        } else if glance.load > 0.85 || glance.memory.strain == .tight || glance.disk?.isTight == true { return .trouble }
        return (note?.junk ?? 0) > 0 || waiting > 0 ? .junk : .calm
    }
}

/// The cube of the main window, small. What the last check found keeps its slits open, and whatever weighs on the Mac right now is a layer of light under the disk.
struct BarCube: View {
    @Environment(BarModel.self) private var model
    @State private var hand = CubeHand()

    var body: some View {
        CubeView(facts: model.cube, hover: model.part, hand: hand, isMini: true, isCovered: model.page != nil) { p in
            if let s = p.section, !model.cube.hidden.contains(p) { BarControl.openMain(s.rawValue) }
        }
        .frame(width: BarFrame.cube.width, height: BarFrame.cube.height)
        .pointed { at in
            let p = hand.point(at: at).flatMap { model.cube.hidden.contains($0) ? nil : $0 }
            if model.part != p { model.part = p }
        }
        .accessibilityHidden(true)
    }
}
