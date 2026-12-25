import ChinniCore
import SwiftUI

struct PlanView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app
    @State private var asking = false

    var body: some View {
        let a = app.assistant
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 14) {
                    Text(a.asked).font(.ui(13)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    Button(tr("Yangi savol")) { a.startOver() }.buttonStyle(.link).font(.ui(13)).foregroundStyle(.primary).fixedSize()
                }
                Text(a.plan?.answer ?? "").display(19).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: 600, alignment: .leading)
            .frame(minHeight: 96, alignment: .bottomLeading)
            .padding(.top, 48).padding(.bottom, 18).padding(.leading, 6)
            .padding(.trailing, 230)
            if let plan = a.plan, !plan.steps.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(plan.steps) { step in
                            StepRow(model: model, step: step)
                            if step.id != plan.steps.last?.id { Divider().padding(.horizontal, 20) }
                        }
                        if plan.ignored > 0 {
                            Text(tr("Reja röyxatda yöq \(plan.ignored) ta narsani ham tilga oldi. Çinni ularni olib taşladi."))
                                .font(.ui(12)).foregroundStyle(.secondary).padding(.horizontal, 20).padding(.vertical, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .modifier(Panel())
                if !model.items.isEmpty {
                    if let goal = plan.goal { GoalMeter(goal: goal, free: app.disk?.free ?? 0, picked: model.selectedSize).padding(.top, 16).padding(.horizontal, 6) }
                    CleanBar(count: model.selection.count, bytes: model.selectedSize, direct: model.selected.count(where: \.skipsTrash)) { asking = true }
                }
            } else { Spacer(minLength: 0) }
            FollowUp().padding(.top, 14)
        }
        .padding(.leading, 20).padding(.trailing, 28).padding(.bottom, 18)
        .confirmClean(isPresented: $asking, section: .assistant)
        // The moment enough is ticked, the plate gleams.
        .onChange(of: app.planShare >= 1) { _, isEnough in if isEnough, a.plan?.goal != nil { app.gleam += 1 } }
    }
}

/// Free room now, the room the ticked rows would add, and the mark to reach.
private struct GoalMeter: View {
    let goal: Int64, free: Int64, picked: Int64
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isEnough = free + picked >= goal
        VStack(alignment: .leading, spacing: 7) {
            GeometryReader { geo in
                let whole = geo.size.width, now = whole * min(1, Double(free) / Double(max(1, goal))), more = whole * min(1, Double(free + picked) / Double(max(1, goal)))
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.10))
                    Capsule().fill(palette.mark(scheme).opacity(0.45)).frame(width: max(6, more))
                    Capsule().fill(palette.mark(scheme)).frame(width: max(6, now))
                }
            }
            .frame(height: 6)
            HStack {
                Text(tr("Hozir \(Format.size(free)) böş, maqsad \(Format.size(goal))"))
                Spacer()
                Text(isEnough ? tr("Maqsadga yetadi") : tr("Yana \(Format.size(goal - free - picked)) kerak"))
                    .font(.ui(12, .semibold, digits: true)).foregroundStyle(isEnough ? AnyShapeStyle(palette.mark(scheme)) : AnyShapeStyle(.primary))
            }
            .font(.ui(12, digits: true)).foregroundStyle(.secondary).contentTransition(.numericText())
        }
        .animation(.spring(duration: 0.5), value: picked)
        .animation(.spring(duration: 0.5), value: free)
        .accessibilityElement(children: .combine)
    }
}

private struct StepRow: View {
    let model: SectionModel
    let step: Plan.Step
    @State private var isOpen: Bool
    @State private var hovering = false

    /// What the row can hold: a file or folder of its own, or an app together with what it left around.
    private enum Unit: Identifiable {
        case item(CleanItem), app(InstalledApp)
        var id: String { switch self { case .item(let i): i.id; case .app(let a): a.app.id } }
        var size: Int64 { switch self { case .item(let i): i.size; case .app(let a): a.total } }
        var isSafe: Bool { if case .item(let i) = self { i.verdict == .safe } else { false } }
    }

    init(model: SectionModel, step: Plan.Step) {
        self.model = model
        self.step = step
        // Whatever needs the person's own eyes is laid open from the start.
        let look = step.items.count { $0.verdict == .review }
        _isOpen = State(initialValue: look > 0 && look <= 8 && step.items.count > 1)
    }

