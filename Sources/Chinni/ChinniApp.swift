import AppKit
import ChinniCore
import SwiftUI

@main
struct ChinniApp: App {
    @State private var model = AppModel()
    @State private var updates = Updates()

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
                .environment(\.locale, Format.locale)
                .frame(minWidth: 980, minHeight: 660)
                .task {
                    updates.isAppBusy = { model.working > 0 }
                    updates.start()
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
                Button("Yangi versiyani tekşiriş…") { updates.check() }.disabled(!updates.canCheck || model.working > 0)
            }
        }
    }
}
