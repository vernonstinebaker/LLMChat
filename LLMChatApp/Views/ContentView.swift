import LLMChatKit
import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = ChatViewModel()
    @State private var showSettings = false
    @State private var showChatSettings = false

    var body: some View {
        NavigationStack {
            ChatView(viewModel: viewModel)
                .navigationTitle("LLMChat")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    #if os(iOS)
                        ToolbarItem(placement: .navigationBarLeading) {
                            chatSettingsButton
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            trailingButtons
                        }
                    #else
                        ToolbarItem(placement: .automatic) {
                            chatSettingsButton
                        }
                        ToolbarItem(placement: .primaryAction) {
                            trailingButtons
                        }
                    #endif
                }
                .sheet(isPresented: $showSettings) {
                    SettingsView()
                        .environment(appState)
                }
                .sheet(isPresented: $showChatSettings) {
                    ChatSettingsSheet(viewModel: viewModel)
                }
        }
        .task {
            await appState.loadModels()
            viewModel.loadModels(from: appState.availableModels)
        }
    }

    // MARK: - Toolbar Items

    private var chatSettingsButton: some View {
        Button { showChatSettings = true } label: {
            Image(systemName: "slider.horizontal.3")
        }
    }

    private var trailingButtons: some View {
        HStack(spacing: 4) {
            Button {
                viewModel.clearConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .foregroundStyle(.secondary)
            }
            .disabled(viewModel.messages.isEmpty || viewModel.isStreaming)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gear")
            }
        }
    }
}