    private var units: [Unit] {
        let here = Set(model.items.map(\.id)), own = step.items.filter { here.contains($0.id) }
        let apps = model.apps.filter { a in own.contains { $0.id == a.app.id } }
        let inApps = Set(apps.flatMap { [$0.app.id] + $0.leftovers.map(\.id) })
        return apps.map(Unit.app) + own.filter { !inApps.contains($0.id) }.map(Unit.item)
    }

    var body: some View {
        VStack(spacing: 0) {
            switch step.kind {
            case .clean: cleaning
            // The same edge as the rows that light up under the pointer.
            case .quit(let programs): head(size: nil) { EmptyView() }.padding(.horizontal, 8); ForEach(programs) { ProgramRow(program: $0) }
            case .stop(let servers): head(size: nil) { EmptyView() }.padding(.horizontal, 8); ForEach(servers) { ServerRow(server: $0) }
            case .open(let place): head(size: nil) { if let s = Section(rawValue: place) { OpenButton(section: s) } }.padding(.horizontal, 8)
            case .advice: head(size: nil) { EmptyView() }.padding(.horizontal, 8)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var cleaning: some View {
        let units = units, isDone = units.isEmpty
        // The tick of a group never touches what needs a look of its own.
        let quick = units.count == 1 ? units : units.filter(\.isSafe)
        let on = quick.count { model.selection.contains($0.id) }
        head(size: units.reduce(0) { $0 + $1.size }, tick: isDone ? .done : quick.isEmpty ? .none : .box(on: on > 0, isMixed: on < quick.count)) {
            if units.count > 1 || (units.first.map { if case .item = $0 { false } else { true } } ?? false) {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0)).frame(width: 24, height: 24)
            }
        }
        .contentShape(Rectangle())
        .modifier(RowBackground(hovering: hovering && !isDone))
        .onHover { hovering = $0 }
        .onTapGesture { if units.count == 1, case .item = units[0] { flip(units) } else if !isDone { withAnimation(.snappy(duration: 0.28)) { isOpen.toggle() } } }
        .overlay(alignment: .leading) {
            // The tick has its own touch, larger than it looks.
            if !quick.isEmpty { Color.clear.frame(width: 50).contentShape(Rectangle()).onTapGesture { flip(quick) } }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on > 0 ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { flip(quick) }
        if units.count == 1, case .item(let only) = units[0] {
            ItemName(item: only)
        } else if isOpen {
            ForEach(units) { u in
                switch u {
                case .item(let i): ItemRow(model: model, item: i, nested: false).padding(.leading, 32)
                case .app(let a): AppRow(model: model, app: a).padding(.leading, 32)
                }
            }
        }
    }

    private func flip(_ units: [Unit]) {
        let all = units.allSatisfy { model.selection.contains($0.id) }
        for u in units where model.selection.contains(u.id) == all {
            switch u { case .item(let i): model.toggle(i); case .app(let a): model.toggle(a) }
        }
    }

    private enum Mark { case none, done, box(on: Bool, isMixed: Bool) }
    private func head(size: Int64?, tick: Mark = .none, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(alignment: .center, spacing: 13) {
            Group {
                switch tick {
                case .box(let on, let isMixed): Tick(isOn: on, isMixed: isMixed)
                case .done: Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                case .none: Image(systemName: symbol).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 19)
            VStack(alignment: .leading, spacing: 3) {
                Text(step.title).font(.ui(14, .semibold)).lineLimit(2)
                if !step.why.isEmpty { Text(step.why).font(.ui(12)).lineSpacing(2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 12)
            if case .done = tick { Text(tr("Bajarildi")).font(.ui(12, .medium)).foregroundStyle(.secondary) }
            else if let size { Text(Format.size(size)).font(.ui(14, .semibold, digits: true)).fixedSize() }
            trailing()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
    private var symbol: String {
        switch step.kind { case .clean: "eye"; case .open: "arrow.right"; case .quit: "macwindow"; case .stop: "stop"; case .advice: "text.alignleft" }
    }
}

/// For a step about a single thing: its real name, which the AI never saw if it is a file.
private struct ItemName: View {
    let item: CleanItem
    var body: some View {
        HStack(spacing: 8) {
            Text(item.fullName).font(.ui(12, .medium)).lineLimit(1).truncationMode(.middle)
            NoteLine(item: item)
            Spacer(minLength: 8)
            if let ago = Format.ago(item.lastUsed) { Text(ago).font(.ui(12)).foregroundStyle(.secondary).fixedSize() }
            if !item.skipsTrash { RevealButton(url: item.url) }
        }
        .padding(.leading, 52).padding(.trailing, 16).padding(.bottom, 6)
        .padding(.top, -6)
    }
}

private struct OpenButton: View {
    let section: Section
    @Environment(AppModel.self) private var app
    var body: some View {
        Button(section.title) { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { app.current = section } }.buttonStyle(QuietButtonStyle())
    }
}

private struct ProgramRow: View {
    let program: Program
    @Environment(AppModel.self) private var app
    var body: some View {
        ActRow(id: program.id, name: BarText.name(program), detail: nil, memory: program.memory, question: BarText.ask(program), verb: tr("Yopiş"), done: tr("Yopildi")) {
            app.assistant.quit(program)
        } icon: { Image(nsImage: NSWorkspace.shared.icon(forFile: program.bundle)).resizable().frame(width: 24, height: 24) }
    }
}
private struct ServerRow: View {
    let server: Listener
    @Environment(AppModel.self) private var app
    var body: some View {
        ActRow(id: server.process, name: [BarText.name(server), server.project].compactMap(\.self).joined(separator: ", "), detail: BarText.detail(server), memory: server.memory,
               question: BarText.ask([server]), verb: tr("Töxtatiş"), done: tr("Töxtadi")) {
            app.assistant.end(server)
        } icon: { Image(systemName: "bolt.horizontal").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary).frame(width: 24) }
    }
}

/// Something that is running. It is asked to end only after the person says yes to a question that names it.
private struct ActRow<Icon: View>: View {
    let id: Running.ID
    let name: String, detail: String?, memory: Int64, question: String, verb: String, done: String
    let action: () -> Void
    @ViewBuilder let icon: Icon
    @Environment(AppModel.self) private var app
    @State private var asking = false

    var body: some View {
        let act = app.assistant.acts[id]
        HStack(spacing: 11) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.ui(13, .medium)).lineLimit(1)
                if case .said(let p) = act { Text(p.text).font(.ui(12)).foregroundStyle(Warn()).lineLimit(2) }
                else if let detail { Text(detail).font(.ui(12)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 12)
            Text(Format.memory(memory)).font(.ui(12, .medium, digits: true)).foregroundStyle(.secondary)
            Group {
                switch act {
                case .done: Label(done, systemImage: "checkmark").font(.ui(12, .medium)).foregroundStyle(.secondary)
                case .busy: ProgressView().controlSize(.small)
                case nil, .said: Button(verb) { asking = true }.buttonStyle(QuietButtonStyle())
                }
            }
            .frame(minWidth: 84, alignment: .trailing)
        }
        .padding(.leading, 52).padding(.trailing, 20)
        .frame(minHeight: 44)
        .animation(.easeOut(duration: 0.2), value: act)
        .confirmationDialog(question, isPresented: $asking) {
            Button(verb, role: .destructive, action: action)
            Button(tr("Bekor qiliş"), role: .cancel) {}
        }
    }
}

private struct FollowUp: View {
    @Environment(AppModel.self) private var app
    @Environment(\.palette) private var palette
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var a = app.assistant
        VStack(alignment: .leading, spacing: 9) {
            if let trouble = a.trouble { Text(trouble.text).font(.ui(12, .medium)).foregroundStyle(Warn()) }
            HStack(spacing: 10) {
                VStack(spacing: 5) {
                    TextField(tr("Savol"), text: $a.question, prompt: Text(tr("Yana nima deysiz?")))
                        .textFieldStyle(.plain).font(.ui(14)).focused($focused).tint(palette.mark(scheme))
                        .onSubmit { a.start() }
                    Rectangle().fill(palette.mark(scheme).opacity(focused ? 0.75 : 0.25)).frame(height: 1.5)
                }
                .frame(minWidth: 200)
                // Beside the field while it is empty; the field takes their room once something is written.
                if a.question.isEmpty {
                    ForEach((a.plan?.followups ?? []).prefix(2), id: \.self) { idea in
                        Button { a.start(idea) } label: { Text(idea).lineLimit(1) }.buttonStyle(QuietButtonStyle()).help(idea)
                    }
                    .transition(.opacity)
                }
                Button { a.start() } label: {
                    Image(systemName: "arrow.up").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 30, height: 30)
                        .background(palette.glaze, in: Circle())
                }
                .buttonStyle(.plain)
                .opacity(a.question.isEmpty ? 0.35 : 1).disabled(a.question.isEmpty)
                .accessibilityLabel(tr("Yuboriş"))
            }
        }
        .padding(.horizontal, 6)
        .animation(.easeOut(duration: 0.2), value: a.question.isEmpty)
        .onChange(of: a.focus) { focused = true }
    }
}
