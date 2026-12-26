import ChinniCore
import SwiftUI

/// The sentence, what was understood of it, and what it found. Everything stays on this Mac.
@MainActor @Observable
final class SearchModel {
    struct Group: Identifiable, Equatable {
        var id: Phrase { header.title }
        let header: RowGroup
        let hits: [SearchIndex.Hit]
        /// Caches that stand right under their own worktree.
        let nested: Set<String>
    }

    var text = ""
    /// Goes up each time ⌘F asks for the keyboard.
    var focus = 0
    /// Goes up when ↓ in the sentence hands the keys over to the list.
    var walk = 0
    private(set) var parts: [SmartQuery.Part] = []
    private(set) var groups: [Group] = []
    private(set) var count = 0
    /// Words no name carries; the search went on without them.
    private(set) var ignored: Set<String> = []
    /// For an empty answer: what stands in the way, and names that come near.
    private(set) var ways: [Way] = []
    private(set) var nearest: [String] = []
    struct Way: Identifiable, Equatable {
        var id: String { part.id }
        let part: SmartQuery.Part
        let count: Int
    }
    /// True once the lists on screen answer the sentence in the field.
    private(set) var isSettled = true
    @ObservationIgnored private var query = SmartQuery("")
    @ObservationIgnored private var index = SearchIndex()
    @ObservationIgnored private var home = URL(filePath: "/")
    /// The last answer from Spotlight, so a finished scan does not ask it again.
    typealias Remembered = (sentence: String, items: [CleanItem])
    @ObservationIgnored private var files: Remembered?
    @ObservationIgnored var workspace: Workspace?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var preparing: Task<Void, Never>?

    /// Everything the sections know of, and what is ticked of it.
    @ObservationIgnored var elsewhere: () -> (known: Set<String>, on: Set<String>) = { ([], []) }

    var isBlank: Bool { text.allSatisfy(\.isWhitespace) }
    func text(without part: SmartQuery.Part) -> String { query.text(without: part) }

    /// Cleaned files leave the remembered answer too, or they would come back to the list.
    func forget(_ gone: Set<String>) { files?.items.removeAll { gone.contains($0.id) } }
    var remembered: Remembered? { files }
    /// And come back to it with a clean-up that was taken back, unless something else was asked since.
    func remember(_ old: Remembered, without gone: Set<String>) {
        guard files?.sentence == old.sentence else { return }
        files = old
        forget(gone)
    }

    func prepare(items: [CleanItem], apps: [InstalledApp], home: URL, showingIn model: SectionModel) {
        preparing?.cancel()
        preparing = Task {
            let index = await Task.detached(priority: .userInitiated) { SearchIndex(items: items, apps: apps, home: home) }.value
            guard !Task.isCancelled else { return }
            self.index = index
            self.home = home
            look(showingIn: model)
        }
    }

    func look(showingIn model: SectionModel) {
        task?.cancel()
        isSettled = false
        let sentence = text, index = index
        task = Task {
            let known = files?.sentence == sentence ? files?.items : isBlank ? [] : nil
            let first = await Self.answer(sentence, index, known ?? [], home)
            guard !Task.isCancelled else { return }
            // What the sections found comes at once; an empty list waits for the files too.
            if known != nil || !first.hits.isEmpty { show(first, in: model) } else { parts = first.query.parts; query = first.query }
            if known == nil, let workspace {
                // Not at every keystroke.
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                let found = await EverydayFiles(workspace).search(first.query)
                guard !Task.isCancelled else { return }
                files = (sentence, found)
                let full = await Self.answer(sentence, index, found, workspace.home)
                guard !Task.isCancelled else { return }
                show(full, in: model)
            }
            isSettled = true
        }
    }

    private struct Answer: Sendable {
        let query: SmartQuery, hits: [SearchIndex.Hit], groups: [Group], ignored: Set<String>, ways: [Way], nearest: [String]
    }

    nonisolated private static func answer(_ sentence: String, _ index: SearchIndex, _ files: [CleanItem], _ home: URL) async -> Answer {
        await Task.detached(priority: .userInitiated) {
            let index = index.adding(files, home: home)
            let query = index.query(sentence), hits = index.search(query)
            return Answer(query: query, hits: hits, groups: arrange(hits, order: query.order), ignored: Set(index.ignored(query).map(\.id)),
                          ways: hits.isEmpty ? index.obstacles(query).prefix(3).map { Way(part: $0.part, count: $0.count) } : [],
                          nearest: hits.isEmpty ? index.nearest(query) : [])
        }.value
    }

