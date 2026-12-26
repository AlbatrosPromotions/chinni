import ChinniCore
import SwiftUI

struct AssistantView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        let a = app.assistant
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                switch a.stage {
                case .connect: ConnectView(width: geo.size.width).transition(.phase)
                // One view, so the question stays where it was written while it is being answered.
                case .ask, .gather, .waiting: AskView(model: model, width: geo.size.width).transition(.phase)
                case .review: ReviewView().transition(.phase)
                case .plan: PlanView(model: model).transition(.phase)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .animation(.easeInOut(duration: 0.4), value: a.stage)
        }
    }
}

/// A line under the words instead of a box around them.
private struct Underline: View {
    let isOn: Bool
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Rectangle().fill(Palette.mark(scheme).opacity(isOn ? 0.75 : 0.25)).frame(height: 1.5)
            .animation(.easeOut(duration: 0.2), value: isOn)
    }
}

private struct Trouble: View {
    let text: Phrase
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 12, weight: .semibold))
            Text(text.text).font(.ui(.body, .medium)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Warn())
        .accessibilityElement(children: .combine)
    }
}

/// Words that do something, with an arrow that comes out under the pointer.
private struct ArrowRow: View {
    let text: String
    var symbol = "arrow.right"
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(text).font(.ui(.body, .medium)).lineLimit(1)
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                    .opacity(hovering ? 1 : 0).offset(x: hovering ? 0 : -5)
            }
            .frame(height: 32)
        }
        .buttonStyle(.words)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
    }
}

// MARK: The key

private struct ConnectView: View {
    let width: CGFloat
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var a = app.assistant
        VStack(alignment: .leading, spacing: 0) {
            Headline(text: tr("Yordamçingizni\nulang"), size: min(42, width * 0.046))
            Text(tr("Kalitsiz ham Cubeam töliq işlaydi")).font(.ui(.strong)).foregroundStyle(.soft).padding(.top, 10)
            HStack(alignment: .firstTextBaseline) {
                Step(number: 1, title: tr("Kalit oling"), isDone: a.pastedOwner != nil)
                Spacer(minLength: 8)
                Text(tr("bir savol narxi")).font(.ui(.small)).foregroundStyle(.soft)
            }
            .padding(.top, 26)
            VStack(spacing: 0) {
                ForEach(AIProvider.allCases) { p in
                    if p != AIProvider.allCases.first { Divider().padding(.leading, 46) }
                    ProviderRow(provider: p, isMatch: a.pastedOwner == p)
                }
            }
            .modifier(Panel())
            .padding(.top, 10)
            Step(number: 2, title: tr("Şu yerga qöying")).padding(.top, 24)
            HStack(spacing: 10) {
                Image(systemName: "key").font(.system(size: 13, weight: .medium)).foregroundStyle(focused ? AnyShapeStyle(Palette.mark(scheme)) : AnyShapeStyle(.soft)).frame(width: 26)
                SecureField(tr("API kalit"), text: $a.pasted, prompt: .noPrompt)
                    .textFieldStyle(.plain).hint(tr("API kalit"), isShown: a.pasted.isEmpty).font(.ui(.lead)).focused($focused)
                    .disabled(a.isChecking)
                    .onSubmit { a.connect() }
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .modifier(Panel())
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Palette.mark(scheme).opacity(focused ? 0.75 : 0), lineWidth: 1.5) }
            .animation(.easeOut(duration: 0.2), value: focused)
            .padding(.top, 10)
            verdict.padding(.top, 10)
            HStack(spacing: 10) {
                Button(a.isChecking ? tr("Tekşirilmoqda") : tr("Ulaş")) { a.connect() }
                    .buttonStyle(GlazeButtonStyle())
                    .disabled(a.pastedOwner == nil || a.isChecking)
                if a.provider != nil { Button(tr("Bekor qiliş")) { a.leaveConnecting() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction) }
            }
            .padding(.top, 14)
        }
        .frame(width: max(272, width * 0.375), alignment: .leading)
        .padding(.leading, Metrics.gutter)
        .frame(maxHeight: .infinity, alignment: .leading)
        .onAppear { focused = true }
        .onChange(of: a.focus) { focused = true }
        // The field gives the keyboard away while the key is checked, and a refused key is replaced right there.
        .onChange(of: a.isChecking) { if !a.isChecking { focused = true } }
        .onDisappear { a.leaveConnecting() }
    }

    /// Says at once whose key it is, before anything leaves the Mac.
    @ViewBuilder private var verdict: some View {
        let a = app.assistant
        Group {
            if let trouble = a.trouble { Trouble(text: trouble) } else {
                switch a.pastedKind {
                case .empty: note(tr("Şu Macʼda turadi, faqat egasiga yuboriladi"), symbol: "lock").help(tr("Kalit faqat şu Macʼning Keychainʼida turadi va faqat egasiga yuboriladi."))
                case .key(let p):
                    // What it costs and what becomes of the words is said in full before anything is sent.
                    VStack(alignment: .leading, spacing: 4) {
                        note(tr("Bu \(p.name) kaliti."), symbol: "checkmark", isGood: true)
                        note(ProviderRow.terms(p))
                    }
                case .unknown:
                    VStack(alignment: .leading, spacing: 8) {
                        note(tr("Bu kimning kaliti?"), symbol: "questionmark.circle")
                        HStack(spacing: 6) {
                            ForEach(AIProvider.allCases) { p in
                                Button(p.name) { a.owner = p }
                                    .buttonStyle(QuietButtonStyle())
                                    .overlay { Capsule().strokeBorder(Palette.mark(scheme).opacity(a.owner == p ? 1 : 0), lineWidth: 1.5) }
                                    .fixedSize()
                            }
                        }
                    }
                case .admin(let p): Trouble(text: "Bu \(p.name) hisobini boşqaradigan admin kaliti, u savolga javob bermaydi. Oddiy API kalit yarating.")
                case .subscription: Trouble(text: "Bu obunaga kiriş belgisi, API kalit emas. Anthropic uni boşqa ilovalarda işlatişga ruxsat bermaydi.")
                case .broken: note(tr("Bu kalitga öxşamaydi. Uni böş joysiz, töliq nusxalang."))
                }
            }
        }
        .frame(minHeight: 34, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: a.pastedKind)
    }
    private func note(_ s: String, symbol: String? = nil, isGood: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.system(size: 11, weight: isGood ? .bold : .medium)) }
            Text(s).font(.ui(.note, isGood ? .semibold : .regular)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isGood ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
    }
}

