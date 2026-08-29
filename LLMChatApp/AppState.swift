import Foundation
import LLMChatKit
import SwiftData

// MARK: - Provider Type

enum ProviderType: String, Codable, CaseIterable, Equatable {
    case openAICompatible = "openai"
    case anthropic
    case gemini

    var displayName: String {
        switch self {
        case .openAICompatible: "OpenAI-Compatible"
        case .anthropic: "Anthropic"
        case .gemini: "Google Gemini"
        }
    }
}

// MARK: - Server Connection Config

struct ServerConnectionConfig: Equatable {
    var serverURL: String
    var authToken: String?
    var providerType: ProviderType

    var baseURL: URL? {
        var urlString = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !urlString.hasPrefix("http://"), !urlString.hasPrefix("https://") {
            urlString = "http://\(urlString)"
        }
        return URL(string: urlString)
    }

    static let defaultServerURL = "http://127.0.0.1:5801"

    init(
        serverURL: String = defaultServerURL,
        authToken: String? = nil,
        providerType: ProviderType = .openAICompatible
    ) {
        self.serverURL = serverURL
        self.authToken = authToken
        self.providerType = providerType
    }
}

// MARK: - ServerConnectionConfig Codable

extension ServerConnectionConfig: Codable {
    enum CodingKeys: String, CodingKey {
        case serverURL, authToken, providerType
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        serverURL = try container.decode(String.self, forKey: .serverURL)
        authToken = try container.decodeIfPresent(String.self, forKey: .authToken)
        // Older stored data won't have providerType — default to .openAICompatible.
        providerType = try container.decodeIfPresent(ProviderType.self, forKey: .providerType)
            ?? .openAICompatible
    }
}

// MARK: - App State

@MainActor
@Observable
final class AppState {
    // MARK: - Persisted Config

    var config: ServerConnectionConfig {
        didSet {
            if config != oldValue {
                saveConfig()
            }
        }
    }

    // MARK: - Runtime State

    var availableModels: [ModelInfo] = []
    var isLoadingModels: Bool = false
    var modelsError: String?
    var configuredMCPServers: [MCPServerConfig] = [] {
        didSet {
            if configuredMCPServers != oldValue {
                saveConfiguredMCPServers()
            }
        }
    }

    // MARK: - Model Preferences

    let modelPreferences = ModelPreferences()

    // MARK: - Keychain-backed API Keys

