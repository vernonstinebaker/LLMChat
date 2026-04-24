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

// MARK: - macOS Root View

#if os(macOS)
    @MainActor
    private struct MacContentView: View {
        @Environment(AppState.self) private var appState
        @Environment(\.openSettings) private var openSettings

        @State private var showModelPicker = false
        @State private var showInspector = false

        var body: some View {
            @Bindable var vm = appState.chatViewModel

            NavigationSplitView {
                MacSidebarView()
            } detail: {
                ChatView(viewModel: appState.chatViewModel)
            }
            .inspector(isPresented: $showInspector) {
                MacInspectorView(
                    viewModel: appState.chatViewModel,
                    openSettings: openSettings
                )
            }
            .toolbar {
                // Centre: current model — click to change
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 8) {
                        Button {
                            showModelPicker.toggle()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "cpu")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(
                                    vm.selectedModel.isEmpty
                                        ? "Select Model"
                                        : shortModelName(vm.selectedModel)
                                )
                                .font(.subheadline)
                                .foregroundStyle(vm.selectedModel.isEmpty ? .secondary : .primary)
                                .lineLimit(1)
                                .frame(maxWidth: 220, alignment: .leading)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(.regularMaterial, in: .capsule)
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
                                selectedModel: $vm.selectedModel
                            )
                            .frame(width: 380, height: 500)
                        }

                        if vm.isStreaming {
                            ToolbarTypingIndicatorBadge()
                        }
                    }
                }

                // Trailing: new conversation · inspector · settings
                ToolbarItem(placement: .primaryAction) {
                    ControlGroup {
                        Button {
                            appState.newConversation()
                        } label: {
                            Image(systemName: "square.and.pencil")
                        }
                        .disabled(vm.messages.isEmpty || vm.isStreaming)
                        .help("New Conversation")

                        Button {
                            showInspector.toggle()
                        } label: {
                            Image(systemName: "sidebar.right")
                        }
                        .help("Chat Settings")

                        Button {
                            openSettings()
                        } label: {
                            Image(systemName: "gear")
                        }
                        .help("Settings")
                    }
                    .controlSize(.large)
                }
            }
        }

        private func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }
    }

    // MARK: - macOS Inspector Panel (Chat Settings)

    @MainActor
    private struct MacInspectorView: View {
        @Environment(AppState.self) private var appState
        @Bindable var viewModel: ChatViewModel
        @State private var activeServerIDs: [UUID] = []
        let openSettings: OpenSettingsAction

        var body: some View {
            Form {
                Section("Conversation") {
                    TextField(
                        "Optional system prompt…",
                        text: $viewModel.systemPrompt,
                        axis: .vertical
                    )
                    .lineLimit(3 ... 8)
                    .padding(.vertical, 4)
                }

                Section("MCP Tools") {
                    Label(
                        "Active Servers: \(activeServers.count)",
                        systemImage: activeServers.isEmpty ? "wrench.and.screwdriver" : "checkmark.circle"
                    )
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                    if activeServers.isEmpty {
                        ContentUnavailableView(
                            "No Active MCP Servers",
                            systemImage: "wrench.and.screwdriver",
                            description: Text("Activate configured MCP servers for this conversation.")
                        )
                    } else {
                        Section("Active") {
                            ForEach(activeServers) { server in
                                HStack(spacing: 10) {
                                    inspectorServerRow(server)
                                    Button {
                                        activeServerIDs.removeAll(where: { $0 == server.id })
                                        appState.updateMCPServerSelection(activeServerIDs)
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if availableServers.isEmpty {
                        if appState.configuredMCPServers.isEmpty {
                            Button {
                                openSettings()
                            } label: {
                                Label("Configure MCP Servers in Settings", systemImage: "gear")
                            }
                            .buttonStyle(.link)
                        }
                    } else {
                        Section("Available") {
                            ForEach(availableServers) { server in
                                HStack(spacing: 10) {
                                    inspectorServerRow(server)
                                    Button {
                                        activeServerIDs.append(server.id)
                                        appState.updateMCPServerSelection(activeServerIDs)
                                    } label: {
                                        Image(systemName: "plus.circle.fill")
                                            .foregroundStyle(.tint)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                Section("Parameters") {
                    parameterCard(title: "Temperature") {
                        HStack {
                            Text("Response creativity")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(String(format: "%.1f", viewModel.temperature))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $viewModel.temperature, in: 0 ... 2, step: 0.1)
                    }

                    parameterCard(title: "Max Tokens") {
                        HStack {
                            Text("Response budget")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(viewModel.maxTokens)")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Stepper(
                            value: Binding(
                                get: { viewModel.maxTokens },
                                set: { viewModel.maxTokens = $0 }
                            ),
                            in: 512 ... 32768,
                            step: 512
                        ) {}
                    }

                    parameterCard(title: "Reasoning") {
                        Toggle("Include Reasoning", isOn: $viewModel.includeReasoning)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Chat Settings")
            .inspectorColumnWidth(min: 220, ideal: 260, max: 360)
            .onAppear {
                activeServerIDs = appState.currentConversationMCPServers.map(\.id)
            }
            .onChange(of: appState.currentConversationID) { _, _ in
                activeServerIDs = appState.currentConversationMCPServers.map(\.id)
            }
        }

        private var activeServers: [MCPServerConfig] {
            let serversByID = Dictionary(uniqueKeysWithValues: appState.configuredMCPServers.map { ($0.id, $0) })
            return activeServerIDs.compactMap { serversByID[$0] }
        }

        private var availableServers: [MCPServerConfig] {
            appState.configuredMCPServers.filter { !activeServerIDs.contains($0.id) }
        }

        private func inspectorServerRow(_ server: MCPServerConfig) -> some View {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(server.label.isEmpty ? "Untitled" : server.label)
                        .foregroundStyle(.primary)
                    Spacer(minLength: 8)
                    Text(server.transportType.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.regularMaterial, in: Capsule())
                }
                Text(server.transportType == .http ? server.url : server.command)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }

        private func parameterCard(
            title: String,
            @ViewBuilder content: () -> some View
        ) -> some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                content()
            }
            .padding(10)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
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
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .onAppear { animating = true }
            .onDisappear { animating = false }
            .help("Generating response")
        }
    }
#endif
