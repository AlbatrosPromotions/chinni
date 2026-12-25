import ChinniCore
import SwiftUI

struct SectionScreen: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        ZStack {
            // One view for the whole search, so the field keeps the keyboard while things move around it.
            if model.section == .search, [.intro, .scanning, .results].contains(model.phase) {
                SearchView(model: model).transition(.phase)
            } else if model.section == .home, app.isPlateOpen {
                OwnPlateView().transition(.phase)
            } else if model.section == .assistant, [.intro, .scanning, .results].contains(model.phase) {
                AssistantView(model: model).transition(.phase)
            } else {
                switch model.phase {
                case .intro: IntroView(model: model).transition(.phase)
                case .scanning: ScanningView(model: model).transition(.phase)
                case .results:
                    Group {
                        if model.section == .home { HomeResults() } else if model.section == .map { MapView() } else if model.section == .history { HistoryView() } else if model.section == .freezer { FreezerView() } else { ResultsView(model: model) }
                    }
                    .transition(.phase)
                case .cleaning:
                    Group { if model.section == .freezer { FreezingView() } else { CleaningView(model: model) } }.transition(.phase)
                case .done:
                    Group { if model.section == .freezer { FrozenView(model: model) } else { DoneView(model: model) } }.transition(.phase)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) { if model.section.pair.count > 1 { PairSwitch(section: model.section).padding(.top, 12) } }
        .animation(.easeInOut(duration: 0.4), value: model.phase)
        .animation(.easeInOut(duration: 0.4), value: app.isPlateOpen)
    }
}

/// The two screens of one row of the sidebar.
private struct PairSwitch: View {
    let section: Section
    @Environment(AppModel.self) private var app
    var body: some View {
        Capsules(items: section.pair, chosen: section, title: title) { one in withAnimation(.spring(duration: 0.4, bounce: 0.12)) { app.current = one } }
    }

    /// With what each holds, because the row on the left shows both together.
    private func title(_ one: Section) -> String {
        let m = app[one]
        return [.large, .copies].contains(one) && m.found > 0 ? one.title + "  " + Format.size(m.found) : one.title
    }
}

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

extension AnyTransition {
    static var phase: AnyTransition {
        .asymmetric(insertion: .opacity.combined(with: .offset(y: 16)).animation(.easeOut(duration: 0.5).delay(0.22)),
                    removal: .opacity.animation(.easeIn(duration: 0.15)))
    }
}

struct IntroView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 0) {
                Headline(text: model.section == .home && app.own.life.isFresh ? tr("Çinni toza,\nnaqşi ösyapti") : model.section.headline, size: min(42, geo.size.width * 0.046))
                Text(model.section.intro)
                    .font(.ui(.strong))
                    .lineSpacing(4)
                    .foregroundStyle(.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                if let notice = model.notice {
                    Text(notice.text).font(.ui(.body, .medium)).padding(.top, 12)
                }
                if app.isLooking(model.section) {
                    // "Umumiy" or search is at it: a second button would only start the same work again.
                    LookingNow().frame(height: 40).padding(.top, 28)
                } else {
                    Button(tr("Tekşiriş")) { app.scan(model.section) }
                        .buttonStyle(GlazeButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .padding(.top, 28)
                }
                if model.section == .home {
                    if let at = app.lookedAt(.home) {
                        VStack(alignment: .leading, spacing: 5) {
                            Button(tr("Oxirgi natijani köriş")) { app.showLastLook() }.buttonStyle(.words).font(.ui(.body, .medium))
                            Text(Format.looked(at)).font(.ui(.note)).foregroundStyle(.soft)
                        }
                        .padding(.top, 24)
                    }
                    TrashWaiting(isNarrow: true).padding(.top, 20)
                }
                if model.section == .agents { WatchSwitch().padding(.top, 34) }
            }
            .frame(width: max(250, geo.size.width * 0.37), alignment: .leading)
            .padding(.leading, Metrics.gutter)
            .frame(maxHeight: .infinity, alignment: .leading)
        }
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

/// A large figure with its unit set smaller beside it.
struct BigSize: View {
    let bytes: Int64
    var size: CGFloat = 60
    /// Equal-width digits, so a growing number does not shake.
    var counting = false
    var body: some View {
        let p = Format.parts(bytes)
        HStack(alignment: .firstTextBaseline, spacing: size * 0.12) {
            Text(p.number).display(fitting: size, digits: counting).contentTransition(.numericText(value: Double(bytes)))
            Text(p.unit).display(fitting: max(14, size * 0.46)).foregroundStyle(.soft)
        }
        .animation(.snappy(duration: 0.3), value: bytes)
        .accessibilityElement(children: .combine)
    }
}

/// Text placed under the plate, which sits in the upper part of the space.
struct UnderPlate<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) { content }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .padding(.top, geo.size.height * 0.665)
        }
    }
}

