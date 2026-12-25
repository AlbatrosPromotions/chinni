import AppKit
import ChinniCore
import SwiftUI

@main
enum Start {
    static func main() {
        LanguageChoice.apply()
        // The daily look at the disk: no window, no Dock icon.
        if CommandLine.arguments.contains(Watch.argument) { Watch.lookOnceAndQuit() }
        // The menu bar asks the main app two small things in passing, and is itself this same program under another name.
        BarControl.answerIfAsked()
        #if DEBUG
        if CommandLine.arguments.contains("--vitals") {
            Task.detached { await BarDebug.print(); exit(0) }
            dispatchMain()
        }
        if let word = ProcessInfo.processInfo.environment["CHINNI_WATCH"] { return Watch.trial(word) }
        #endif
        if BarControl.isHelper { MainActor.assumeIsolated { BarApp.run() } }
        ChinniApp.main()
    }
}

struct ChinniApp: App {
    @State private var model = AppModel()
    @State private var updates = Updates()
    @State private var watch = Watch()
    @AppStorage("bar.wanted") private var bar = true

    init() {
        TreeWalker.forbidCloudDownloads()
        #if DEBUG
        DebugTools.runIfAsked()
        #endif
    }

    var body: some Scene {
        Window("Çinni", id: "main") {
            RootView()
                .environment(model)
                .environment(updates)
                .environment(watch)
                .environment(\.locale, model.language.locale)
                .frame(minWidth: 980, minHeight: 660)
                .task {
                    updates.isAppBusy = { model.working > 0 }
                    updates.start()
                    watch.open = { $0 == .filling ? model.showHistory() : model.showWorktrees() }
                    BarControl.show()
                }
                .onOpenURL { model.follow($0) }
                #if DEBUG
                .task {
                    if let stage = ProcessInfo.processInfo.environment["CHINNI_UPDATE"] { updates.pretend(stage) }
                    await DebugTools.drive(model)
                    await DebugTools.driveFeedback(model)
                    if let word = ProcessInfo.processInfo.environment["CHINNI_SPEAK"].flatMap(Language.init) { model.speak(word) }
                }
                #endif
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 740)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .pasteboard) {
                Divider()
                Button(model.say("Qidiruv")) {
                    withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.current = .search }
                    model.search.focus += 1
                }
                .keyboardShortcut("f")
                Button(model.say("Yordamçi")) {
                    withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.current = .assistant }
                    model.assistant.focus += 1
                }
                .keyboardShortcut("k")
            }
            // macOS would put a help book here that the app does not have.
            CommandGroup(replacing: .help) {
                if FeedbackModel.address != nil {
                    Button(model.say("Fikr bildiriş…")) { model.showFeedback() }.disabled(updates.isShown || model.feedback.isShown)
                }
            }
            CommandGroup(before: .toolbar) {
                Button(model.say("Laganim")) { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.showPlate() } }.keyboardShortcut("l")
                Toggle(model.say("Dasturçilar uçun bölimlar"), isOn: Binding(get: { model.showsDeveloper }, set: { on in withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.showDeveloper(on) } }))
            }
            CommandGroup(after: .appInfo) {
                Picker(model.say("Til"), selection: Binding(get: { model.language }, set: { model.speak($0) })) {
                    ForEach(Language.allCases) { Text($0.name).tag($0) }
                }
                Toggle(model.say("Menyu qatorida tursin"), isOn: Binding(get: { bar }, set: { bar = $0; BarControl.set($0) }))
                Toggle(model.say("Disk tölişidan oldin ogohlantirsin"), isOn: Binding(get: { watch.warns }, set: { watch.set($0, .filling) }))
                Toggle(model.say("Loyiha nusxalari yiğilsa, ogohlantirsin"), isOn: Binding(get: { watch.isOn }, set: { watch.set($0) }))
                Button(model.say("Yangi versiyani tekşiriş…")) { updates.check() }.disabled(!updates.canCheck || model.working > 0)
            }
        }
    }
}
