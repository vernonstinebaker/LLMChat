import LLMChatKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var providerType: ProviderType = .openAICompatible
    @State private var serverURL: String = ""
    @State private var authToken: String = ""
    @State private var anthropicAPIKey: String = ""
    @State private var geminiAPIKey: String = ""
    @State private var configuredMCPServers: [MCPServerConfig] = []
    @State private var editingMCPServer: MCPServerConfig?

    var body: some View {
        #if os(macOS)
            macSettingsBody
        #else
            iOSSettingsBody
        #endif
    }

    // MARK: - Platform Bodies

    #if os(macOS)
        /// On macOS this view lives inside the Settings scene (a persistent window).
        /// • Provider type is applied immediately so the form sections update in real-time.
        /// • URL / token / API key fields are applied when the window closes (.onDisappear).
        /// There is no Done button — that is not standard macOS Settings behaviour.
        private var macSettingsBody: some View {
            Form {
                providerSection
                if providerType == .openAICompatible {
                    serverSection
                }
                if providerType != .openAICompatible {
                    apiKeySection
                }
                mcpSection
            }
            .formStyle(.grouped)
            .frame(width: 420)
            .navigationTitle("Settings")
            .onAppear {
                loadFromAppState()
            }
            .onDisappear {
                applySettings()
            }
            .onChange(of: providerType) { _, _ in
                applySettings()
            }
            .sheet(item: $editingMCPServer) { server in
                MCPServerEditView(server: server) { saved in
                    upsertConfiguredMCPServer(saved)
                }
            }
        }
    #else
        private var iOSSettingsBody: some View {
            NavigationStack {
                Form {
                    providerSection
                    mcpSection
                    if providerType == .openAICompatible {
                        serverSection
                    }
                    if providerType != .openAICompatible {
                        apiKeySection
                    }
                }
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            applyAndDismiss()
                        }
                    }
                }
                .onAppear {
                    loadFromAppState()
                }
            }
        }

    #endif

    // MARK: - Sections

    private var providerSection: some View {
        Section("Provider") {
            Picker("Type", selection: $providerType) {
                ForEach(ProviderType.allCases, id: \.self) { type in
                    Text(type.displayName).tag(type)
                }
            }
        }
    }

    private var serverSection: some View {
        Section {
            LabeledContent("URL") {
                TextField("http://127.0.0.1:5801", text: $serverURL)
                #if os(iOS)
                    .textInputAutocapitalization(.never)
                #endif
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
                #if os(iOS)
                    .keyboardType(.URL)
                #endif
            }
            LabeledContent("Auth Token") {
                SecureField("Optional", text: $authToken)
                    .multilineTextAlignment(.trailing)
            }
        } header: {
            Text("Server")
        } footer: {
            Text("The base URL of your OpenAI-compatible server (e.g. http://192.168.1.100:5801)")
        }
    }

    @ViewBuilder
    private var apiKeySection: some View {
        switch providerType {
        case .anthropic:
            Section {
                LabeledContent("API Key") {
                    SecureField("sk-ant-…", text: $anthropicAPIKey)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Anthropic")
            }
        case .gemini:
            Section {
                LabeledContent("API Key") {
                    SecureField("AI…", text: $geminiAPIKey)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Google Gemini")
            }
        case .openAICompatible:
            EmptyView()
        }
    }

    private var mcpSection: some View {
        Section {
            #if os(iOS)
                NavigationLink {
                    MCPSettingsView(storesGlobally: true)
                        .environment(appState)
                } label: {
                    Label("Configured MCP Servers", systemImage: "wrench.and.screwdriver")
                }
                .accessibilityIdentifier("settings.configuredMCPServers")
            #else
                if configuredMCPServers.isEmpty {
                    Text("No configured MCP servers yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(configuredMCPServers) { server in
                        HStack(spacing: 12) {
                            Button {
                                editingMCPServer = server
                            } label: {
                                settingsServerRow(server)
                            }
                            .buttonStyle(.plain)

                            Button(role: .destructive) {
                                removeConfiguredMCPServer(server)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Remove Server")
                        }
                    }
                }

                Button {
                    editingMCPServer = MCPServerConfig()
                } label: {
                    Label("Add MCP Server", systemImage: "plus")
                }
                .accessibilityIdentifier("settings.configuredMCPServers")
            #endif
        } header: {
            Text("MCP Servers")
        } footer: {
            Text("Configure reusable MCP servers here. Activate them per conversation from the inspector.")
        }
    }

    // MARK: - Helpers

    private func loadFromAppState() {
        providerType = appState.config.providerType
        serverURL = appState.config.serverURL
        authToken = appState.config.authToken ?? ""
        anthropicAPIKey = appState.anthropicAPIKey
        geminiAPIKey = appState.geminiAPIKey
        configuredMCPServers = appState.configuredMCPServers
    }

    private func applySettings() {
        let trimmedURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedToken = authToken.trimmingCharacters(in: .whitespacesAndNewlines)
        appState.config = ServerConnectionConfig(
            serverURL: trimmedURL.isEmpty ? ServerConnectionConfig.defaultServerURL : trimmedURL,
            authToken: trimmedToken.isEmpty ? nil : trimmedToken,
            providerType: providerType
        )
        appState.anthropicAPIKey = anthropicAPIKey
        appState.geminiAPIKey = geminiAPIKey
        appState.rebuildProvider()
    }

    private func upsertConfiguredMCPServer(_ server: MCPServerConfig) {
        if let index = configuredMCPServers.firstIndex(where: { $0.id == server.id }) {
            configuredMCPServers[index] = server
        } else {
            configuredMCPServers.append(server)
        }
        appState.updateConfiguredMCPServers(configuredMCPServers)
    }

    private func removeConfiguredMCPServer(_ server: MCPServerConfig) {
        configuredMCPServers.removeAll { $0.id == server.id }
        appState.updateConfiguredMCPServers(configuredMCPServers)
    }

    private func settingsServerRow(_ server: MCPServerConfig) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(server.label.isEmpty ? "Untitled" : server.label)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Text(server.transportType == .http ? server.url : server.command)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(server.transportType.displayName)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.08), in: Capsule())

            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }

    private func applyAndDismiss() {
        applySettings()
        dismiss()
    }
}