struct ScanningView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app

    var body: some View {
        UnderPlate {
            BigSize(bytes: model.progress.bytesFound, counting: true)
            Text(short(model.progress.path))
                .font(.ui(.note))
                .foregroundStyle(.soft)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.top, 4)
                .frame(height: 20)
            Button(tr("Töxtatiş")) { app.cancel(model.section) }
                .buttonStyle(QuietButtonStyle())
                .keyboardShortcut(.cancelAction)
                .padding(.top, 20)
        }
    }
    private func short(_ path: String) -> String {
        path.isEmpty ? tr("Boşlanmoqda") : path.replacingOccurrences(of: app.workspace.home.path, with: "~")
    }
}

struct CleaningView: View {
    let model: SectionModel
    /// Most clean-ups are over in a blink, and figures that flash by tell nothing.
    @State private var meter: EraseMeter?

    var body: some View {
        UnderPlate {
            Text(tr("Supurilmoqda")).display(.huge)
            if let meter {
                WorkProgress(meter: meter) { tr("\($0.count) tadan \($0.finished) tasi tayyor") }.transition(.opacity)
            } else {
                Text(tr("Fayllar Savatga köçirilmoqda")).font(.ui(.body)).foregroundStyle(.soft).padding(.top, 8).transition(.opacity)
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let m = model.meter, !m.progress.isOver else { return }
            withAnimation(.easeInOut(duration: 0.25)) { meter = m }
        }
    }
}

struct DoneView: View {
    let model: SectionModel
    @Environment(AppModel.self) private var app
    @State private var asking = false

    var body: some View {
        let o = model.outcome
        GeometryReader { geo in
            Group { if let meter = model.meter { ErasingView(meter: meter) } else { result(o) } }
                .frame(maxWidth: 540)
                .frame(maxWidth: .infinity)
                .padding(.top, geo.size.height * 0.645)
        }
        .confirmationDialog(tr("\(Format.size(o.trashed.reduce(0) { $0 + $1.item.size })) butunlay öçirilsinmi?"), isPresented: $asking) {
            Button(tr("Butunlay öçiriş"), role: .destructive) { app.eraseTrashed(model.section) }
            Button(tr("Bekor qiliş"), role: .cancel) {}
        } message: {
            Text(tr("Çinni hozir Savatga köçirgan \(o.trashed.count) ta narsa qaytarib bölmaydigan qilib öçiriladi. Savatdagi boşqa fayllaringizga tegilmaydi."))
        }
    }

