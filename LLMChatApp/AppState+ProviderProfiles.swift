import Foundation
import LLMChatKit
import SwiftData

// MARK: - AppState Provider Profiles

extension AppState {
    func loadProviderProfiles(
        legacyConfig: ServerConnectionConfig,
        legacyAnthropicKey: String,
        legacyGeminiKey: String
    ) {
        var profiles = ProviderProfileStore.load()
        if profiles.isEmpty, !UserDefaults.standard.bool(forKey: ProviderProfileStore.migratedKey) {
            profiles = ProviderProfileStore.migrateLegacy(
                config: legacyConfig,
                anthropicKey: legacyAnthropicKey,
                geminiKey: legacyGeminiKey
            )
            UserDefaults.standard.set(true, forKey: ProviderProfileStore.migratedKey)
        }
        if !Self.isTestEnvironment {
            for index in profiles.indices where !profiles[index].apiKey.isEmpty {
                keychain.store(profiles[index].apiKey, for: profileCredentialKey(profiles[index]))
                profiles[index].apiKey = ""
            }
            // The legacy single-provider config was the other plaintext API
            // key location. Its endpoint is still useful for migration, but
            // its token must not be retained after profiles take ownership.
            if config.authToken != nil {
                config.authToken = nil
            }
        }
        ProviderProfileStore.save(profiles)
        providerProfiles = profiles
        activeProviderProfileID = ProviderProfileStore.loadActiveID()
            ?? providerProfiles.first(where: \.isEnabled)?.id
            ?? providerProfiles.first?.id
    }

    var providerHealthForActiveProfile: Bool? {
        guard let profile = activeProviderProfile else { return nil }
        return modelCatalogState.health[profile.id]
    }
}

// MARK: - Model Loading

extension AppState {
    func makeProvider(for profile: ProviderProfile?) -> any ChatProvider {
        guard let profile else {
            return openAIProvider
        }
        let url = URL(string: profile.resolvedBaseURL) ??
            URL(string: "http://127.0.0.1:5801")! // swiftlint:disable:this force_unwrapping
        let apiKey = providerAPIKey(for: profile)
        switch profile.type {
        case .openAICompatible:
            return OpenAICompatibleProvider(baseURL: url, authToken: apiKey.isEmpty ? nil : apiKey)
        case .anthropic:
            return AnthropicProvider(apiKey: apiKey, baseURL: url)
        case .gemini:
            return GeminiProvider(apiKey: apiKey, baseURL: url)
        }
    }

    func providerAPIKey(for profile: ProviderProfile) -> String {
        if Self.isTestEnvironment {
            return profile.apiKey
        }
        return keychain.retrieve(for: profileCredentialKey(profile)) ?? ""
    }

    func updateProviderProfile(_ profile: ProviderProfile, apiKey: String) {
        var sanitized = profile
        sanitized.apiKey = ""
        if let index = providerProfiles.firstIndex(where: { $0.id == profile.id }) {
            providerProfiles[index] = sanitized
        } else {
            providerProfiles.append(sanitized)
        }
        guard !Self.isTestEnvironment else { return }
        keychain.store(apiKey, for: profileCredentialKey(profile))
    }

    func profileCredentialKey(_ profile: ProviderProfile) -> String {
        "provider-profile-api-key-\(profile.id.uuidString)"
    }

    var activeProviderProfile: ProviderProfile? {
        if
            let activeProviderProfileID,
            let match = providerProfiles.first(where: { $0.id == activeProviderProfileID })
        {
            return match
        }
        return providerProfiles.first(where: \.isEnabled) ?? providerProfiles.first
    }

    func loadModelsFromServer() async {
        guard let baseURL = config.baseURL else {
            modelsError = "Invalid server URL"
            return
        }

        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = config.authToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let response = try JSONDecoder().decode(ModelListResponse.self, from: data)
            availableModels = response.data
        } catch {
            modelsError = error.localizedDescription
        }
    }
}

extension AppState {
    static let configKey = "llmchat_connection_config"
    static let configuredMCPServersKey = "llmchat_configured_mcp_servers"
    static let uiTestServerURLKey = "TEST_SERVER_URL"
    static let uiTestSelectedModelKey = "TEST_SELECTED_MODEL"
    static let uiTestProjectRootPathKey = "TEST_PROJECT_ROOT_PATH"
    static let uiTestWorkspaceToolsEnabledKey = "TEST_WORKSPACE_TOOLS_ENABLED"
    static let uiTestWorkspaceMutatingToolsEnabledKey = "TEST_WORKSPACE_MUTATING_TOOLS_ENABLED"

    func saveConfig() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: Self.configKey)
        }
    }
}

// MARK: - Provider Factory

extension AppState {
    // MARK: - Provider Factory

    func rebuildProvider() {
        openAIProvider = AppState.makeOpenAIProvider(from: config)
        modelsError = nil
        Task {
            await loadModels()
            chatViewModel.loadModels(from: availableModels)
        }
    }

    func makeBaseProvider() -> any ChatProvider {
        makeProvider(for: providerProfileForCurrentModel())
    }

    /// Resolve the provider that should serve the current request: the
    /// conversation's recorded profile, else the profile whose catalog
    /// contains the selected model, else the active profile.
    func providerProfileForCurrentModel() -> ProviderProfile? {
        if
            let id = currentConversation?.providerProfileID,
            let profile = providerProfiles.first(where: { $0.id == id && $0.isEnabled })
        {
            return profile
        }
        if !chatViewModel.selectedModel.isEmpty {
            for profile in providerProfiles where profile.isEnabled {
                if
                    let models = modelCatalogState.catalogs[profile.id],
                    models.contains(where: { $0.id == chatViewModel.selectedModel })
                {
                    return profile
                }
            }
        }
        return activeProviderProfile
    }

