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

        var body: some View {
            NavigationStack {
                Form {
                    mcpSection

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
                    }
                }
                .navigationTitle("Chat Settings")
                .navigationBarTitleDisplayMode(.inline)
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
    }
#endif