private struct Step: View {
    let number: Int, title: String
    var isDone = false
    var body: some View {
        HStack(spacing: 8) {
            Group { if isDone { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) } else { Text(verbatim: "\(number)").font(.ui(.small, .semibold)) } }
                .foregroundStyle(.white).frame(width: 20, height: 20).background(Palette.glaze.gradient, in: Circle())
            Text(title).font(.ui(.strong, .semibold))
        }
        .accessibilityElement(children: .combine)
    }
}

/// Opens the page where that company gives out keys.
private struct ProviderRow: View {
    let provider: AIProvider
    let isMatch: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var hovering = false

    var body: some View {
        Button { NSWorkspace.shared.open(provider.keysPage) } label: {
            HStack(spacing: 8) {
                SettingTile(symbol: isMatch ? "key.fill" : "key", isOn: isMatch, size: 26)
                VStack(alignment: .leading, spacing: 1) {
                    Text(provider.name).font(.ui(.body, .semibold))
                    Text(short).font(.ui(.small)).foregroundStyle(.soft)
                }
                .lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                Text(price).font(.ui(.small, digits: true)).foregroundStyle(.soft).lineLimit(1).fixedSize()
                Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Palette.mark(scheme))
                    .offset(x: hovering ? 1 : 0, y: hovering ? -1 : 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 50)
            .background(.primary.opacity(hovering ? 0.045 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .help(Self.terms(provider))
        .accessibilityLabel("\(provider.name), \(tr("Kalit oliş"))")
        .accessibilityHint(Self.terms(provider))
    }

    private var price: String {
        let all = provider.models.map(AssistantModel.usual)
        return Format.money(all.min()!, to: all.max()!)
    }
    private var short: String {
        switch provider {
        case .claude: tr("Max obunasida bor")
        case .openai: tr("Alohida tölanadi")
        case .gemini: tr("Tekin darajasi bor")
        }
    }
    static func terms(_ p: AIProvider) -> String {
        switch p {
        case .claude: tr("Max, Ultra va Team obunasiga oylik API puli kiradi, uni claude.ai sozlamalarida yoqiş kerak.")
        case .openai: tr("ChatGPT obunasi bunga kirmaydi, API hisobi alohida töldiriladi.")
        case .gemini: tr("Tekin darajasi bor. Unda Google yuborilgan narsadan öz modellarini yaxşilaşda foydalanadi, pullikda yöq.")
        }
    }
}

// MARK: The question

private struct AskView: View {
    let model: SectionModel
    let width: CGFloat
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool
    private static let examples: [Phrase] = ["Videoga 50 GB joy kerak", "Mac nega sekin?", "Qaysi ilovalar menga kerak emas?", "Tugagan loyihalardan nima qoldi?"]

    var body: some View {
        @Bindable var a = app.assistant
        let blank = a.question.allSatisfy(\.isWhitespace), working = a.stage != .ask
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 40)
            if working {
                Text(a.asked).display(.large).lineLimit(5).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                AnswerComing(model: model).padding(.top, 20)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    TextField(tr("Savol"), text: $a.question, prompt: .noPrompt, axis: .vertical)
                        .textFieldStyle(.plain)
                        .hint(Section.assistant.headline, isShown: a.question.isEmpty)
                        .display(fitting: blank ? min(42, width * 0.046) : 28)
                        .lineLimit(1...5)
                        .focused($focused)
                        .tint(Palette.mark(scheme))
                        .onSubmit { a.start() }
                    Underline(isOn: focused)
                }
                if let trouble = a.trouble {
                    Trouble(text: trouble).padding(.top, 14)
                    if a.troubleIsKey { Button(tr("Boşqa kalit qöyiş")) { a.addKey() }.buttonStyle(QuietButtonStyle()).padding(.top, 10) }
                }
                if blank {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(Section.assistant.intro)
                            .font(.ui(.strong)).lineSpacing(4).foregroundStyle(.soft)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 14).padding(.bottom, 16)
                        ForEach(Self.examples, id: \.self) { e in ArrowRow(text: e.text) { a.start(e.text) } }
                    }
                    .transition(.opacity.animation(.easeOut(duration: 0.2)))
                } else {
                    Button(a.trouble == nil ? tr("Reja tuziş") : tr("Qayta söraş")) { a.start() }
                        .buttonStyle(GlazeButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .padding(.top, 22)
                        .transition(.opacity.animation(.easeOut(duration: 0.2)))
                }
                ModelLine().padding(.top, 24)
            }
            Spacer(minLength: 40)
        }
        .frame(width: max(272, width * 0.375), alignment: .leading)
        .padding(.leading, Metrics.gutter)
        .frame(maxHeight: .infinity, alignment: .leading)
        .animation(.spring(duration: 0.45, bounce: 0.06), value: blank)
        .animation(.easeOut(duration: 0.3), value: working)
        .animation(.easeOut(duration: 0.25), value: a.draft)
        .onAppear { focused = true }
        .onChange(of: a.focus) { focused = true }
    }
}