    static func makeOpenAIProvider(from config: ServerConnectionConfig) -> OpenAICompatibleProvider {
        let url = config.baseURL ?? URL(string: "http://127.0.0.1:5801")! // swiftlint:disable:this force_unwrapping
        return OpenAICompatibleProvider(baseURL: url, authToken: config.authToken)
    }
}

// MARK: - Model Container Factory

extension AppState {
    // MARK: - Model Container Factory

    /// The store lives in an app-specific file. SwiftData's DEFAULT
    /// configuration points at ~/Library/Application Support/default.store —
    /// a path shared by every SwiftData app on this machine; llmserverplus's
    /// schema save dropped this app's tables there once already (2026-08-31).
    static let storeURL: URL = {
        let appDir = URL.applicationSupportDirectory
            .appending(path: "LLMChat", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        return appDir.appending(path: "LLMChat.store")
    }()

    static func makeModelContainer(inMemory: Bool) -> ModelContainer {
        // App-specific store file: SwiftData's DEFAULT configuration points at
        // ~/Library/Application Support/default.store, a path SHARED by every
        // SwiftData app on the machine — llmserverplus's schema save dropped
        // this app's tables once already (2026-08-31). Never use the default.
        let configuration = if inMemory {
            ModelConfiguration(isStoredInMemoryOnly: true)
        } else {
            ModelConfiguration(schema: nil, url: storeURL)
        }
        do {
            return try ModelContainer(
                for: ConversationRecord.self, MessageRecord.self, PromptTemplateRecord.self,
                configurations: configuration
            )
        } catch {
            fatalError("Failed to create SwiftData ModelContainer: \(error)")
        }
    }
}

// MARK: - Model Loading

extension AppState {
    // MARK: - Model Loading

    func loadModels() async {
        isLoadingModels = true
        modelsError = nil
        defer { isLoadingModels = false }

        if config.providerType == .openAICompatible {
            await loadModelsFromServer()
        } else {
            await refreshCloudModelCatalogsAndAutoCorrect()
        }
        chatViewModel.loadModels(from: availableModels)
    }

    static func loadConfig() -> ServerConnectionConfig {
        if
            CommandLine.arguments.contains("--uitesting"),
            let overrideURL = ProcessInfo.processInfo.environment[uiTestServerURLKey],
            !overrideURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            return ServerConnectionConfig(serverURL: overrideURL)
        }

        if
            let data = UserDefaults.standard.data(forKey: configKey),
            let cfg = try? JSONDecoder().decode(ServerConnectionConfig.self, from: data)
        {
            return cfg
        }
        return ServerConnectionConfig()
    }

    static func loadUITestSelectedModel() -> String? {
        guard CommandLine.arguments.contains("--uitesting") else { return nil }
        guard let model = ProcessInfo.processInfo.environment[uiTestSelectedModelKey] else {
            return nil
        }

        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func applyUITestWorkspaceOverridesIfNeeded() {
        guard CommandLine.arguments.contains("--uitesting") else { return }
        guard let conversation = currentConversation else { return }

        if let projectRootPath = Self.loadUITestProjectRootPath() {
            conversationStore.setProjectRootPath(projectRootPath, for: conversation)
        }

        if let workspaceToolsEnabled = Self.loadUITestBool(Self.uiTestWorkspaceToolsEnabledKey) {
            conversationStore.setWorkspaceToolsEnabled(workspaceToolsEnabled, for: conversation)
        }

        if let workspaceMutatingToolsEnabled = Self.loadUITestBool(Self.uiTestWorkspaceMutatingToolsEnabledKey) {
            conversationStore.setWorkspaceMutatingToolsEnabled(workspaceMutatingToolsEnabled, for: conversation)
        }
    }

    static func loadUITestProjectRootPath() -> String? {
        guard CommandLine.arguments.contains("--uitesting") else { return nil }
        guard let path = ProcessInfo.processInfo.environment[uiTestProjectRootPathKey] else {
            return nil
        }

        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func loadUITestBool(_ key: String) -> Bool? {
        guard CommandLine.arguments.contains("--uitesting") else { return nil }
        guard let value = ProcessInfo.processInfo.environment[key] else { return nil }

        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return nil
        }
    }

    func saveConfiguredMCPServers() {
        if let data = try? JSONEncoder().encode(configuredMCPServers) {
            UserDefaults.standard.set(data, forKey: Self.configuredMCPServersKey)
        }
    }

    static func loadConfiguredMCPServers() -> [MCPServerConfig] {
        guard
            let data = UserDefaults.standard.data(forKey: configuredMCPServersKey),
            let servers = try? JSONDecoder().decode([MCPServerConfig].self, from: data) else
        {
            return []
        }
        return servers
    }
}

// MARK: - Model List Response (local decode type)

private struct ModelListResponse: Decodable {
    let data: [ModelInfo]
}

// MARK: - Conversation Helpers

extension AppState {
    func renameConversation(_ conversation: ConversationRecord, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        conversationStore.setTitle(trimmed, for: conversation)
    }

    func newConversation() {
        // Every press creates a fresh conversation. The previous conversation's
        // cached view model keeps its state — an in-flight turn keeps
        // streaming in the background.
        let conv = conversationStore.createConversation(selectedModel: chatViewModel.selectedModel)
        currentConversationID = conv.id
    }

    var currentConversation: ConversationRecord? {
        guard let id = currentConversationID else { return nil }
        return conversationStore.conversations.first(where: { $0.id == id })
    }
}
