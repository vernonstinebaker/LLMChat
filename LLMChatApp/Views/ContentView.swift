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
    private enum MacInspectorPane: String, CaseIterable, Identifiable {
        case integrations
        case parameters
        case usage
        case trace

        var id: Self {
            self
        }

        var title: String {
            switch self {
            case .integrations: "Integrations"
            case .parameters: "Parameters"
            case .usage: "Usage"
            case .trace: "Trace"
            }
        }
    }

    @MainActor
    private struct MacContentView: View {
        @Environment(AppState.self) private var appState

        @State private var showModelPicker = false
        @State private var showInspector = false
        @State private var inspectorPane: MacInspectorPane = .integrations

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
                MacInspectorView(
                    viewModel: appState.chatViewModel,
                    selectedPane: $inspectorPane
                )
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
                        inspectorPane = .trace
                        showInspector = true
                    } label: {
                        Image(systemName: "list.bullet.rectangle")
                            .foregroundStyle(showInspector && inspectorPane == .trace ? .primary : .secondary)
                    }
                    .help("Agent Trace")
                }

                ToolbarItem {
                    inspectorPaneShortcuts
                        .frame(width: 0, height: 0)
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

        private var inspectorPaneShortcuts: some View {
            ForEach(
                Array(zip([MacInspectorPane.integrations, .parameters, .usage, .trace], ["1", "2", "3", "4"])),
                id: \.0
            ) { pane, digit in
                Button(pane.title + " Shortcut") {
                    inspectorPane = pane
                    showInspector = true
                }
                .keyboardShortcut(KeyEquivalent(Character(digit)), modifiers: .command)
                .frame(width: 0, height: 0)
                .opacity(0)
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

    @MainActor
    private struct MacInspectorView: View {
        @Environment(AppState.self) private var appState
        @Bindable var viewModel: ChatViewModel
        @Binding var selectedPane: MacInspectorPane
        @State private var editingServer: MCPServerConfig?
        @State private var pluginFilter = ""

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Configuration")
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .center)

                    HStack {
                        Spacer()
                        Picker("Configuration", selection: $selectedPane) {
                            ForEach(MacInspectorPane.allCases) { pane in
                                Text(pane.title)
                                    .tag(pane)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 280)
                        Spacer()
                    }

                    if selectedPane == .integrations {
                        integrationsPane
                    } else if selectedPane == .parameters {
                        parametersPane
                    } else if selectedPane == .usage {
                        UsageView()
                    } else {
                        tracePane
                    }
                }
                .padding(16)
            }
            .background(.bar)
            .inspectorColumnWidth(min: 240, ideal: 280, max: 340)
            .sheet(item: $editingServer) { server in
                MCPServerEditView(server: server) { saved in
                    upsertConfiguredServer(saved)
                }
            }
        }

        private var integrationsPane: some View {
            VStack(alignment: .leading, spacing: 14) {
                MacInspectorCard(
                    title: "Integrations",
                    subtitle: "Configure reusable MCP servers here. Turn them on per chat from Tools in the composer."
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        Button {
                            editingServer = MCPServerConfig()
                        } label: {
                            Label("Add Integration", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        TextField("Filter integrations…", text: $pluginFilter)
                            .textFieldStyle(.roundedBorder)
                    }
                }

                MacInspectorCard(
                    title: "Configured",
                    subtitle: filteredConfiguredServers.isEmpty
                        ? "No configured integrations"
                        : "\(filteredConfiguredServers.count) integration\(filteredConfiguredServers.count == 1 ? "" : "s")"
                ) {
                    if filteredConfiguredServers.isEmpty {
                        Text(
                            appState.configuredMCPServers.isEmpty
                                ? "No integrations configured yet."
                                : "No integrations match the current filter."
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(filteredConfiguredServers) { server in
                                HStack(spacing: 8) {
                                    integrationServerRow(server)
                                    Button {
                                        editingServer = server
                                    } label: {
                                        Image(systemName: "pencil.circle.fill")
                                            .foregroundStyle(.tint)
                                    }
                                    .buttonStyle(.plain)

                                    Button(role: .destructive) {
                                        removeConfiguredServer(server)
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
        }

        @AppStorage("llmchat_compaction_enabled") private var compactionEnabled = false
        @AppStorage("llmchat_compaction_threshold") private var compactionThreshold = 0.8

        private var parametersPane: some View {
            VStack(alignment: .leading, spacing: 14) {
                MacInspectorCard(title: "System Prompt", subtitle: "Instructions pinned to this chat.") {
                    TextField(
                        "Optional system prompt…",
                        text: $viewModel.systemPrompt,
                        axis: .vertical
                    )
                    .textFieldStyle(.plain)
                    .lineLimit(4 ... 10)
                    .padding(10)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                MacInspectorCard(
                    title: "Context Compaction",
                    subtitle: "Fold old turns into a summary when the context fills up."
                ) {
                    Toggle("Compact long conversations", isOn: $compactionEnabled)
                    if compactionEnabled {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Threshold")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.0f%%", compactionThreshold * 100))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: $compactionThreshold, in: 0.5 ... 0.95, step: 0.05)
                        }
                    }
                }

                MacInspectorCard(title: "Sampling", subtitle: "Tune creativity and response budget.") {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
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

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Response budget")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(viewModel.maxTokens)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(viewModel.maxTokens) },
                                    set: { viewModel.maxTokens = Int($0.rounded()) }
                                ),
                                in: 512 ... 32768,
                                step: 512
                            )
                        }
                    }
                }
            }
            .persistsChatParameters(appState, viewModel)
        }

        private var tracePane: some View {
            let traceEntries = AgentTraceEntry.build(from: viewModel.messages)

            return MacInspectorCard(
                title: "Agent Trace",
                subtitle: traceSubtitle
            ) {
                AgentTraceView(
                    entries: traceEntries,
                    isStreaming: viewModel.isStreaming,
                    streamingToolCalls: viewModel.streamingToolCalls
                )
                .frame(minHeight: 260)
            }
        }

        private var traceSubtitle: String {
            AgentTracePresentation.subtitle(
                for: AgentTraceEntry.build(from: viewModel.messages),
                isStreaming: viewModel.isStreaming,
                streamingToolCalls: viewModel.streamingToolCalls
            )
        }

        private var filteredConfiguredServers: [MCPServerConfig] {
            guard !pluginFilter.isEmpty else { return appState.configuredMCPServers }
            return appState.configuredMCPServers.filter {
                $0.label.localizedCaseInsensitiveContains(pluginFilter)
                    || $0.command.localizedCaseInsensitiveContains(pluginFilter)
                    || $0.url.localizedCaseInsensitiveContains(pluginFilter)
            }
        }

        private func integrationServerRow(_ server: MCPServerConfig) -> some View {
            VStack(alignment: .leading, spacing: 4) {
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

                Text(
                    appState.currentConversationMCPServerIDs.contains(server.id)
                        ? "Enabled in this chat"
                        : "Disabled in this chat"
                )
                .font(.caption2)
                .foregroundStyle(
                    appState.currentConversationMCPServerIDs.contains(server.id)
                        ? AnyShapeStyle(.tint)
                        : AnyShapeStyle(.tertiary)
                )
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }

        private func upsertConfiguredServer(_ server: MCPServerConfig) {
            var servers = appState.configuredMCPServers
            if let index = servers.firstIndex(where: { $0.id == server.id }) {
                servers[index] = server
            } else {
                servers.append(server)
            }
            appState.updateConfiguredMCPServers(servers)
        }

        private func removeConfiguredServer(_ server: MCPServerConfig) {
            var servers = appState.configuredMCPServers
            servers.removeAll { $0.id == server.id }
            appState.updateConfiguredMCPServers(servers)
        }
    }

    private struct MacInspectorCard<Content: View>: View {
        let title: String
        let subtitle: String
        let content: Content

        init(title: String, subtitle: String, @ViewBuilder content: () -> Content) {
            self.title = title
            self.subtitle = subtitle
            self.content = content()
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                content
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(0.06))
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