/// Asked before a key leaves the Keychain.
struct PartingKey: ViewModifier {
    @Binding var provider: AIProvider?
    @Environment(AppModel.self) private var app
    func body(content: Content) -> some View {
        content.confirmationDialog(tr("\(provider?.name ?? "") kaliti Keychainʼdan öçirilsinmi?"), isPresented: Binding(get: { provider != nil }, set: { if !$0 { provider = nil } })) {
            Button(tr("Kalitni öçiriş"), role: .destructive) { if let p = provider { app.assistant.forget(p) } }
            Button(tr("Bekor qiliş"), role: .cancel) {}
        } message: { Text(tr("Kalit \(provider?.company ?? "") hisobida qoladi. Uni butunlay bekor qiliş uçun hisob sahifasida öçiring.")) }
    }
}

/// Which AI, and what it costs. Everything about the connection is behind it.
private struct ModelLine: View {
    /// The price of this very question, once it is known what goes with it.
    var price: Double?
    @Environment(AppModel.self) private var app
    @State private var hovering = false
    @State private var parting: AIProvider?

    var body: some View {
        let a = app.assistant
        HStack(spacing: 6) {
            Menu {
                ForEach(a.connected) { p in
                    SwiftUI.Section(p.name) {
                        ForEach(p.models) { m in
                            Toggle(isOn: Binding(get: { a.provider == p && a.model == m }, set: { if $0 { a.use(p, m) } })) {
                                Text(tr("\(m.name), bir savol ≈ \(Format.money(AssistantModel.usual(m)))"))
                            }
                        }
                    }
                }
                Divider()
                Button(tr("Kalit qöşiş…")) { a.addKey() }
                ForEach(a.connected) { p in Button(tr("\(p.name) kalitini öçiriş…"), role: .destructive) { parting = p } }
            } label: {
                HStack(spacing: 5) {
                    Text([a.provider?.name, a.model.name].compactMap(\.self).joined(separator: " ")).font(.ui(.note, .medium))
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .foregroundStyle(hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.soft))
                .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .onHover { hovering = $0 }
            Text(cost).font(.ui(.note, digits: true)).foregroundStyle(.soft).lineLimit(1)
        }
        .modifier(PartingKey(provider: $parting))
    }

    private var cost: String {
        let a = app.assistant, spent = a.spending.total(), one = Format.money(price ?? AssistantModel.usual(a.model))
        return spent > 0 ? tr("≈ \(one) · bu oy \(Format.money(spent))") : tr("bir savol ≈ \(one)")
    }
}

/// From sending to the last word: the answer grows where the examples were.
private struct AnswerComing: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let a = app.assistant, d = a.draft
        VStack(alignment: .leading, spacing: 0) {
            if a.stage == .gather {
                status(model.phase == .scanning ? tr("Cubeam avval Macʼni körib çiqyapti") : tr("Mac holati ölçanyapti"))
                if model.phase == .scanning {
                    BigSize(bytes: model.progress.bytesFound, size: 40, counting: true).padding(.top, 10)
                }
            } else if d.answer.isEmpty {
                TimelineView(.periodic(from: a.began, by: 1)) { t in
                    let s = Int(t.date.timeIntervalSince(a.began))
                    status(s < 4 ? tr("\(a.provider?.name ?? "") öylayapti") : tr("\(a.provider?.name ?? "") öylayapti, \(s) soniya"))
                }
            } else {
                // New words just appear. Faded in, each piece would show the old and the new text on top of each other.
                Text(d.answer).font(.ui(.lead)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                    .transaction { $0.animation = nil }
                    .geometryGroup()
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array(d.titles.enumerated()), id: \.offset) { _, title in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            RoundedRectangle(cornerRadius: 1).fill(Palette.mark(scheme)).frame(width: 10, height: 2).offset(y: -4)
                            Text(title).font(.ui(.body, .medium)).lineLimit(2).transaction { $0.animation = nil }.geometryGroup()
                        }
                        .transition(.opacity.combined(with: .offset(y: 8)))
                    }
                }
                .padding(.top, 18)
            }
            Button(tr("Töxtatiş")) { a.stop() }
                .buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction).padding(.top, 24)
        }
        .animation(.easeOut(duration: 0.25), value: d)
    }
    private func status(_ s: String) -> some View {
        Text(s).font(.ui(.strong, digits: true)).foregroundStyle(.soft).contentTransition(.numericText())
            .transition(.asymmetric(insertion: .opacity, removal: .identity))
    }
}

