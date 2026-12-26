import ChinniCore
import QuickLook
import QuickLookThumbnailing
import SwiftUI

/// Files with the same contents. The first one stays; the person may choose another to stay instead.
struct CopySet: Identifiable, Equatable {
    let id: String
    var kept: CleanItem
    /// Those whose removal frees space.
    var extras: [CleanItem]
    /// Copies that share their blocks with another file and so take no space of their own.
    var weightless: Int
    var size: Int64 { extras.reduce(0) { $0 + $1.size } }
    /// When the kept file shares its blocks, letting it go instead would free nothing.
    var canSwap: Bool { kept.kind.freesSpace }

    /// `items` as the scanner gives them: set by set, the best one to keep first.
    static func make(_ items: [CleanItem], keeping: [String: String]) -> [CopySet] {
        var order: [String] = [], sets: [String: [CleanItem]] = [:]
        for i in items {
            guard case .copy(let twin) = i.kind else { continue }
            if sets[twin.set] == nil { order.append(twin.set) }
            sets[twin.set, default: []].append(i)
        }
        return order.compactMap { id in
            let all = sets[id]!, kept = all.first { $0.id == keeping[id] } ?? all[0]
            let rest = all.filter { $0.id != kept.id }, extras = rest.filter(\.kind.freesSpace)
            return extras.isEmpty ? nil : CopySet(id: id, kept: kept, extras: extras, weightless: rest.count - extras.count)
        }
    }
}

private extension CleanItem.Kind {
    var freesSpace: Bool { if case .copy(let t) = self { t.freesSpace } else { true } }
}

struct CopiesList: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    let bar = InsideGroup(id: "copies" + group.title.text, title: group.title.text, section: .copies, items: group.sets.flatMap(\.extras), size: group.size, quick: group.quick.map(\.id)), isOpen = !app.inside.folded.contains(bar.id)
                    GroupBar(group: bar, isOpen: isOpen)
                    if isOpen {
                        ForEach(group.sets) { set in
                            CopyRow(model: model, set: set)
                            if set.id != group.sets.last?.id { Divider().padding(.leading, 96).padding(.trailing, 20) }
                        }
                    }
                }
            }
            .padding(.bottom, 64)
            .background(ThinScroller())
        }
        .modifier(KeyWalk(rows: { model.groups.filter { !app.inside.folded.contains("copies" + $0.title.text) }.flatMap(\.sets).flatMap { s in CopyRow.lines(s, isOpen: model.unfolded.contains(s.id)).map { KeyRow($0.id, in: s.id) } } }, press: model.press, look: model.look))
    }
}

private struct CopyRow: View {
    let model: SectionModel
    let set: CopySet

    /// More than this would push the next picture off the screen.
    private static let few = 4
    static func lines(_ set: CopySet, isOpen: Bool) -> [CleanItem] { isOpen || set.extras.count <= few ? set.extras : Array(set.extras.prefix(few - 1)) }

    var body: some View {
        let lines = Self.lines(set, isOpen: model.unfolded.contains(set.id))
        HStack(alignment: .top, spacing: 16) {
            Button { model.shown = set.kept.url } label: { Stack(url: set.kept.url) }
                .buttonStyle(.plain)
                .help(tr("Kattaroq köriş"))
                .accessibilityLabel(tr("Kattaroq köriş"))
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(set.kept.name).font(.ui(.body, .semibold)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 12)
                    Text(Format.size(set.size)).font(.ui(.body, .medium, digits: true))
                }
                Text(tr("\(set.extras.count + 1 + set.weightless) ta bir xil fayl, har biri \(Format.size(set.extras[0].size))"))
                    .font(.ui(.note)).foregroundStyle(.soft)
                    .padding(.top, 2).padding(.bottom, 6)
                CopyLine(model: model, set: set, item: set.kept)
                ForEach(lines) { CopyLine(model: model, set: set, item: $0) }
                if lines.count < set.extras.count {
                    Button(tr("Yana \(set.extras.count - lines.count) tasini körsatiş")) { model.unfold(set.id, true) }
                        .buttonStyle(.words).font(.ui(.note))
                        .padding(.leading, 28).frame(height: 28)
                }
                if set.weightless > 0 {
                    Text(tr("Yana \(set.weightless) tasi diskda alohida joy olmaydi, şuning uçun körsatilmadi."))
                        .font(.ui(.small)).foregroundStyle(.soft).padding(.leading, 28).padding(.top, 4)
                }
            }
        }
        .padding(.leading, 20).padding(.trailing, 20)
        .padding(.vertical, 14)
    }
}

