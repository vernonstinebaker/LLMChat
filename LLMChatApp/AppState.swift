import Foundation
import LLMChatKit
import OSLog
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
    static let appLogger = Logger(subsystem: "plus.agility.llmchat", category: "sidebar")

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
        let conversationID = currentConversationID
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
                    guard let conversationID else { return false }
                    return await self?.requestToolApproval(call, for: conversationID) ?? false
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

        let contextualRuntime: any ChatRuntime = if
            let projectRootPath = currentConversation?.projectRootPath,
            !projectRootPath.isEmpty
        {
            ProjectContextChatRuntime(
                base: runtime,
                projectRootPath: projectRootPath,
                baseSystemPrompt: chatViewModel.systemPrompt
            )
        } else {
            runtime
        }
        // A base override is a test seam: preserve project context but do not
        // add compaction, so tests can inspect the supplied runtime directly.
        if baseOverride != nil {
            return contextualRuntime
        }
        return makeCompactingRuntime(
            base: contextualRuntime,
            provider: baseProvider,
            model: chatViewModel.selectedModel
        )
    }

    // MARK: - Persistence

    private var modelContainer: ModelContainer
    let conversationStore: ConversationStore
    let promptTemplateStore: PromptTemplateStore

    /// Per-conversation view models (PiChat pattern): each conversation owns a
    /// cached `ChatViewModel`, so an in-flight turn keeps streaming in the
    /// background while another conversation is on screen.
    private(set) var chatViewModelCache: [UUID: ChatViewModel] = [:]

    var currentConversationID: UUID?

    /// The visible conversation's view model. Resolving through the cache is
    /// observable: switching conversations re-renders everything bound here.
    var chatViewModel: ChatViewModel {
        guard let id = currentConversationID else { return ChatViewModel() }
        return chatViewModel(for: id)
    }

    func chatViewModel(for conversationID: UUID) -> ChatViewModel {
        if let cached = chatViewModelCache[conversationID] {
            return cached
        }
        return restoreViewModel(for: conversationID)
    }

    private func restoreViewModel(for conversationID: UUID) -> ChatViewModel {
        let vm = ChatViewModel()
        if let conv = conversationStore.conversations.first(where: { $0.id == conversationID }) {
            let msgs = conv.messages
                .sorted { $0.order < $1.order }
                .map(\.asChatMessage)
            AppState.appLogger
                .debug(
                    "RESTORE conv id=\(conversationID.uuidString.prefix(6), privacy: .public) title[\(conv.title, privacy: .public)] messages=\(msgs.count, privacy: .public)"
                )
            vm.loadMessages(
                msgs,
                selectedModel: conv.selectedModel.isEmpty ? nil : conv.selectedModel
            )
            if let systemPrompt = conv.systemPrompt {
                vm.systemPrompt = systemPrompt
            }
            if let temperature = conv.temperature {
                vm.temperature = temperature
            }
            if let maxTokens = conv.maxTokens {
                vm.maxTokens = maxTokens
            }
            if let includeReasoning = conv.includeReasoning {
                vm.includeReasoning = includeReasoning
            }
        }
        vm.onTurnEnd = { [weak self] in self?.handleTurnEnd(for: conversationID) }
        chatViewModelCache[conversationID] = vm
        return vm
    }

    // MARK: - Private

    var openAIProvider: OpenAICompatibleProvider
    let keychain = KeychainStore()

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

        if let first = store.conversations.first {
            currentConversationID = first.id
        } else {
            let conv = store.createConversation(selectedModel: "")
            currentConversationID = conv.id

            // UI-test seeding: three deterministically-titled conversations so
            // sidebar row selection can be asserted end-to-end.
            if CommandLine.arguments.contains("--seed-sidebar-demo") {
                store.delete(conv)
                let alpha = store.createConversation(selectedModel: "")
                store.setTitle("Alpha Conversation", for: alpha)
                alpha.updatedAt = Date().addingTimeInterval(-3 * 3600)
                let beta = store.createConversation(selectedModel: "")
                store.setTitle("Beta Conversation", for: beta)
                beta.updatedAt = Date().addingTimeInterval(-2 * 3600)
                let gamma = store.createConversation(selectedModel: "")
                store.setTitle("Gamma Conversation", for: gamma)
                gamma.updatedAt = Date().addingTimeInterval(-1 * 3600)
                store.resort(store.sortOrder)
                currentConversationID = gamma.id
            }
        }

        if let uiTestSelectedModel = Self.loadUITestSelectedModel() {
            chatViewModel.selectedModel = uiTestSelectedModel
            currentConversation?.selectedModel = uiTestSelectedModel
        }

        applyUITestWorkspaceOverridesIfNeeded()

        loadConversationSortOrder()
        loadContextWindowResolver()
        loadProviderProfiles(
            legacyConfig: cfg,
            legacyAnthropicKey: keychain.retrieve(for: .anthropicAPIKey) ?? "",
            legacyGeminiKey: keychain.retrieve(for: .geminiAPIKey) ?? ""
        )
        if !isTesting {
            Task { await refreshCloudModelCatalogsAndAutoCorrect() }
        }

        // Load keychain-backed keys after init properties are set.
        if !isTesting {
            anthropicAPIKey = keychain.retrieve(for: .anthropicAPIKey) ?? ""
            geminiAPIKey = keychain.retrieve(for: .geminiAPIKey) ?? ""
        }
    }

    static let conversationSortDefaultsKey = "llmchat_conversation_sort"

    /// Live cloud model catalogs and provider reachability.
    var modelCatalogState = ModelCatalogState()

    /// Named provider profiles (unlimited); one is active for new requests.
    var providerProfiles: [ProviderProfile] = [] {
        didSet {
            guard providerProfiles != oldValue else { return }
            ProviderProfileStore.save(providerProfiles)
        }
    }

    var activeProviderProfileID: UUID? {
        didSet {
            guard activeProviderProfileID != oldValue else { return }
            if let activeProviderProfileID {
                ProviderProfileStore.saveActiveID(activeProviderProfileID)
            } else {
                ProviderProfileStore.clearActiveID()
            }
        }
    }

    /// Mutating tool calls awaiting user approval, keyed by conversation so a
    /// background turn can never replace the visible conversation's prompt.
    var pendingToolApprovals: [UUID: [PendingToolApproval]] = [:]

    var pendingToolApproval: PendingToolApproval? {
        guard let currentConversationID else { return nil }
        return pendingToolApprovals[currentConversationID]?.first
    }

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
        guard conversation.id != currentConversationID else { return }
        let previousID = currentConversationID
        AppState.appLogger
            .debug(
                "LOAD conv id=\(conversation.id.uuidString.prefix(6), privacy: .public) title[\(conversation.title, privacy: .public)] (prev \(previousID?.uuidString.prefix(6) ?? "nil", privacy: .public))"
            )
        // Switching only repoints `currentConversationID`: each conversation's
        // cached view model keeps its own transcript, so an in-flight turn
        // keeps streaming in the background.
        currentConversationID = conversation.id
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
    /// Saving bumps `updatedAt` (which re-sorts the sidebar), so identical
    /// parameters are skipped — this also absorbs the spurious `onChange`
    /// fires when the view model instance changes during a conversation
    /// switch.
    func persistChatParameters() {
        guard let conv = currentConversation else { return }
        let parameters = ChatParameters(
            systemPrompt: chatViewModel.systemPrompt,
            temperature: chatViewModel.temperature,
            maxTokens: chatViewModel.maxTokens,
            includeReasoning: chatViewModel.includeReasoning
        )
        if
            conv.systemPrompt == parameters.systemPrompt,
            conv.temperature == parameters.temperature,
            conv.maxTokens == parameters.maxTokens,
            conv.includeReasoning == parameters.includeReasoning
        {
            return
        }
        conversationStore.setChatParameters(parameters, for: conv)
    }

    /// Called when any conversation's turn finishes (completed, errored, or
    /// stopped): persists that conversation's transcript and, for background
    /// conversations, evicts the now-finished view model from the cache.
    func handleTurnEnd(for conversationID: UUID) {
        guard
            let vm = chatViewModelCache[conversationID],
            let conv = conversationStore.conversations.first(where: { $0.id == conversationID }) else { return }

        saveTranscript(from: vm, to: conv)
        if conversationID != currentConversationID {
            chatViewModelCache[conversationID] = nil
        }
    }

    private func saveTranscript(from vm: ChatViewModel, to conv: ConversationRecord) {
        conv.selectedModel = vm.selectedModel
        conversationStore.syncMessages(
            vm.messages,
            tokenCount: vm.tokenCount,
            to: conv,
            usageByMessageID: vm.usageByMessageID
        )
        if conv.title == "New Conversation" {
            conversationStore.autoTitle(for: conv, from: vm.messages)
        }
    }

    func saveCurrentConversation() {
        guard
            let id = currentConversationID,
            let conv = conversationStore.conversations.first(where: { $0.id == id }) else { return }

        // Saving bumps `updatedAt` (which re-sorts the sidebar), so skip
        // no-op saves of empty conversations that carry nothing new.
        let vm = chatViewModel
        let hasContent = !vm.messages.isEmpty || !conv.messages.isEmpty
        guard hasContent || conv.selectedModel != vm.selectedModel else { return }

        saveTranscript(from: vm, to: conv)
    }

    func deleteConversation(_ conversation: ConversationRecord) {
        // Evict the conversation's view model first so a background turn is
        // stopped and can never write into a deleted record.
        let replacementModel = chatViewModelCache[conversation.id]?.selectedModel ?? ""
        if let vm = chatViewModelCache.removeValue(forKey: conversation.id) {
            vm.onTurnEnd = nil
            if vm.isStreaming {
                vm.stop()
            }
        }

        conversationStore.delete(conversation)

        if conversation.id == currentConversationID {
            if let replacement = conversationStore.conversations.first {
                loadConversation(replacement)
            } else {
                let conv = conversationStore.createConversation(selectedModel: replacementModel)
                currentConversationID = conv.id
            }
        }
    }

    func uniqueServerIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }

    private func makeWorkspaceToolCatalogs() -> [any ToolCatalog] {
        guard
            currentConversationWorkspaceToolsEnabled, let projectRootPath = currentConversationProjectRootPath,
            !projectRootPath.isEmpty else
        {
            return []
        }

        var catalogs: [any ToolCatalog] = [WorkspaceToolCatalog(projectRootPath: projectRootPath)]
        if currentConversationWorkspaceMutatingToolsEnabled {
            catalogs.append(WorkspaceMutatingToolCatalog(projectRootPath: projectRootPath))
        }
        return catalogs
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

    private static var isUITesting: Bool {
        CommandLine.arguments.contains("--uitesting")
    }

    private static func resetUITestPersistentState() {
        UserDefaults.standard.removeObject(forKey: configKey)
        UserDefaults.standard.removeObject(forKey: configuredMCPServersKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.profilesKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.activeProfileKey)
        UserDefaults.standard.removeObject(forKey: ProviderProfileStore.migratedKey)

        let keychain = KeychainStore()
        keychain.delete(for: .anthropicAPIKey)
        keychain.delete(for: .geminiAPIKey)
    }
}
