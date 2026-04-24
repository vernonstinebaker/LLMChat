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
    @State private var showMCPSheet = false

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
                modelSection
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
            .sheet(isPresented: $showMCPSheet) {
                MCPSettingsView()
                    .environment(appState)
            }
        }
    #else
        private var iOSSettingsBody: some View {
            NavigationStack {
                Form {
                    providerSection
                    if providerType == .openAICompatible {
                        serverSection
                    }
                    if providerType != .openAICompatible {
                        apiKeySection
                    }
                    modelSection
                    mcpSection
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
        Section("Tools") {
            #if os(iOS)
                NavigationLink {
                    MCPSettingsView()
                        .environment(appState)
                } label: {
                    Label("MCP Servers", systemImage: "wrench.and.screwdriver")
                }
            #else
                Button {
                    showMCPSheet = true
                } label: {
                    Label("MCP Servers", systemImage: "wrench.and.screwdriver")
                }
            #endif
        }
    }

    private var modelSection: some View {
        Section("Models") {
            if appState.isLoadingModels {
                HStack {
                    ProgressView()
                    Text("Loading…")
                        .foregroundStyle(.secondary)
                }
            } else if let error = appState.modelsError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            } else if appState.availableModels.isEmpty {
                Text("No models available")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(appState.availableModels) { model in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.displayName)
                                .font(.subheadline)
                            Text(model.id)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                }
            }

            Button {
                Task { await appState.loadModels() }
            } label: {
                Label("Refresh Models", systemImage: "arrow.clockwise")
            }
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
