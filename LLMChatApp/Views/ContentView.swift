import LLMChatKit
import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = ChatViewModel()
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ChatView(viewModel: viewModel)
                .navigationTitle("LLMChat")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gear")
                        }
                    }
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            viewModel.clearConversation()
                        } label: {
                            Image(systemName: "square.and.pencil")
                        }
                        .disabled(viewModel.isStreaming)
                    }
                }
                .sheet(isPresented: $showSettings) {
                    SettingsView()
                        .environment(appState)
                }
        }
        .task {
            await appState.loadModels()
            viewModel.loadModels(from: appState.availableModels)
        }
    }
}
