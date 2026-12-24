import AppKit
import ChinniCore
import SwiftUI

@main
enum Start {
    static func main() {
        // The daily look at the disk: no window, no Dock icon.
        if CommandLine.arguments.contains(Watch.argument) { Watch.lookOnceAndQuit() }
        #if DEBUG
        if let word = ProcessInfo.processInfo.environment["CHINNI_WATCH"] { return Watch.trial(word) }
        #endif
        ChinniApp.main()
    }
}

struct ChinniApp: App {
    @State private var model = AppModel()
    @State private var updates = Updates()
    @State private var watch = Watch()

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
                .environment(\.locale, Format.locale)
                .frame(minWidth: 980, minHeight: 660)
                .task {
                    updates.isAppBusy = { model.working > 0 }
                    updates.start()
                    watch.open = { model.showWorktrees() }
                }
                #if DEBUG
                .task {
                    if let stage = ProcessInfo.processInfo.environment["CHINNI_UPDATE"] { updates.pretend(stage) }
                    await DebugTools.drive(model)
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
                Button("Qidiruv") {
                    withAnimation(.spring(duration: 0.4, bounce: 0.12)) { model.current = .search }
                    model.search.focus += 1
                }
                .keyboardShortcut("f")
            }
            CommandGroup(after: .appInfo) {
                Toggle("Worktreeʼlar yiğilsa, ogohlantirsin", isOn: Binding(get: { watch.isOn }, set: { watch.set($0) }))
                Button("Yangi versiyani tekşiriş…") { updates.check() }.disabled(!updates.canCheck || model.working > 0)
            }
        }
    }
}