    private func result(_ o: Outcome) -> some View {
            VStack(spacing: 0) {
                Text(o.isOld && !o.erased ? tr("Savatda hali narsa bor") : o.wasStopped && !o.erased ? tr("Töxtatildi") : o.removed.isEmpty ? tr("Heç narsa köçirilmadi") : removedApps(o) ?? tr("Çinnidek toza")).display(.huge).lineLimit(1).minimumScaleFactor(0.7)
                if !o.removed.isEmpty {
                    Text(summary(o))
                        .font(.ui(.strong))
                        .foregroundStyle(.soft)
                        .multilineTextAlignment(.center)
                        .padding(.top, 10)
                }
                // Right under what was done: what was not.
                if let notice = model.notice { Text(notice.text).font(.ui(.body)).multilineTextAlignment(.center).padding(.top, 6) }
                HStack(spacing: 12) {
                    if !o.trashed.isEmpty {
                        if !o.isOld {
                            Button(tr("Qaytariş")) { app.putBack(model.section) }.buttonStyle(QuietButtonStyle()).keyboardShortcut("z")
                                .help(tr("Hammasi oldingi joyiga qaytadi"))
                        }
                        // What cannot be brought back never wears the colour of the usual next step.
                        Button(tr("Savatdan ham öçiriş…")) { asking = true }.buttonStyle(QuietButtonStyle())
                    }
                    Button(tr("Tayyor")) { app.finish(model.section) }.buttonStyle(GlazeButtonStyle()).keyboardShortcut(.defaultAction)
                }
                .disabled(model.isReturning)
                .padding(.top, 24)
                // What went wrong comes before any news.
                if !o.failures.isEmpty {
                    FailureList(failures: o.failures) { app.retry(model.section) }.padding(.top, 20)
                } else if !o.removed.isEmpty, !o.isOld, app.own.isFirst {
                    PlateNews().padding(.top, 20)
                } else if o.removed.contains(where: { if case .worktree = $0.item.kind { true } else { false } }) {
                    WatchOffer().padding(.top, 20)
                }
            }
    }
}

private struct ErasingView: View {
    let meter: EraseMeter
    var body: some View {
        VStack(spacing: 0) {
            Text(tr("Savatdan öçirilmoqda")).display(.huge)
            WorkProgress(meter: meter) { tr("\($0.count) tadan \($0.finished) tasi öçdi") }
        }
    }
}

/// While things are moved to the Trash or erased from it: how much, how many, what now, and that leaving the page does not stop it.
private struct WorkProgress: View {
    let meter: EraseMeter
    let counted: (EraseProgress) -> String

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            let p = meter.progress, size = Format.progress(p.bytes, of: p.total), isStopping = meter.wasStopped
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(size.done).display(.large)
                        Text(size.rest).font(.ui(.strong, .medium)).foregroundStyle(.soft)
                        Spacer(minLength: 12)
                        Text(p.done.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .down).locale(Format.locale))).font(.ui(.body, .medium)).foregroundStyle(.soft)
                    }
                    ProgressLine(done: p.done).padding(.top, 8)
                    HStack {
                        Text(counted(p))
                        Spacer(minLength: 12)
                        if let s = meter.secondsLeft(at: AppModel.uptime) { Text(s < 60 ? tr("\(s) soniya qoldi") : tr("\(Int((Double(s) / 60).rounded(.up))) daqiqa qoldi")) }
                    }
                    .font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).frame(height: 16).padding(.top, 9)
                    // A name of any length must not move what is below it.
                    Text(p.name.isEmpty ? " " : tr("Hozir: \(p.name)")).font(.ui(.note)).foregroundStyle(.soft).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading).frame(height: 16).padding(.top, 4)
                }
                .monospacedDigit()
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
                .frame(width: 400)
                Button(tr("Töxtatiş")) { meter.stop() }
                    .buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction).disabled(isStopping || p.isOver)
                    .padding(.top, 18)
                Text(isStopping ? tr("Hozirgi narsa tugagaç töxtaydi") : tr("Boşqa bölimga ötsangiz ham davom etadi"))
                    .font(.ui(.note)).foregroundStyle(.soft).padding(.top, 10)
            }
        }
        .padding(.top, 14)
    }
}

extension DoneView {
    /// Taking an app away is not cleaning.
    private func removedApps(_ o: Outcome) -> String? {
        guard model.section == .apps, !o.isOld else { return nil }
        let apps = o.removed.filter { if case .application = $0.item.kind { true } else { false } }
        return apps.count == 1 ? tr("\(apps[0].item.name) öçirildi") : apps.isEmpty ? tr("Qoldiqlar öçirildi") : tr("\(apps.count) ta ilova öçirildi")
    }

