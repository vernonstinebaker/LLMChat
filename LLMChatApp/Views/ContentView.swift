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
                ToolbarItem(placement: .principal) {
                    modelToolbarMenu(viewModel: vm)
                }

                ToolbarSpacer(.flexible, placement: .primaryAction)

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

        private func modelToolbarMenu(viewModel vm: ChatViewModel) -> some View {
            HStack(spacing: 12) {
                Button {
                    showModelPicker.toggle()
                } label: {
                    HStack(spacing: 10) {
                        Text(providerBadgeTitle)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.82))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.14), in: Capsule())

                        Text(
                            vm.selectedModel.isEmpty
                                ? "Select Model"
                                : shortModelName(vm.selectedModel)
                        )
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .keyboardShortcut("k", modifiers: .command)
                    .background(
                        LinearGradient(
                            colors: [
                                Color.accentColor.opacity(0.95),
                                Color.accentColor.opacity(0.78)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(.white.opacity(0.14))
                    }
                }
                .buttonStyle(.plain)
                .help(vm.selectedModel.isEmpty ? "Select Model" : vm.selectedModel)
                .popover(isPresented: $showModelPicker, arrowEdge: .bottom) {
                    ModelPickerSheet(
                        models: appState.availableModels,
                        modelPreferences: appState.modelPreferences,
                        isLoading: appState.isLoadingModels,
                        errorMessage: appState.modelsError,
                        onRefresh: {
                            Task {
                                await appState.loadModels()
                                appState.chatViewModel.loadModels(from: appState.availableModels)
                            }
                        },
                        selectedModel: Binding(
                            get: { vm.selectedModel },
                            set: { vm.selectedModel = $0 }
                        )
                    )
                    .frame(width: 380, height: 500)
                }

                if vm.isStreaming {
                    ToolbarTypingIndicatorBadge()
                }
            }
        }

        private var providerBadgeTitle: String {
            switch appState.config.providerType {
            case .openAICompatible: "OpenAI"
            case .anthropic: "Anthropic"
            case .gemini: "Gemini"
            }
        }

        private func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }
    }

    // MARK: - macOS Inspector Panel (Chat Settings)

    // Chat-scoped configuration lives in ChatParametersPane (parameters only);
    // app configuration (providers, MCP, insights, prompts) moved to the
    // Settings window (AppSettingsView).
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
