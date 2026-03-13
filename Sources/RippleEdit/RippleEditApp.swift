import SwiftUI

@main
struct RippleEditApp: App {
    var body: some Scene {
        WindowGroup {
            EditorRootView()
                .frame(minWidth: 1280, minHeight: 840)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
    }
}