    private func show(_ answer: Answer, in model: SectionModel) {
        let hits = answer.hits
        query = answer.query
        parts = answer.query.parts
        groups = answer.groups
        ignored = answer.ignored
        ways = answer.ways
        nearest = answer.nearest
        count = groups.reduce(0) { $0 + $1.header.count }
        let apps = hits.compactMap(\.app)
        let (known, on) = elsewhere()
        // What is no longer on screen must not stay ticked. What a section has too is ticked here as it is there.
        model.show(hits.map(\.item) + apps.flatMap(\.leftovers), apps: apps, keeping: model.selection.subtracting(known).union(on))
    }

    /// Largest group first. An asked-for order ("eng katta 10 ta") is kept whole instead.
    nonisolated private static func arrange(_ hits: [SearchIndex.Hit], order: SmartQuery.Order?) -> [Group] {
        func group(_ title: Phrase, _ hits: [SearchIndex.Hit]) -> Group {
            let ids = Set(hits.map(\.id))
            var nested: Set<String> = [], rows: [SearchIndex.Hit] = []
            if order != nil { rows = hits } else {
                let caches = Dictionary(grouping: hits.filter { $0.item.parentID.map(ids.contains) == true }) { $0.item.parentID! }
                for hit in hits where hit.item.parentID.map(ids.contains) != true {
                    rows.append(hit)
                    rows += caches[hit.id] ?? []
                }
                nested = Set(caches.values.joined().map(\.id))
            }
            let size = hits.reduce(0) { $1.item.parentID.map(ids.contains) == true ? $0 : $0 + $1.size }
            return Group(header: RowGroup(title: title, items: rows.map(\.item), size: size), hits: rows, nested: nested)
        }
        if let order { return hits.isEmpty ? [] : [group(SmartQuery.label(order), hits)] }
        return Dictionary(grouping: hits) { Self.title($0.item) }.map { group($0, $1) }.sorted { $0.header.size > $1.header.size }
    }

    nonisolated private static func title(_ item: CleanItem) -> Phrase {
        switch item.kind {
        case .largeFile where item.size < LargeFileScanner.minimum: "Fayllar"
        case .worktree, .buildCache: "Loyiha nusxalari"
        case .agent, .pieces: "AI agentlar"
        case .junk: "Keraksiz fayllar"
        case .developer, .simulator, .tool: "Dasturçi axlati"
        case .largeFile: "Katta fayllar"
        case .copy: "Bir xil fayllar"
        case .application: "Ilovalar"
        case .leftover: "Ilova qoldiqlari"
        case .project, .thawed: "Loyihalar"
        }
    }
}

struct SearchView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app
    @State private var asking = false
    @FocusState private var focused: Bool

    var body: some View {
        let search = app.search, blank = search.isBlank
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                if blank { Spacer(minLength: 0) }
                SearchField(size: blank ? min(37, geo.size.width * 0.0405) : 30, focused: $focused)
                    .frame(width: blank ? geo.size.width * 0.375 : nil)
                    .padding(.trailing, blank ? 0 : 248)
                    .padding(.top, blank ? 0 : 44)
                if blank {
                    SearchHints(focus: { focused = true })
                        .frame(width: max(270, geo.size.width * 0.36), alignment: .leading)
                        .padding(.top, 14)
                        .transition(.opacity.animation(.easeOut(duration: 0.2)))
                    Spacer(minLength: 0)
                } else {
                    SearchResults(model: model) { asking = true }
                        .transition(.opacity.combined(with: .offset(y: 18)))
                }
            }
            .padding(.leading, blank ? Metrics.gutter : 20)
            .padding(.trailing, 28)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(.spring(duration: 0.5, bounce: 0.08), value: blank)
        }
        .confirmClean(isPresented: $asking, section: .search)
        .onAppear { focused = true }
        .onChange(of: search.focus) { focused = true }
    }
}

/// The question itself is the field: there is no box around it, only a line under the words.
private struct SearchField: View {
    let size: CGFloat
    var focused: FocusState<Bool>.Binding
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @State private var chosen: TextSelection?

    /// The first Esc only picks the sentence out, so one press too many never loses it. The second one clears.
    private func escape() {
        let text = app.search.text, all = text.startIndex..<text.endIndex
        if case .selection(let range) = chosen?.indices, range == all { app.ask("") } else if !all.isEmpty { chosen = TextSelection(range: all) }
    }