/// One place the file lies in: either it stays, or it may be ticked.
private struct CopyLine: View {
    let model: SectionModel
    let set: CopySet
    let item: CleanItem

    var body: some View {
        let stays = item.id == set.kept.id, on = model.selection.contains(item.id)
        HStack(spacing: 9) {
            Tick(isOn: on, enabled: !stays)
            Text(place).font(.ui(.note)).foregroundStyle(on ? AnyShapeStyle(.soft) : AnyShapeStyle(.primary)).lineLimit(1).truncationMode(.middle)
                .strikethrough(on, color: .secondary)
            Spacer(minLength: 8)
            if !stays, set.canSwap {
                Button(tr("Şunisi qolsin")) { withAnimation(.snappy(duration: 0.28)) { model.keep(item, in: set) } }
                    .buttonStyle(.words).font(.ui(.note)).fixedSize()
            }
            RevealButton(url: item.url)
            Text(stays ? tr("joyida qoladi") : Format.ago(item.lastUsed) ?? "")
                .font(.ui(.note, stays ? .medium : .regular)).foregroundStyle(.soft).fixedSize().frame(minWidth: 92, alignment: .trailing)
        }
        .frame(height: 28)
        .overlay { Color.clear.modifier(KeyMark(id: item.id, radius: 7)).padding(.horizontal, -6) }
        .contentShape(Rectangle())
        .onTapGesture { model.toggle(item) }
        .contextMenu {
            RowMenu(model: model, item: item)
            if !stays, set.canSwap { Button(tr("Şunisi qolsin")) { withAnimation(.snappy(duration: 0.28)) { model.keep(item, in: set) } } }
        }
        .help(item.url.path)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(stays ? [] : on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.toggle(item) }
        .accessibilityAction(named: tr("Şunisi qolsin")) { if !stays, set.canSwap { model.keep(item, in: set) } }
    }

    /// The name is said again only where it differs.
    private var place: String { item.name == set.kept.name ? item.note.text : item.note.text + "/" + item.name }
}

// MARK: Pictures

/// The file's own picture, with the corners of its copies showing behind it.
private struct Stack: View {
    let url: URL
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            ForEach([2, 1], id: \.self) { i in
                shape.fill(Ground(light: 0.935, dark: 0.200))
                    .overlay { shape.strokeBorder(.primary.opacity(0.10)) }
                    .offset(x: Double(i) * 4, y: Double(i) * -4)
            }
            Thumbnail(url: url)
                .frame(width: 56, height: 56)
                .background(.dialog)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
        }
        .frame(width: 56, height: 56)
        .padding(.top, 8).padding(.trailing, 8)
        .contentShape(Rectangle())
    }
}

private struct Thumbnail: View {
    let url: URL
    @State private var image: NSImage?
    private static let made = {
        let c = NSCache<NSURL, NSImage>()
        c.countLimit = 400
        return c
    }()

    var body: some View {
        ZStack {
            if let image { Image(nsImage: image).resizable().aspectRatio(contentMode: .fill).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: image == nil)
        .task(id: url) {
            if let known = Self.made.object(forKey: url as NSURL) { image = known; return }
            let ask = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 84, height: 84), scale: 2, representationTypes: .thumbnail)
            let found = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: ask).nsImage
            guard !Task.isCancelled else { return }
            let picture = found ?? NSWorkspace.shared.icon(forFile: url.path)
            Self.made.setObject(picture, forKey: url as NSURL)
            image = picture
        }
    }
}
