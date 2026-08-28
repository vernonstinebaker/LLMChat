import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var providerType: ProviderType = .openAICompatible
    @State private var serverURL: String = ""
    @State private var authToken: String = ""
    @State private var anthropicAPIKey: String = ""
    @State private var geminiAPIKey: String = ""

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
                promptSection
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
        }
    #else
        private var iOSSettingsBody: some View {
            NavigationStack {
                Form {
                    providerSection
                    promptSection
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

    private var promptSection: some View {
        Section {
            #if os(iOS)
                NavigationLink {
                    PromptLibraryView()
                } label: {
                    Label("Prompt Library", systemImage: "text.book.closed")
                }
                .accessibilityIdentifier("settings.promptLibrary")
            #else
                PromptLibraryView()
            #endif
        } header: {
            Text("Prompt Library")
        }
    }

    private var mcpSection: some View {
        Section {
            #if os(iOS)
                NavigationLink {
                    UsageView()
                } label: {
                    Label("Usage", systemImage: "chart.bar")
                }
                .accessibilityIdentifier("settings.usage")

                NavigationLink {
                    MCPSettingsView(storesGlobally: true)
                        .environment(appState)
                } label: {
                    Label("Configured MCP Servers", systemImage: "wrench.and.screwdriver")
                }
                .accessibilityIdentifier("settings.configuredMCPServers")
            #else
                Text("Manage integrations from the chat drawer's Integrations tab.")
                    .foregroundStyle(.secondary)
            #endif
        } header: {
            Text("MCP Servers")
        } footer: {
            Text("Reusable MCP servers are configured once and enabled per conversation from the chat composer.")
        }
    }

    // MARK: - Helpers

    private func loadFromAppState() {
        providerType = appState.config.providerType
        serverURL = appState.config.serverURL
        authToken = appState.config.authToken ?? ""
        anthropicAPIKey = appState.anthropicAPIKey
        geminiAPIKey = appState.geminiAPIKey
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

    private func applyAndDismiss() {
        applySettings()
        dismiss()
    }
}
