import SwiftUI

@main
struct LLMChatApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
        }
        #if os(macOS)
            Settings {
                AppSettingsView()
                    .environment(appState)
            }
        #endif
    }
}
