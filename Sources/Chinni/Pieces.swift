import ChinniCore
import SwiftUI

/// A few choices side by side, one of them on.
struct Capsules<Item: Hashable>: View {
    let items: [Item]
    let chosen: Item
    let title: (Item) -> String
    let choose: (Item) -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var pointed: Item?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { one in
                let isOn = one == chosen
                Button { choose(one) } label: {
                    Text(title(one))
                        .font(.ui(.note, isOn ? .semibold : .medium))
                        .foregroundStyle(isOn || pointed == one ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                        .padding(.horizontal, 14)
                        .frame(height: 24)
                        .background {
                            if isOn {
                                Capsule().fill(scheme == .dark ? .white.opacity(0.14) : .white)
                                    .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.12), radius: 2, y: 1)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { pointed = $0 ? one : pointed == one ? nil : pointed }
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(2)
        .background(.primary.opacity(scheme == .dark ? 0.08 : 0.06), in: Capsule())
    }
}

/// Lines are stacked by hand, because `Text` cannot set them closer than the font asks.
struct Headline: View {
    let text: String
    let size: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: DisplayType.lineGap(size)) {
            ForEach(text.components(separatedBy: "\n"), id: \.self) { Text($0).fixedSize() }
        }
        .display(fitting: size)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// What stayed where it was, and why.
struct FailureSheet: View {
    let failures: [RemovalFailure]
    let retry: (() -> Void)?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(tr("\(failures.count) tasi joyida qoldi")).display(.medium)
            Text(tr("Ularga tegilmadi. Sababi har birining tagida yozilgan.")).font(.ui(.body)).foregroundStyle(.soft).padding(.top, 6)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(failures, id: \.item.id) { f in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.item.fullName).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
                                Text(f.reason).font(.ui(.note)).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            Text(Format.size(f.item.size)).font(.ui(.note, digits: true)).foregroundStyle(.soft)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(height: 260)
            .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.vertical, 18)
            HStack(spacing: 12) {
                Spacer()
                Button(tr("Yopiş"), action: close).buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                if let retry { Button(tr("Qayta uriniş"), action: retry).buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction) }
            }
        }
        .padding(28)
        .frame(width: 520)
    }
}
