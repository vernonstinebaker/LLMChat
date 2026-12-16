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
            // Legacy single-provider config token must not be retained after profiles take ownership.
            if config.authToken != nil { config.authToken = nil }
        }
        ProviderProfileStore.save(profiles)
        providerProfiles = profiles
        activeProviderProfileID = ProviderProfileStore.loadActiveID()
            ?? providerProfiles.first(where: \.isEnabled)?.id
            ?? providerProfiles.first?.id
    }

    func providerAPIKey(for profile: ProviderProfile) -> String {
        if Self.isTestEnvironment { return profile.apiKey }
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

    func deleteProviderProfile(_ profile: ProviderProfile) {
        guard providerProfiles.contains(where: { $0.id == profile.id }) else { return }
        providerProfiles.removeAll { $0.id == profile.id }
        modelCatalogState.statuses[profile.id] = nil

        if activeProviderProfileID == profile.id {
            activeProviderProfileID = providerProfiles.first(where: \.isEnabled)?.id
                ?? providerProfiles.first?.id
        }

        guard !Self.isTestEnvironment else { return }
        keychain.delete(for: profileCredentialKey(profile))
    }

    func profileCredentialKey(_ profile: ProviderProfile) -> String {
        "provider-profile-api-key-\(profile.id.uuidString)"
    }

    var activeProviderProfile: ProviderProfile? {
        if let id = activeProviderProfileID, let match = providerProfiles.first(where: { $0.id == id }) {
            return match
        }
        return providerProfiles.first(where: \.isEnabled) ?? providerProfiles.first
    }
}