// MARK: What will be sent

private struct ReviewView: View {
    @Environment(AppModel.self) private var app
    @State private var isText = false

    var body: some View {
        let a = app.assistant, going = a.going.count
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("\(a.provider?.name ?? "")ʼga şular ketadi")).display(.large).accessibilityAddTraits(.isHeader)
                Text(a.fresh > 0 ? tr("Oldin körsatilmagan \(a.fresh) ta yangi qator bor. Keraksizini belgidan çiqaring.")
                     : tr("Papka va ilova nomlari, hajmi, sanasi. Fayllarning içi ham, nomi ham yuborilmaydi. Keraksizini belgidan çiqaring."))
                    .font(.ui(.body)).lineSpacing(3).foregroundStyle(.soft).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 16) {
                    Button(isText ? tr("Röyxat bilan köriş") : tr("Aynan matnini köriş")) { isText.toggle() }
                    if !a.scope.load { Button(tr("Mac holatini ham qöşiş")) { a.widen(load: true) } }
                    if !a.scope.space { Button(tr("Disk röyxatlarini ham qöşiş")) { a.widen(space: true) } }
                }
                .buttonStyle(.words).font(.ui(.body))
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(.top, 48).padding(.bottom, 20).padding(.leading, 6)
            .padding(.trailing, 116)
            ScrollView {
                if isText { ExactText() } else {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        ForEach(a.topics, id: \.topic) { t in
                            SwiftUI.Section {
                                ForEach(t.rows) { FactRow(row: $0) }
                            } header: { TopicHeader(topic: t.topic, rows: t.rows) }
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
            .modifier(Panel())
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("\(going) ta qator ketadi")).font(.ui(.strong, .semibold, digits: true)).contentTransition(.numericText())
                    ModelLine(price: a.estimate)
                }
                Spacer()
                Button(tr("Bekor qiliş")) { a.stop() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button(tr("Yuboriş")) { a.send() }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .animation(.snappy(duration: 0.25), value: going)
            .padding(.horizontal, 6)
            .padding(.top, 16)
        }
        .padding(.leading, 20).padding(.trailing, 28).padding(.bottom, 20)
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["CHINNI_TEXT"] != nil { isText = true } }
        #endif
    }
}

