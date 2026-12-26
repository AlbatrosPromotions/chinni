import AppKit
import ChinniCore
import SwiftUI

@main
enum Start {
    static func main() {
        LanguageChoice.apply()
        // With a mouse, macOS cuts a strip off every list for a wide scroller, and figures no longer stand under each other.
        // Whoever has asked for scrollers that always show keeps them: this only fills in what was never chosen.
        UserDefaults.standard.register(defaults: ["AppleShowScrollBars": "WhenScrolling"])
        // The daily look at the disk: no window, no Dock icon.
        if CommandLine.arguments.contains(Watch.argument) { Watch.lookOnceAndQuit() }
        // The menu bar asks the main app two small things in passing, and is itself this same program under another name.
        BarControl.answerIfAsked()
        #if DEBUG
        MainActor.assumeIsolated {
            StayBehind.begin()
            if CommandLine.arguments.contains(StayBehind.argument) { StayBehind.check() }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--record") {
            let seconds = CommandLine.arguments.dropFirst(i + 1).first.flatMap { Int($0) } ?? 30
            Task.detached { await BarDebug.record(seconds); exit(0) }
            dispatchMain()
        }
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
    @NSApplicationDelegateAdaptor private var leaving: Leaving

    init() {
        TreeWalker.forbidCloudDownloads()
        MenuWords.shared.begin()
        #if DEBUG
        DebugTools.runIfAsked()
        #endif
    }

    var body: some Scene {
        Window("Cubeam", id: "main") {
            RootView()
                .environment(model)
                .environment(updates)
                .environment(watch)
                .environment(\.locale, model.language.locale)
                .frame(minWidth: 980, minHeight: 660)
                .task {
                    leaving.model = model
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
            CommandGroup(before: .windowSize) {
                Button(model.say("Oynani yopiş")) { NSApp.keyWindow?.performClose(nil) }.keyboardShortcut("w")
            }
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
                Button(model.say("Cubeam bilan tanişiş")) { model.showWelcome() }.disabled(model.working > 0 || model.isWelcome)
                if FeedbackModel.address != nil {
                    Button(model.say("Fikr bildiriş…")) { model.showFeedback() }.disabled(updates.isShown || model.feedback.isShown)
                }
            }
            CommandGroup(replacing: .appSettings) {
                SettingsLink { Text(model.say("Sozlamalar…")) }.keyboardShortcut(",")
            }
            // Search and the assistant have keys of their own, ⌘F and ⌘K. The rest go by number, in the order of the sidebar.
            CommandMenu(model.say("Bölimlar")) {
                ForEach(Array(model.rows.filter { ![.search, .assistant].contains($0) }.enumerated()), id: \.element) { i, row in
                    let _ = model.language // the titles follow it
                    Button(row.rowTitle) { withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.open(row: row) } }
                        .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
                }
            }
            CommandGroup(before: .toolbar) {
                Button((model.cleaning?.title ?? model.say("Tozalaş")) + "…") { model.cleaning?.run() }.keyboardShortcut(.return, modifiers: .command).disabled(model.cleaning == nil)
                Button(model.say("Qayta tekşiriş")) { model.rescan() }.keyboardShortcut("r").disabled(!model.canRescan)
                Toggle(model.say("Dasturçilar uçun bölimlar"), isOn: Binding(get: { model.showsDeveloper }, set: { on in withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.showDeveloper(on) } }))
                Toggle(model.say("Musiqa"), isOn: Binding(get: { Music.shared.isOn }, set: { Music.shared.isOn = $0 }))
            }
            CommandGroup(after: .appInfo) {
                Button(model.say("Yangi versiyani tekşiriş…")) { updates.check() }.disabled(!updates.canCheck || model.working > 0)
            }
        }
        Settings {
            SettingsView().environment(model).environment(updates).environment(watch)
        }
        // This scene brings a "Settings…" of its own, in macOS's language, next to the one above.
        .commandsRemoved()
    }
}