// MARK: - Persistence & Model Container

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

    static func loadConfig() -> ServerConnectionConfig {
        if let overrideURL = loadUITestString(forKey: uiTestServerURLKey) {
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

// MARK: - UI-Test & MCP Helpers

extension AppState {
    static var isUITesting: Bool {
        CommandLine.arguments.contains("--uitesting")
    }

    static func loadUITestSelectedModel() -> String? {
        loadUITestString(forKey: uiTestSelectedModelKey)
    }

    static func loadUITestProjectRootPath() -> String? {
        loadUITestString(forKey: uiTestProjectRootPathKey)
    }

    private static func loadUITestString(forKey key: String) -> String? {
        guard isUITesting, let raw = ProcessInfo.processInfo.environment[key] else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func loadUITestBool(_ key: String) -> Bool? {
        guard let normalized = loadUITestString(forKey: key)?.lowercased() else { return nil }
        let boolLookup: [String: Bool] = [
            "1": true, "true": true, "yes": true, "on": true,
            "0": false, "false": false, "no": false, "off": false
        ]
        return boolLookup[normalized]
    }

    func applyUITestWorkspaceOverridesIfNeeded() {
        guard Self.isUITesting, let conversation = currentConversation else { return }
        if let projectRootPath = Self.loadUITestProjectRootPath() {
            conversationStore.setProjectRootPath(projectRootPath, for: conversation)
        }
        if let enabled = Self.loadUITestBool(Self.uiTestWorkspaceToolsEnabledKey) {
            conversationStore.setWorkspaceToolsEnabled(enabled, for: conversation)
        }
        if let mutating = Self.loadUITestBool(Self.uiTestWorkspaceMutatingToolsEnabledKey) {
            conversationStore.setWorkspaceMutatingToolsEnabled(mutating, for: conversation)
        }
    }

    static func resetUITestPersistentState() {
        let keys = [
            configKey, configuredMCPServersKey, ProviderProfileStore.profilesKey,
            ProviderProfileStore.activeProfileKey, ProviderProfileStore.migratedKey
        ]
        for key in keys { UserDefaults.standard.removeObject(forKey: key) }
        let keychain = KeychainStore()
        keychain.delete(for: .anthropicAPIKey)
        keychain.delete(for: .geminiAPIKey)
    }

    func seedSidebarDemoConversationsIfNeeded(in store: ConversationStore, replacing placeholder: ConversationRecord) {
        guard CommandLine.arguments.contains("--seed-sidebar-demo") else { return }
        store.delete(placeholder)
        let seeds: [(String, TimeInterval)] = [
            ("Alpha Conversation", -3 * 3600), ("Beta Conversation", -2 * 3600), ("Gamma Conversation", -1 * 3600)
        ]
        var lastID = currentConversationID
        for (title, offset) in seeds {
            let conv = store.createConversation(selectedModel: "")
            store.setTitle(title, for: conv)
            conv.updatedAt = Date().addingTimeInterval(offset)
            lastID = conv.id
        }
        store.resort(store.sortOrder)
        currentConversationID = lastID
    }

    func saveConfiguredMCPServers() {
        if let data = try? JSONEncoder().encode(configuredMCPServers) {
            UserDefaults.standard.set(data, forKey: Self.configuredMCPServersKey)
        }
    }

    static func loadConfiguredMCPServers() -> [MCPServerConfig] {
        guard
            let data = UserDefaults.standard.data(forKey: configuredMCPServersKey),
            let servers = try? JSONDecoder().decode([MCPServerConfig].self, from: data) else { return [] }
        return servers
    }

    func uniqueServerIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    func decodeMCPServerSelection(from json: String) -> [UUID] {
        let data = Data(json.utf8)
        if let ids = try? JSONDecoder().decode([UUID].self, from: data) {
            return uniqueServerIDs(ids)
        }
        // Backward compatibility for conversations created before selections were stored as IDs.
        if let servers = try? JSONDecoder().decode([MCPServerConfig].self, from: data) {
            return uniqueServerIDs(servers.map(\.id))
        }
        return []
    }

    func pruneMCPSelections(toConfiguredServerIDs configuredIDs: Set<UUID>) {
        for conversation in conversationStore.conversations {
            let validIDs = decodeMCPServerSelection(from: conversation.mcpServersJSON)
                .filter { configuredIDs.contains($0) }
            conversationStore.setMCPServerSelection(validIDs, for: conversation)
        }
    }
}

// MARK: - Conversation Lifecycle

extension AppState {
    var currentConversation: ConversationRecord? {
        guard let id = currentConversationID else { return nil }
        return conversationStore.conversations.first(where: { $0.id == id })
    }

    func renameConversation(_ conversation: ConversationRecord, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        conversationStore.setTitle(trimmed, for: conversation)
    }

    func newConversation() {
        let conv = conversationStore.createConversation(selectedModel: chatViewModel.selectedModel)
        currentConversationID = conv.id
    }

    func loadConversation(_ conversation: ConversationRecord) {
        guard conversation.id != currentConversationID else { return }
        let previousID = currentConversationID
        AppState.appLogger.debug(
            "LOAD conv id=\(conversation.id.uuidString.prefix(6), privacy: .public) title[\(conversation.title, privacy: .public)] (prev \(previousID?.uuidString.prefix(6) ?? "nil", privacy: .public))"
        )
        currentConversationID = conversation.id
    }

    func updateChatParameters(systemPrompt: String, temperature: Double, maxTokens: Int, includeReasoning: Bool) {
        chatViewModel.systemPrompt = systemPrompt
        chatViewModel.temperature = temperature
        chatViewModel.maxTokens = maxTokens
        chatViewModel.includeReasoning = includeReasoning
        persistChatParameters()
    }

    func persistChatParameters() {
        guard let conv = currentConversation else { return }
        let parameters = ChatParameters(
            systemPrompt: chatViewModel.systemPrompt,
            temperature: chatViewModel.temperature,
            maxTokens: chatViewModel.maxTokens,
            includeReasoning: chatViewModel.includeReasoning
        )
        guard
            conv.systemPrompt != parameters.systemPrompt
            || conv.temperature != parameters.temperature
            || conv.maxTokens != parameters.maxTokens
            || conv.includeReasoning != parameters.includeReasoning else { return }
        conversationStore.setChatParameters(parameters, for: conv)
    }

    func handleTurnEnd(for conversationID: UUID) {
        guard
            let vm = chatViewModelCache[conversationID],
            let conv = conversationStore.conversations.first(where: { $0.id == conversationID }) else { return }
        saveTranscript(from: vm, to: conv)
        if conversationID != currentConversationID { chatViewModelCache[conversationID] = nil }
    }

    private func saveTranscript(from vm: ChatViewModel, to conv: ConversationRecord) {
        conv.selectedModel = vm.selectedModel
        conversationStore.syncMessages(
            vm.messages,
            tokenCount: vm.tokenCount,
            to: conv,
            usageByMessageID: vm.usageByMessageID
        )
        if conv.title == "New Conversation" { conversationStore.autoTitle(for: conv, from: vm.messages) }
    }

    func saveCurrentConversation() {
        guard
            let id = currentConversationID,
            let conv = conversationStore.conversations.first(where: { $0.id == id }) else { return }
        let vm = chatViewModel
        let hasContent = !vm.messages.isEmpty || !conv.messages.isEmpty
        guard hasContent || conv.selectedModel != vm.selectedModel else { return }
        saveTranscript(from: vm, to: conv)
    }

    func deleteConversation(_ conversation: ConversationRecord) {
        let replacementModel = chatViewModelCache[conversation.id]?.selectedModel ?? ""
        if let vm = chatViewModelCache.removeValue(forKey: conversation.id) {
            vm.onTurnEnd = nil
            if vm.isStreaming { vm.stop() }
        }
        conversationStore.delete(conversation)
        guard conversation.id == currentConversationID else { return }
        if let replacement = conversationStore.conversations.first {
            loadConversation(replacement)
        } else {
            let conv = conversationStore.createConversation(selectedModel: replacementModel)
            currentConversationID = conv.id
        }
    }
}
