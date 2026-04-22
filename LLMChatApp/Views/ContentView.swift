import LLMChatKit
import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @State private var showSettings = false
    @State private var showChatSettings = false
    @State private var showHistory = false

    var body: some View {
        NavigationStack {
            ChatView(viewModel: appState.chatViewModel)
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
                    ChatSettingsSheet(viewModel: appState.chatViewModel)
                }
                .sheet(isPresented: $showHistory) {
                    ConversationHistoryView()
                        .environment(appState)
                }
        }
        .task(id: appState.config.providerType) {
            await appState.loadModels()
            appState.chatViewModel.loadModels(from: appState.availableModels)
        }
        .onChange(of: appState.chatViewModel.isStreaming) { old, new in
            if old, !new {
                appState.saveCurrentConversation()
            }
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
                showHistory = true
            } label: {
                Image(systemName: "clock")
                    .foregroundStyle(.secondary)
            }

            Button {
                appState.newConversation()
            } label: {
                Image(systemName: "square.and.pencil")
                    .foregroundStyle(.secondary)
            }
            .disabled(
                appState.chatViewModel.messages.isEmpty || appState.chatViewModel.isStreaming
            )

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gear")
            }
        }
    }
}
