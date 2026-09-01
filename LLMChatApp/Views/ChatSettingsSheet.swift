import LLMChatKit
import SwiftUI

// MARK: - Chat Settings Sheet (iOS / iPadOS)

#if !os(macOS)
    @MainActor
    struct ChatSettingsSheet: View {
        @Environment(AppState.self) private var appState
        @Bindable var viewModel: ChatViewModel
        @Environment(\.dismiss) private var dismiss
        @State private var showMCPTools = false
        @AppStorage("llmchat_compaction_enabled") private var compactionEnabled = false
        @AppStorage("llmchat_compaction_threshold") private var compactionThreshold = 0.8

        var body: some View {
            NavigationStack {
                Form {
                    mcpSection

                    workspaceSection

                    Section("System Prompt") {
                        TextField("System prompt…", text: $viewModel.systemPrompt, axis: .vertical)
                            .lineLimit(3 ... 6)
                    }
                    Section("Parameters") {
                        VStack(alignment: .leading) {
                            HStack {
                                Text("Temperature")
                                Spacer()
                                Text(String(format: "%.1f", viewModel.temperature))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: $viewModel.temperature, in: 0 ... 2, step: 0.1)
                        }

                        VStack(alignment: .leading) {
                            HStack {
                                Text("Max Tokens")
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

                        Toggle("Include Reasoning", isOn: $viewModel.includeReasoning)

                        Toggle("Compact Long Conversations", isOn: $compactionEnabled)
                        if compactionEnabled {
                            VStack(alignment: .leading) {
                                HStack {
                                    Text("Threshold")
                                    Spacer()
                                    Text(String(format: "%.0f%%", compactionThreshold * 100))
                                        .monospacedDigit()
                                }
                                Slider(value: $compactionThreshold, in: 0.5 ... 0.95, step: 0.05)
                            }
                        }
                    }
                }
                .navigationTitle("Chat Settings")
                .navigationBarTitleDisplayMode(.inline)
                .persistsChatParameters(appState, viewModel)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $showMCPTools) {
                MCPSettingsView()
                    .environment(appState)
            }
            .appSheetPresentation()
        }

        private var mcpSection: some View {
            Section {
                Button {
                    showMCPTools = true
                } label: {
                    HStack {
                        Label("MCP Tools", systemImage: "wrench.and.screwdriver")
                        Spacer()
                        Text("\(appState.currentConversationMCPServers.count) active")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .accessibilityIdentifier("chatSettings.mcpTools")
            } footer: {
                Text("Activate configured MCP servers for this conversation.")
            }
        }

        private var workspaceSection: some View {
            Section {
                Toggle(
                    "Enable Workspace Tools",
                    isOn: Binding(
                        get: { appState.currentConversationWorkspaceToolsEnabled },
                        set: { appState.updateWorkspaceToolsEnabled($0) }
                    )
                )
                .disabled(appState.currentConversationProjectRootPath == nil)
                .accessibilityIdentifier("chatSettings.workspaceTools")

                Toggle(
                    "Enable Mutating Workspace Tools",
                    isOn: Binding(
                        get: { appState.currentConversationWorkspaceMutatingToolsEnabled },
                        set: { appState.updateWorkspaceMutatingToolsEnabled($0) }
                    )
                )
                .disabled(appState.currentConversationProjectRootPath == nil)
                .accessibilityIdentifier("chatSettings.workspaceMutatingTools")
            } footer: {
                if appState.currentConversationProjectRootPath == nil {
                    Text("Attach a project on macOS before enabling local workspace tools for this conversation.")
                } else if appState.currentConversationWorkspaceMutatingToolsEnabled {
                    Text(
                        "Allow read, write, and exact text replacement tools inside the attached project " +
                            "for this conversation."
                    )
                } else {
                    Text("Allow read-only local workspace tools inside the attached project for this conversation.")
                }
            }
        }
    }
#endif