    /// The vault's `.userPresence` guard requires authentication UI on reads,
    /// which test processes cannot provide; skip keychain access entirely there.
    static var isTestEnvironment: Bool {
        CommandLine.arguments.contains("--uitesting")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    var anthropicAPIKey: String = "" {
        didSet {
            guard !Self.isTestEnvironment else { return }
            keychain.store(anthropicAPIKey, for: .anthropicAPIKey)
        }
    }

    var geminiAPIKey: String = "" {
        didSet {
            guard !Self.isTestEnvironment else { return }
            keychain.store(geminiAPIKey, for: .geminiAPIKey)
        }
    }

    func makeChatRuntime(baseOverride: (any ChatRuntime)? = nil) -> any ChatRuntime {
        let baseProvider = makeBaseProvider()
        let clients = currentConversationMCPServers.compactMap { $0.makeClient() }
        let workspaceCatalogs = makeWorkspaceToolCatalogs()
        let workspaceExecutor = workspaceCatalogs.isEmpty ? nil : WorkspaceToolExecutor(
            projectRootPath: currentConversationProjectRootPath ?? ""
        )

        let runtime: any ChatRuntime
        if let baseOverride {
            runtime = baseOverride
        } else if !workspaceCatalogs.isEmpty, let workspaceExecutor {
            let mcpCatalog = clients.isEmpty ? nil : MCPToolCatalog(clients: clients)
            let compositeCatalog = CompositeToolCatalog(
                catalogs: workspaceCatalogs + (mcpCatalog.map { [$0] } ?? [])
            )
            var workspaceToolNames: [String] = []
            for catalog in workspaceCatalogs {
                if catalog is WorkspaceToolCatalog {
                    workspaceToolNames.append(contentsOf: WorkspaceToolCatalog.toolNames)
                } else if catalog is WorkspaceMutatingToolCatalog {
                    workspaceToolNames.append(contentsOf: WorkspaceMutatingToolCatalog.toolNames)
                }
            }
            let gatedExecutor: any ToolExecutor = if mutatingApprovalGrantedForCurrentConversation {
                workspaceExecutor
            } else {
                ApprovingToolExecutor(
                    wrapping: workspaceExecutor,
                    mutatingToolNames: Self.mutatingToolNames
                ) { [weak self] call in
                    await self?.requestToolApproval(call) ?? false
                }
            }
            let routes = [
                CompositeToolExecutor.Route(
                    toolNames: workspaceToolNames,
                    executor: gatedExecutor
                )
            ] + (clients.isEmpty ? [] : [CompositeToolExecutor.Route(executor: MCPToolExecutor(clients: clients))])

            runtime = AgentRuntime(
                base: baseProvider,
                toolCatalog: compositeCatalog,
                toolExecutor: CompositeToolExecutor(routes: routes)
            )
        } else if clients.isEmpty {
            runtime = ProviderChatRuntime(provider: baseProvider)
        } else {
            runtime = AgentRuntime(
                base: baseProvider,
                toolCatalog: MCPToolCatalog(clients: clients),
                toolExecutor: MCPToolExecutor(clients: clients)
            )
        }

        guard let projectRootPath = currentConversation?.projectRootPath, !projectRootPath.isEmpty else {
            return runtime
        }

        let projectContextRuntime = ProjectContextChatRuntime(
            base: runtime,
            projectRootPath: projectRootPath,
            baseSystemPrompt: chatViewModel.systemPrompt
        )
        // A base override is a test seam: return it unwrapped so tests can
        // introspect the exact runtime composition.
        if baseOverride != nil {
            return projectContextRuntime
        }
        return makeCompactingRuntime(base: projectContextRuntime)
    }

    // MARK: - MCP Server Management

    var currentConversationMCPServerIDs: [UUID] {
        guard let conversation = currentConversation else { return [] }
        return decodeMCPServerSelection(from: conversation.mcpServersJSON)
    }

    var currentConversationMCPServers: [MCPServerConfig] {
        let configuredByID = Dictionary(uniqueKeysWithValues: configuredMCPServers.map { ($0.id, $0) })
        return currentConversationMCPServerIDs.compactMap { configuredByID[$0] }
    }

    var currentConversationProjectRootPath: String? {
        currentConversation?.projectRootPath
    }

    var currentConversationWorkspaceToolsEnabled: Bool {
        currentConversation?.workspaceToolsEnabled == true
    }

    var currentConversationWorkspaceMutatingToolsEnabled: Bool {
        currentConversation?.workspaceMutatingToolsEnabled == true
    }

    func updateMCPServerSelection(_ serverIDs: [UUID]) {
        guard let conversation = currentConversation else { return }
        conversationStore.setMCPServerSelection(uniqueServerIDs(serverIDs), for: conversation)
    }

    func updateProjectRootPath(_ path: String?) {
        guard let conversation = currentConversation else { return }
        conversationStore.setProjectRootPath(path, for: conversation)
    }

    func updateWorkspaceToolsEnabled(_ isEnabled: Bool) {
        guard let conversation = currentConversation else { return }
        conversationStore.setWorkspaceToolsEnabled(isEnabled, for: conversation)
    }

    func updateWorkspaceMutatingToolsEnabled(_ isEnabled: Bool) {
        guard let conversation = currentConversation else { return }
        conversationStore.setWorkspaceMutatingToolsEnabled(isEnabled, for: conversation)
    }

    func updateConfiguredMCPServers(_ servers: [MCPServerConfig]) {
        configuredMCPServers = servers
        pruneMCPSelections(toConfiguredServerIDs: Set(servers.map(\.id)))
    }

    // MARK: - Persistence

    private var modelContainer: ModelContainer
    let conversationStore: ConversationStore
    let promptTemplateStore: PromptTemplateStore
    let chatViewModel: ChatViewModel

    private(set) var currentConversationID: UUID?

    // MARK: - Private

    private var openAIProvider: OpenAICompatibleProvider
    private let keychain = KeychainStore()

    // MARK: - Init

    init() {
        if Self.isUITesting {
            Self.resetUITestPersistentState()
        }

        let cfg = AppState.loadConfig()
        config = cfg
        configuredMCPServers = AppState.loadConfiguredMCPServers()
        openAIProvider = AppState.makeOpenAIProvider(from: cfg)

        let isTesting = Self.isTestEnvironment
        let container = AppState.makeModelContainer(inMemory: isTesting)
        modelContainer = container

        let store = ConversationStore(modelContext: container.mainContext)
        conversationStore = store
        promptTemplateStore = PromptTemplateStore(modelContext: container.mainContext)

        let vm = ChatViewModel()
        chatViewModel = vm

        if let first = store.conversations.first {
            currentConversationID = first.id
            let msgs = first.messages
                .sorted { $0.order < $1.order }
                .map(\.asChatMessage)
            vm.loadMessages(
                msgs,
                selectedModel: first.selectedModel.isEmpty ? nil : first.selectedModel
            )
            if let systemPrompt = first.systemPrompt {
                vm.systemPrompt = systemPrompt
            }
            if let temperature = first.temperature {
                vm.temperature = temperature
            }
            if let maxTokens = first.maxTokens {
                vm.maxTokens = maxTokens
            }
            if let includeReasoning = first.includeReasoning {
                vm.includeReasoning = includeReasoning
            }
        } else {
            let conv = store.createConversation(selectedModel: "")
            currentConversationID = conv.id
        }

        if let uiTestSelectedModel = Self.loadUITestSelectedModel() {
            chatViewModel.selectedModel = uiTestSelectedModel
            currentConversation?.selectedModel = uiTestSelectedModel
        }

        applyUITestWorkspaceOverridesIfNeeded()

        loadConversationSortOrder()
        loadContextWindowResolver()
        Task { await refreshCloudModelCatalogsAndAutoCorrect() }

        // Load keychain-backed keys after init properties are set.
        if !isTesting {
            anthropicAPIKey = keychain.retrieve(for: .anthropicAPIKey) ?? ""
            geminiAPIKey = keychain.retrieve(for: .geminiAPIKey) ?? ""
        }
    }

    static let conversationSortDefaultsKey = "llmchat_conversation_sort"

    /// Live cloud model catalogs and provider reachability.
    var modelCatalogState = ModelCatalogState()

    /// Mutating tool call awaiting user approval, if any.
    var pendingToolApproval: PendingToolApproval?

    var contextWindowResolver: ContextWindowResolver = .init() {
        didSet {
            guard contextWindowResolver != oldValue else { return }
            if let data = try? JSONEncoder().encode(contextWindowResolver), !data.isEmpty {
                UserDefaults.standard.set(data, forKey: Self.contextWindowResolverDefaultsKey)
            }
        }
    }

    var conversationSortOrder: ConversationSortOrder = .recentlyUpdated {
        didSet {
            guard conversationSortOrder != oldValue else { return }
            UserDefaults.standard.set(conversationSortOrder.rawValue, forKey: Self.conversationSortDefaultsKey)
            conversationStore.resort(conversationSortOrder)
        }
    }

    // MARK: - Conversation Management

    func loadConversation(_ conversation: ConversationRecord) {
        currentConversationID = conversation.id
        let msgs = conversation.messages
            .sorted { $0.order < $1.order }
            .map(\.asChatMessage)
        chatViewModel.loadMessages(
            msgs,
            selectedModel: conversation.selectedModel.isEmpty ? nil : conversation.selectedModel
        )
        applyPersistedChatParameters(from: conversation)
    }

    func updateChatParameters(
        systemPrompt: String,
        temperature: Double,
        maxTokens: Int,
        includeReasoning: Bool
    ) {
        chatViewModel.systemPrompt = systemPrompt
        chatViewModel.temperature = temperature
        chatViewModel.maxTokens = maxTokens
        chatViewModel.includeReasoning = includeReasoning
        persistChatParameters()
    }

    /// Persists the current chat parameters onto the current conversation.
    func persistChatParameters() {
        guard let conv = currentConversation else { return }
        conversationStore.setChatParameters(
            ChatParameters(
                systemPrompt: chatViewModel.systemPrompt,
                temperature: chatViewModel.temperature,
                maxTokens: chatViewModel.maxTokens,
                includeReasoning: chatViewModel.includeReasoning
            ),
            for: conv
        )
    }

    private func applyPersistedChatParameters(from conversation: ConversationRecord) {
        chatViewModel.resetChatParameters()
        if let systemPrompt = conversation.systemPrompt {
            chatViewModel.systemPrompt = systemPrompt
        }
        if let temperature = conversation.temperature {
            chatViewModel.temperature = temperature
        }
        if let maxTokens = conversation.maxTokens {
            chatViewModel.maxTokens = maxTokens
        }
        if let includeReasoning = conversation.includeReasoning {
            chatViewModel.includeReasoning = includeReasoning
        }
    }

    func saveCurrentConversation() {
        guard
            let id = currentConversationID,
            let conv = conversationStore.conversations.first(where: { $0.id == id }) else { return }

        conv.selectedModel = chatViewModel.selectedModel
        conversationStore.syncMessages(
            chatViewModel.messages,
            tokenCount: chatViewModel.tokenCount,
            to: conv,
            usageByMessageID: chatViewModel.usageByMessageID
        )
        if conv.title == "New Conversation" {
            conversationStore.autoTitle(for: conv, from: chatViewModel.messages)
        }
    }

    func deleteConversation(_ conversation: ConversationRecord) {
        conversationStore.delete(conversation)

        if conversation.id == currentConversationID {
            if let replacement = conversationStore.conversations.first {
                loadConversation(replacement)
            } else {
                let conv = conversationStore.createConversation(selectedModel: chatViewModel.selectedModel)
                currentConversationID = conv.id
                chatViewModel.clearConversation()
                applyPersistedChatParameters(from: conv)
            }
        }
    }

    private func uniqueServerIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    private func makeWorkspaceToolCatalogs() -> [any ToolCatalog] {
        guard currentConversationWorkspaceToolsEnabled else { return [] }
        guard let projectRootPath = currentConversationProjectRootPath, !projectRootPath.isEmpty else {
            return []
        }

        var catalogs: [any ToolCatalog] = [WorkspaceToolCatalog(projectRootPath: projectRootPath)]
        if currentConversationWorkspaceMutatingToolsEnabled {
            catalogs.append(WorkspaceMutatingToolCatalog(projectRootPath: projectRootPath))
        }
        return catalogs
    }

    private func decodeMCPServerSelection(from json: String) -> [UUID] {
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

    private func pruneMCPSelections(toConfiguredServerIDs configuredIDs: Set<UUID>) {
        for conversation in conversationStore.conversations {
            let validIDs = decodeMCPServerSelection(from: conversation.mcpServersJSON)
                .filter { configuredIDs.contains($0) }
            conversationStore.setMCPServerSelection(validIDs, for: conversation)
        }
    }

    private static var isUITesting: Bool {
        CommandLine.arguments.contains("--uitesting")
    }

    private static func resetUITestPersistentState() {
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: configuredMCPServersKey)

        let keychain = KeychainStore()
        keychain.delete(for: .anthropicAPIKey)
        keychain.delete(for: .geminiAPIKey)
    }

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
        switch config.providerType {
        case .openAICompatible:
            openAIProvider
        case .anthropic:
            AnthropicProvider(apiKey: anthropicAPIKey)
        case .gemini:
            GeminiProvider(apiKey: geminiAPIKey)
        }
    }

