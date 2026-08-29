import LLMChatKit
import SwiftUI

@MainActor
struct ContentView: View {
    @Environment(AppState.self) private var appState

    #if !os(macOS)
        @State private var showSettings = false
        @State private var showChatSettings = false
        @State private var showHistory = false
    #endif

    var body: some View {
        platformContent
            .task(id: appState.config) {
                await appState.loadModels()
                appState.chatViewModel.loadModels(from: appState.availableModels)
            }
            .onChange(of: appState.chatViewModel.isStreaming) { old, new in
                if old, !new {
                    appState.saveCurrentConversation()
                }
            }
            .onChange(of: appState.chatViewModel.selectedModel) { _, _ in
                appState.saveCurrentConversation()
            }
    }

    // MARK: - Platform Layout

    #if os(macOS)
        private var platformContent: some View {
            MacContentView()
        }
    #else
        private var platformContent: some View {
            NavigationStack {
                ChatView(
                    viewModel: appState.chatViewModel,
                    onNewConversation: { appState.newConversation() },
                    onShowHistory: { showHistory = true },
                    onShowSettings: { showSettings = true },
                    onShowChatSettings: { showChatSettings = true }
                )
                .navigationTitle("LLMChat")
                .navigationBarTitleDisplayMode(.inline)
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
    #endif
}

// MARK: - macOS Root View

#if os(macOS)
    @MainActor
    private struct MacContentView: View {
        @Environment(AppState.self) private var appState

        @State private var showModelPicker = false
        @State private var showInspector = false

        var body: some View {
            @Bindable var vm = appState.chatViewModel

            NavigationSplitView {
                MacSidebarView(
                    onNewConversation: { appState.newConversation() }
                )
                .navigationSplitViewColumnWidth(min: 250, ideal: 300, max: 360)
            } detail: {
                ChatView(
                    viewModel: appState.chatViewModel,
                    onNewConversation: { appState.newConversation() }
                )
            }
            .navigationSplitViewStyle(.balanced)
            .inspector(isPresented: $showInspector) {
                ChatParametersPane(viewModel: appState.chatViewModel)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showInspector.toggle()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundStyle(showInspector ? .primary : .secondary)
                    }
                    .help("Configuration")
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        appState.newConversation()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .disabled(vm.messages.isEmpty || vm.isStreaming)
                    .keyboardShortcut("n", modifiers: .command)
                    .help("New Conversation")
                }
            }
        }
    }
#endif

#if os(macOS)
    private struct ToolbarTypingIndicatorBadge: View {
        @State private var animating = false

        var body: some View {
            HStack(spacing: 4) {
                ForEach(0 ..< 3, id: \.self) { index in
                    Circle()
                        .fill(.secondary)
                        .frame(width: 5, height: 5)
                        .scaleEffect(animating ? 1.0 : 0.55)
                        .opacity(animating ? 0.85 : 0.3)
                        .animation(
                            .easeInOut(duration: 0.6)
                                .repeatForever()
                                .delay(Double(index) * 0.15),
                            value: animating
                        )
                }
            }
            .onAppear { animating = true }
            .onDisappear { animating = false }
            .help("Generating response")
        }
    }
#endif