    var body: some View {
        let search = app.search
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 10) {
                TextField(tr("Qidiruv"), text: Binding(get: { search.text }, set: { app.ask($0) }), selection: $chosen, prompt: .noPrompt)
                    .textFieldStyle(.plain)
                    .hint(Section.search.headline, isShown: search.text.isEmpty)
                    .display(fitting: size)
                    .focused(focused)
                    .tint(Palette.mark(scheme))
                    .autocorrectionDisabled()
                    .onSubmit { app.readForSearch() }
                    .onExitCommand(perform: escape)
                    .onKeyPress(.downArrow) {
                        guard !search.groups.isEmpty else { return .ignored }
                        search.walk += 1
                        return .handled
                    }
                if !search.isBlank {
                    Button { app.ask(""); focused.wrappedValue = true } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .semibold)).frame(width: 28, height: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.soft)
                    .accessibilityLabel(tr("Tozalab qayta yoziş"))
                }
            }
            Rectangle()
                .fill(Palette.mark(scheme).opacity(focused.wrappedValue ? 0.75 : 0.25))
                .frame(height: 1.5)
                .animation(.easeOut(duration: 0.2), value: focused.wrappedValue)
        }
    }
}

private struct SearchHints: View {
    let focus: () -> Void
    @Environment(AppModel.self) private var app
    private static let forDevelopers: Phrase = "bir oydan beri oçilmagan loyiha nusxalari"
    private static let examples: [Phrase] = ["1 GB dan katta eski videolar", forDevelopers, "eng katta 10 ta fayl", "yarim yildan beri işlatilmagan ilovalar", "nimani öçirsam böladi"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Section.search.intro)
                .font(.ui(.strong)).lineSpacing(4).foregroundStyle(.soft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 18)
            ForEach(Self.examples.filter { app.showsDeveloper || $0 != Self.forDevelopers }, id: \.self) { example in
                SearchExample(text: example.text) { app.ask(example.text); focus() }
            }
            Text(tr("Yozganingiz va fayl nomlari şu Macʼdan taşqariga çiqmaydi."))
                .font(.ui(.note)).foregroundStyle(.soft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)
        }
    }

}

private struct SearchExample: View {
    let text: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(text).font(.ui(.body, .medium)).lineLimit(1)
                Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold))
                    .opacity(hovering ? 1 : 0).offset(x: hovering ? 0 : -5)
            }
            .frame(height: 32)
        }
        .buttonStyle(.words)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

private struct SearchResults: View {
    let model: SectionModel
    let clean: @MainActor @Sendable () -> Void
    @Environment(AppModel.self) private var app

    private func rows(_ search: SearchModel) -> [KeyRow] {
        search.groups.flatMap(\.hits).flatMap { hit in hit.app.map { KeyRow.of($0, in: model) } ?? (hit.item.verdict == .blocked ? [] : [KeyRow(hit.id)]) }
    }

    var body: some View {
        let search = app.search
        VStack(alignment: .leading, spacing: 0) {
            PartChips(parts: search.parts)
                .padding(.trailing, 236)
                .padding(.top, 12)
            SearchStatus(model: model)
                .padding(.trailing, 236)
                .padding(.top, 10)
                .padding(.bottom, 16)
            if search.groups.isEmpty {
                NothingFound(notice: model.notice)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(search.groups) { group in
                            SwiftUI.Section {
                                ForEach(group.hits) { hit in
                                    if let found = hit.app { AppRow(model: model, app: found) } else {
                                        ItemRow(model: model, item: hit.item, nested: group.nested.contains(hit.id))
                                    }
                                }
                            } header: { GroupHeader(model: model, group: group.header) }
                        }
                    }
                    .padding(.bottom, 8)
                }
                .modifier(Panel())
                .modifier(KeyWalk(rows: { rows(search) }, press: model.press, look: model.look, fold: model.unfold, leave: { search.focus += 1 }, enter: search.walk))
                CleanBar(count: model.selection.count, bytes: model.selectedSize, direct: model.selected.count(where: \.skipsTrash), action: clean)
                    .disabled(model.phase != .results)
            }
        }
    }
}