private struct TopicHeader: View {
    let topic: MacFacts.Topic
    let rows: [MacFacts.Row]
    @Environment(AppModel.self) private var app
    var body: some View {
        let on = rows.count(where: app.assistant.goes)
        Button { app.assistant.toggle(rows) } label: {
            HStack(spacing: 13) {
                Tick(isOn: on > 0, isMixed: on < rows.count)
                Text(Self.title(topic)).font(.ui(.body, .semibold))
                Text(on == rows.count ? tr("\(on) ta") : tr("\(rows.count) tadan \(on) tasi")).font(.ui(.note, digits: true)).foregroundStyle(.soft)
                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(height: 42)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background { Rectangle().fill(.heading) }
        .accessibilityAddTraits(on > 0 ? .isSelected : [])
    }
    static func title(_ t: MacFacts.Topic) -> String {
        switch t {
        case .disk: tr("Disk")
        case .agents: Section.agents.title
        case .developer: Section.developer.title
        case .junk: Section.junk.title
        case .large: Section.large.title
        case .apps: Section.apps.title
        case .copies: Section.copies.title
        case .map: tr("Papkalar hajmi")
        case .load: tr("Mac holati")
        }
    }
}

private struct FactRow: View {
    let row: MacFacts.Row
    @Environment(AppModel.self) private var app
    @State private var hovering = false
    var body: some View {
        let on = app.assistant.goes(row)
        HStack(spacing: 13) {
            Tick(isOn: on)
            Text(row.label.text).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle)
            if let place = row.place { Text(place).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).truncationMode(.middle) }
            Spacer(minLength: 12)
            if let ago = Format.ago(row.used) { Text(ago).font(.ui(.note)).foregroundStyle(.soft).fixedSize() }
            if let size = row.size {
                Text(row.isMemory ? Format.memory(size) : Format.size(size)).font(.ui(.note, .medium, digits: true)).frame(width: 72, alignment: .trailing)
            }
        }
        .opacity(on ? 1 : 0.45)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .contentShape(Rectangle())
        .modifier(RowBackground(hovering: hovering))
        .onHover { hovering = $0 }
        .onTapGesture { app.assistant.toggle([row]) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { app.assistant.toggle([row]) }
    }
}

/// Letter for letter what goes out, the standing instructions included.
private struct ExactText: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let ask = app.assistant.ask
        VStack(alignment: .leading, spacing: 10) {
            Text(ask.message).textSelection(.enabled)
            Divider().padding(.vertical, 8)
            Text(tr("Har savolga qöşiladigan yöriqnoma")).font(.ui(.note, .semibold))
            Text(ask.rules).textSelection(.enabled).foregroundStyle(.soft)
        }
        .font(.ui(.note)).lineSpacing(4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
    }
}
