#if os(macOS)
    import LLMChatKit
    import SwiftUI

    // MARK: - Mac Sidebar View

    struct MacSidebarView: View {
        @Environment(AppState.self) private var appState
        @State private var selectedConversationID: UUID?
        @State private var showModelPicker = false
        @State private var showMCPSettings = false

        var body: some View {
            @Bindable var appStateB = appState
            @Bindable var vm = appState.chatViewModel

            VStack(spacing: 0) {
                historyList
                    .frame(maxHeight: .infinity)
                Divider()
                configPanel(appStateB: $appStateB, vm: $vm)
            }
            .sheet(isPresented: $showMCPSettings) {
                MCPSettingsView()
                    .environment(appState)
            }
            .onAppear {
                selectedConversationID = appState.currentConversationID
            }
            .onChange(of: appState.currentConversationID) { _, newID in
                if newID != selectedConversationID {
                    selectedConversationID = newID
                }
            }
            .onChange(of: selectedConversationID) { _, newID in
                guard
                    let newID,
                    newID != appState.currentConversationID,
                    let conv = appState.conversationStore.conversations.first(where: { $0.id == newID }) else { return }
                appState.loadConversation(conv)
            }
            .onChange(of: appState.config.providerType) { _, _ in
                appState.rebuildProvider()
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        appState.newConversation()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .disabled(
                        appState.chatViewModel.messages.isEmpty || appState.chatViewModel.isStreaming
                    )
                }
            }
        }

        // MARK: - History List

        private var historyList: some View {
            List(selection: $selectedConversationID) {
                if appState.conversationStore.conversations.isEmpty {
                    Text("No Conversations")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(appState.conversationStore.conversations, id: \.id) { conv in
                        ConversationSidebarRow(conversation: conv)
                            .tag(conv.id)
                            .contextMenu {
                                Button(role: .destructive) {
                                    appState.deleteConversation(conv)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            }
            .listStyle(.sidebar)
        }

        // MARK: - Config Panel

        private func configPanel(
            appStateB: Bindable<AppState>,
            vm: Bindable<ChatViewModel>
        ) -> some View {
            Form {
                Section {
                    Picker("Provider", selection: appStateB.config.providerType) {
                        ForEach(ProviderType.allCases, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }

                    Button {
                        showModelPicker = true
                    } label: {
                        LabeledContent("Model") {
                            Text(
                                vm.wrappedValue.selectedModel.isEmpty
                                    ? "Select…"
                                    : vm.wrappedValue.selectedModel
                            )
                            .foregroundStyle(
                                vm.wrappedValue.selectedModel.isEmpty ? .secondary : .primary
                            )
                            .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showModelPicker) {
                        ModelPickerSheet(
                            models: appState.availableModels,
                            selectedModel: vm.selectedModel
                        )
                        .frame(width: 380, height: 480)
                    }
                }

                Section("Parameters") {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Temperature")
                            Spacer()
                            Text(String(format: "%.1f", vm.wrappedValue.temperature))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: vm.temperature, in: 0 ... 2, step: 0.1)
                    }
                }

                Section("System Prompt") {
                    TextField("System prompt…", text: vm.systemPrompt, axis: .vertical)
                        .lineLimit(2 ... 4)
                }

                Section {
                    Button {
                        showMCPSettings = true
                    } label: {
                        Label("MCP Tools", systemImage: "wrench.and.screwdriver")
                    }
                }
            }
            .formStyle(.grouped)
        }
    }

    // MARK: - Sidebar Conversation Row

    private struct ConversationSidebarRow: View {
        let conversation: ConversationRecord

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(.subheadline)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if !conversation.selectedModel.isEmpty {
                        Text(conversation.selectedModel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(conversation.updatedAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 2)
        }
    }
#endif
