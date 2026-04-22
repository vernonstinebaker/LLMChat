import LLMChatKit
import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState

    #if !os(macOS)
        @State private var showSettings = false
        @State private var showChatSettings = false
        @State private var showHistory = false
    #endif

    #if os(macOS)
        @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        platformContent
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

    // MARK: - Platform Layout

    #if os(macOS)
        private var platformContent: some View {
            NavigationSplitView {
                MacSidebarView()
            } detail: {
                ChatView(viewModel: appState.chatViewModel)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        openSettings()
                    } label: {
                        Image(systemName: "gear")
                    }
                }
            }
        }
    #else
        private var platformContent: some View {
            NavigationStack {
                ChatView(viewModel: appState.chatViewModel)
                    .navigationTitle("LLMChat")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            chatSettingsButton
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            trailingButtons
                        }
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
        }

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
    #endif
}