/// What Cubeam understood. Each piece can be taken back out of the sentence.
private struct PartChips: View {
    let parts: [SmartQuery.Part]
    @Environment(AppModel.self) private var app
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(parts) { part in
                    Button { app.ask(app.search.text(without: part)) } label: {
                        HStack(spacing: 6) {
                            Text(part.label).font(.ui(.note, .medium, digits: true)).strikethrough(app.search.ignored.contains(part.id))
                            Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(.soft)
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 26)
                        .background(.primary.opacity(0.06), in: Capsule())
                        .opacity(app.search.ignored.contains(part.id) ? 0.5 : 1)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(app.search.ignored.contains(part.id) ? tr("Bunday nom yöq, usiz qidirildi") : tr("Olib taşlaş"))
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.25), value: parts)
        }
        .scrollIndicators(.never)
        .frame(height: 26)
    }
}

private struct SearchStatus: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        let search = app.search, unread = app.unread
        HStack(spacing: 14) {
            if search.count > 0 {
                Text(tr("\(search.count) ta topildi, \(Format.size(model.found))")).font(.ui(.body, .medium, digits: true)).contentTransition(.numericText())
            }
            if app.isReading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                    Text(tr("Mac tekşirilmoqda")).font(.ui(.body)).foregroundStyle(.soft)
                }
                if model.phase == .scanning {
                    Button(tr("Töxtatiş")) { app.cancel(.search) }.buttonStyle(.words).font(.ui(.body))
                }
            } else if !unread.isEmpty, search.count > 0 {
                Text(tr("\(unread.map(\.title).joined(separator: ", ")) hali tekşirilmagan")).font(.ui(.body)).foregroundStyle(.soft).lineLimit(1)
                Button(tr("Tekşiriş")) { app.readForSearch() }.buttonStyle(.words).font(.ui(.body))
            }
        }
        .frame(height: 20)
    }
}

private struct NothingFound: View {
    let notice: Phrase?
    @Environment(AppModel.self) private var app

    var body: some View {
        let unread = !app.unread.isEmpty
        VStack(spacing: 8) {
            if app.isReading || !app.search.isSettled {
                Text(tr("Qidirilmoqda")).display(.large)
                Text(tr("Topilgani şu yerda körinadi.")).font(.ui(.body)).foregroundStyle(.soft)
            } else if !app.search.ways.isEmpty || !app.search.nearest.isEmpty {
                Text(tr("Bunday narsa topilmadi")).display(.large)
                NearMisses()
            } else if unread {
                Text(tr("Avval Macʼni körib çiqay")).display(.large)
                Text(tr("Bir marta tekşirilgaç, qidiruv darrov javob beradi. Heç narsa öçmaydi.")).font(.ui(.body)).foregroundStyle(.soft)
                Button(tr("Tekşiriş")) { app.readForSearch() }.buttonStyle(GlazeButtonStyle()).padding(.top, 16)
            } else {
                Text(tr("Bunday narsa topilmadi")).display(.large)
                Text(tr("Nomi, turi, hajmi va vaqti böyiça qidiradi"))
                    .font(.ui(.body)).foregroundStyle(.soft).multilineTextAlignment(.center).frame(maxWidth: 360)
                Text(tr("Mana bunday yozib köring:")).font(.ui(.body, .medium)).padding(.top, 16)
                ForEach(["eng katta 10 ta fayl", "1 GB dan katta eski videolar", "nimani öçirsam böladi"] as [Phrase], id: \.self) { e in
                    SearchExample(text: e.text) { app.ask(e.text); app.search.focus += 1 }
                }
            }
            if let notice { Text(notice.text).font(.ui(.note)).padding(.top, 8) }
        }
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 60)
    }
}

/// An empty answer still says what to change.
private struct NearMisses: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let search = app.search
        VStack(spacing: 10) {
            ForEach(search.ways) { way in
                row(tr("\(way.part.label) şarti bölmasa, \(way.count) ta topiladi"), tr("Şartni oliş")) { app.ask(search.text(without: way.part)) }
            }
            if search.ways.isEmpty {
                Text(tr("Şunga öxşaşlari bor:")).font(.ui(.body)).foregroundStyle(.soft)
                ForEach(search.nearest, id: \.self) { name in
                    Button(name) { app.ask(name) }.buttonStyle(.words).font(.ui(.body, .medium)).lineLimit(1)
                }
            }
            if !app.unread.isEmpty {
                row(tr("\(app.unread.map(\.title).joined(separator: ", ")) hali tekşirilmagan"), tr("Tekşiriş")) { app.readForSearch() }.padding(.top, 8)
            }
        }
    }

    private func row(_ text: String, _ action: String, _ press: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Text(text).font(.ui(.body)).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
            Button(action, action: press).buttonStyle(.words).font(.ui(.body, .medium)).fixedSize()
        }
    }
}