    private func summary(_ o: Outcome) -> String {
        let waiting = o.trashed.reduce(0) { $0 + $1.item.size }
        // Only when macOS really counts more free space than before.
        let room = o.room.flatMap { $0.after > $0.before ? " " + tr("Böş joy: \(Format.size($0.before)) edi, endi \(Format.size($0.after)).") : nil } ?? ""
        if o.erased || o.trashed.isEmpty { return tr("\(Format.size(o.bytes)) butunlay öçirildi.") + room }
        let trash = tr("\(Format.size(waiting)) Savatga köçirildi. Joy Savatdan öçirilgaç böşaydi.")
        if !o.gone.isEmpty { return tr("\(Format.size(o.bytes - waiting)) butunlay öçirildi.") + " " + trash }
        return waiting == o.bytes ? trash : tr("\(Format.size(o.bytes - waiting)) darhol öçdi. \(trash)")
    }
}

/// How many stayed and why. The whole list is one press away.
struct FailureList: View {
    let failures: [RemovalFailure]
    /// Where trying once more makes sense.
    var retry: (() -> Void)?
    @State private var isOpen = false

    /// The reason most of them share.
    private var reason: String {
        let counts = Dictionary(grouping: failures, by: \.reason).mapValues(\.count)
        return counts.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key ?? ""
    }

    var body: some View {
        VStack(spacing: 4) {
            Text(tr("\(failures.count) tasi joyida qoldi")).font(.ui(.body, .semibold))
            Text(failures.count == 1 ? "\(failures[0].item.fullName): \(reason)" : reason).font(.ui(.note)).foregroundStyle(.soft).lineLimit(2).multilineTextAlignment(.center)
            HStack(spacing: 18) {
                Button(tr("Röyxatni köriş")) { isOpen = true }.buttonStyle(.words)
                if let retry, failures.contains(where: \.canRetry) { Button(tr("Qayta uriniş"), action: retry).buttonStyle(.words) }
            }
            .font(.ui(.note, .medium)).padding(.top, 4)
        }
        .sheet(isPresented: $isOpen) {
            FailureSheet(failures: failures, retry: failures.contains(where: \.canRetry) ? retry.map { retry in { isOpen = false; retry() } } : nil) { isOpen = false }
                .presentationBackground(.dialog)
        }
        #if DEBUG
        .onAppear { if ProcessInfo.processInfo.environment["CHINNI_STAYED"] != nil { isOpen = true } }
        #endif
    }
}

private struct FailureSheet: View {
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

/// What earlier clean-ups left in the Trash still takes up room. Said on "Umumiy" until it is erased or taken out in Finder.
struct TrashWaiting: View {
    /// Beside the big plate there is no room for one long line.
    var isNarrow = false
    @Environment(AppModel.self) private var app
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var app = app
        if !app.waiting.isEmpty {
            let size = Format.size(app.waitingSize)
            let layout = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5)) : AnyLayout(HStackLayout(spacing: 12))
            HStack(alignment: isNarrow ? .firstTextBaseline : .center, spacing: 10) {
                Image(systemName: "trash").font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.mark(scheme)).accessibilityHidden(true)
                layout {
                    Text(tr("\(size) Savatda turibdi, joyi hali böşamagan")).font(.ui(.body)).fixedSize(horizontal: false, vertical: true)
                    Button(tr("Savatdan öçiriş…")) { app.asksWaiting = true }.buttonStyle(.words).font(.ui(.body, .medium))
                }
            }
            .confirmationDialog(tr("\(size) butunlay öçirilsinmi?"), isPresented: $app.asksWaiting) {
                Button(tr("Butunlay öçiriş"), role: .destructive) { app.eraseWaiting() }
                Button(tr("Bekor qiliş"), role: .cancel) {}
            } message: {
                Text(tr("Çinni oldin Savatga köçirgan \(app.waiting.count) ta narsa qaytarib bölmaydigan qilib öçiriladi. Savatdagi boşqa fayllaringizga tegilmaydi."))
            }
        }
    }
}
