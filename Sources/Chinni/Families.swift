import ChinniCore
import SwiftUI

/// Tells what the agents left by kind, and shows one kind when it is clicked.
/// The line under each is its share of everything found; the painted part of it is what is ticked.
struct FamilyStrip: View {
    let model: SectionModel
    @Namespace private var marker
    @State private var grown = false

    var body: some View {
        HStack(spacing: 2) {
            tab(nil, tr("Hammasi"), model.found, order: 0)
            ForEach(Array(model.families.enumerated()), id: \.element.id) { i, share in
                tab(share.id, share.id.title, share.size, order: i + 1)
            }
        }
        .padding(4)
        // Solid, because the plate rests behind it.
        .modifier(Panel())
        .padding(.bottom, 12)
        .onAppear { grown = true }
        .accessibilityElement(children: .contain)
    }

    private func tab(_ family: AgentFamily?, _ title: String, _ size: Int64, order: Int) -> some View {
        FamilyTab(title: title, size: size, share: Double(size) / Double(max(1, model.found)), ticked: Double(model.ticked(family)) / Double(max(1, model.found)),
                  isCurrent: model.family == family, grown: grown, order: order, marker: marker) {
            // A second click on the same kind leads back to everything.
            withAnimation(.spring(duration: 0.38, bounce: 0.14)) { model.family = model.family == family ? nil : family }
        }
    }
}

private struct FamilyTab: View {
    let title: String
    let size: Int64
    let share: Double
    let ticked: Double
    let isCurrent: Bool
    let grown: Bool
    let order: Int
    let marker: Namespace.ID
    let action: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.ui(.note, isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(Format.size(size))
                    .font(.ui(.strong, .semibold, digits: true))
                    .contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.8)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.primary.opacity(0.08))
                        line(share, in: geo.size.width).fill(palette.mark(scheme).opacity(0.32))
                        line(ticked, in: geo.size.width).fill(palette.mark(scheme))
                    }
                }
                .frame(height: 3)
                .padding(.top, 3)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(palette.mark(scheme).opacity(scheme == .dark ? 0.20 : 0.11))
                        .matchedGeometryEffect(id: "kind", in: marker)
                } else if hovering {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.primary.opacity(0.045))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .animation(.spring(duration: 0.45), value: ticked)
        .animation(still ? nil : .spring(duration: 0.8, bounce: 0.1).delay(0.25 + Double(order) * 0.06), value: grown)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
    }

    /// Even a sliver stays visible, as long as there is something.
    private func line(_ part: Double, in width: CGFloat) -> some Shape {
        Capsule().size(width: grown && part > 0 ? max(3, width * min(1, part)) : 0, height: 3)
    }
}