    private static func makeOpenAIProvider(from config: ServerConnectionConfig) -> OpenAICompatibleProvider {
        let url = config.baseURL ?? URL(string: "http://127.0.0.1:5801")! // swiftlint:disable:this force_unwrapping
        return OpenAICompatibleProvider(baseURL: url, authToken: config.authToken)
    }

    // MARK: - Model Container Factory

    private static func makeModelContainer(inMemory: Bool) -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(
                for: ConversationRecord.self, MessageRecord.self, PromptTemplateRecord.self,
                configurations: configuration
            )
        } catch {
            fatalError("Failed to create SwiftData ModelContainer: \(error)")
        }
    }

    // MARK: - Model Loading

    func loadModels() async {
        isLoadingModels = true
        modelsError = nil
        defer { isLoadingModels = false }

        switch config.providerType {
        case .anthropic:
            availableModels = AnthropicProvider.knownModels
        case .gemini:
            availableModels = GeminiProvider.knownModels
        case .openAICompatible:
            await loadModelsFromServer()
        }
    }

    private func loadModelsFromServer() async {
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

private extension AppState {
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
        if let reusable = draftConversation() {
            currentConversationID = reusable.id
            chatViewModel.clearConversation()
            applyPersistedChatParameters(from: reusable)
            return
        }

        chatViewModel.clearConversation()
        let conv = conversationStore.createConversation(selectedModel: chatViewModel.selectedModel)
        currentConversationID = conv.id
        applyPersistedChatParameters(from: conv)
    }

    private func draftConversation() -> ConversationRecord? {
        conversationStore.conversations.first {
            $0.title == "New Conversation" && $0.messages.isEmpty
        }
    }

    var currentConversation: ConversationRecord? {
        guard let id = currentConversationID else { return nil }
        return conversationStore.conversations.first(where: { $0.id == id })
    }
}
