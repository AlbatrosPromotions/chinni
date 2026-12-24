import AppKit
import ChinniCore
import SwiftUI

@main
struct ChinniApp: App {
    @State private var model = AppModel()

    init() {
        TreeWalker.forbidCloudDownloads()
        #if DEBUG
        DebugTools.runIfAsked()
        #endif
    }

    var body: some Scene {
        Window("Chinni", id: "main") {
            RootView()
                .environment(model)
                .environment(\.locale, Format.locale)
                .frame(minWidth: 980, minHeight: 660)
                #if DEBUG
                .task { await DebugTools.drive(model) }
                #endif
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 740)
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}
