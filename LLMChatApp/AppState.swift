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
    static let conversationSortDefaultsKey = "llmchat_conversation_sort"

    /// The vault's `.userPresence` guard requires authentication UI on reads,
    /// which test processes cannot provide; skip keychain access entirely there.
    static var isTestEnvironment: Bool {
        CommandLine.arguments.contains("--uitesting")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    var config: ServerConnectionConfig {
        didSet { if config != oldValue { saveConfig() } }
    }

    var availableModels: [ModelInfo] = []
    var isLoadingModels = false
    var modelsError: String?
    var configuredMCPServers: [MCPServerConfig] = [] {
        didSet { if configuredMCPServers != oldValue { saveConfiguredMCPServers() } }
    }

    let modelPreferences = ModelPreferences()

    var anthropicAPIKey = "" {
        didSet {
            guard !Self.isTestEnvironment else { return }
            keychain.store(anthropicAPIKey, for: .anthropicAPIKey)
        }
    }

    var geminiAPIKey = "" {
        didSet {
            guard !Self.isTestEnvironment else { return }
            keychain.store(geminiAPIKey, for: .geminiAPIKey)
        }
    }

    private var modelContainer: ModelContainer
    let conversationStore: ConversationStore
    let promptTemplateStore: PromptTemplateStore

    /// Per-conversation view models (PiChat pattern): each conversation owns a
    /// cached `ChatViewModel`, so an in-flight turn keeps streaming in the
    /// background while another conversation is on screen.
    var chatViewModelCache: [UUID: ChatViewModel] = [:]
    var currentConversationID: UUID?

    var openAIProvider: OpenAICompatibleProvider
    let keychain = KeychainStore()
    var modelCatalogState = ModelCatalogState()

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

    var chatViewModel: ChatViewModel {
        guard let id = currentConversationID else { return ChatViewModel() }
        return chatViewModel(for: id)
    }

    init() {
        if Self.isUITesting { Self.resetUITestPersistentState() }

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
            seedSidebarDemoConversationsIfNeeded(in: store, replacing: conv)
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
            anthropicAPIKey = keychain.retrieve(for: .anthropicAPIKey) ?? ""
            geminiAPIKey = keychain.retrieve(for: .geminiAPIKey) ?? ""
        }
    }

    func chatViewModel(for conversationID: UUID) -> ChatViewModel {
        chatViewModelCache[conversationID] ?? restoreViewModel(for: conversationID)
    }

    func makeChatRuntime(baseOverride: (any ChatRuntime)? = nil) -> any ChatRuntime {
        let baseProvider = makeBaseProvider()
        let mcpClients = currentConversationMCPServers.compactMap { $0.makeClient() }
        let runtime = baseOverride ?? makeToolRuntime(
            baseProvider: baseProvider,
            mode: resolveToolMode(mcpClients: mcpClients)
        )
        let contextualRuntime = wrapProjectContextIfAttached(runtime)
        // A base override is a test seam: preserve project context but do not
        // add compaction, so tests can inspect the supplied runtime directly.
        guard baseOverride == nil else { return contextualRuntime }
        return makeCompactingRuntime(
            base: contextualRuntime,
            provider: baseProvider,
            model: chatViewModel.selectedModel
        )
    }
}

// MARK: - Runtime Tool Resolution

private enum ToolMode {
    case none
    case mcpOnly([MCPClient])
    case workspace(catalogs: [any ToolCatalog], executor: WorkspaceToolExecutor, mcpClients: [MCPClient])
}

extension AppState {
    private func resolveToolMode(mcpClients: [MCPClient]) -> ToolMode {
        let workspaceCatalogs = makeWorkspaceToolCatalogs()
        if !workspaceCatalogs.isEmpty {
            return .workspace(
                catalogs: workspaceCatalogs,
                executor: WorkspaceToolExecutor(projectRootPath: currentConversationProjectRootPath ?? ""),
                mcpClients: mcpClients
            )
        }
        return mcpClients.isEmpty ? .none : .mcpOnly(mcpClients)
    }

    private func makeToolRuntime(baseProvider: any ChatProvider, mode: ToolMode) -> any ChatRuntime {
        switch mode {
        case .none:
            return ProviderChatRuntime(provider: baseProvider)
        case let .mcpOnly(clients):
            return AgentRuntime(
                base: baseProvider,
                toolCatalog: MCPToolCatalog(clients: clients),
                toolExecutor: MCPToolExecutor(clients: clients)
            )
        case let .workspace(catalogs, executor, clients):
            let mcpCatalog = clients.isEmpty ? nil : MCPToolCatalog(clients: clients)
            let compositeCatalog = CompositeToolCatalog(catalogs: catalogs + (mcpCatalog.map { [$0] } ?? []))
            let workspaceToolNames = catalogs.flatMap {
                $0 is WorkspaceMutatingToolCatalog
                    ? WorkspaceMutatingToolCatalog.toolNames
                    : WorkspaceToolCatalog.toolNames
            }
            var routes = [CompositeToolExecutor.Route(
                toolNames: workspaceToolNames,
                executor: makeWorkspaceExecutor(executor, conversationID: currentConversationID)
            )]
            if !clients.isEmpty {
                routes.append(CompositeToolExecutor.Route(executor: MCPToolExecutor(clients: clients)))
            }
            return AgentRuntime(
                base: baseProvider,
                toolCatalog: compositeCatalog,
                toolExecutor: CompositeToolExecutor(routes: routes)
            )
        }
    }

    private func makeWorkspaceExecutor(
        _ workspaceExecutor: WorkspaceToolExecutor,
        conversationID: UUID?
    ) -> any ToolExecutor {
        guard !mutatingApprovalGrantedForCurrentConversation else { return workspaceExecutor }
        return ApprovingToolExecutor(
            wrapping: workspaceExecutor,
            mutatingToolNames: Self.mutatingToolNames
        ) { [weak self] call in
            guard let conversationID else { return false }
            return await self?.requestToolApproval(call, for: conversationID) ?? false
        }
    }

    private func makeWorkspaceToolCatalogs() -> [any ToolCatalog] {
        guard
            currentConversationWorkspaceToolsEnabled,
            let projectRootPath = currentConversationProjectRootPath,
            !projectRootPath.isEmpty else { return [] }
        var catalogs: [any ToolCatalog] = [WorkspaceToolCatalog(projectRootPath: projectRootPath)]
        if currentConversationWorkspaceMutatingToolsEnabled {
            catalogs.append(WorkspaceMutatingToolCatalog(projectRootPath: projectRootPath))
        }
        return catalogs
    }

    private func wrapProjectContextIfAttached(_ runtime: any ChatRuntime) -> any ChatRuntime {
        guard let projectRootPath = currentConversation?.projectRootPath, !projectRootPath.isEmpty else {
            return runtime
        }
        return ProjectContextChatRuntime(
            base: runtime,
            projectRootPath: projectRootPath,
            baseSystemPrompt: chatViewModel.systemPrompt
        )
    }

    private func restoreViewModel(for conversationID: UUID) -> ChatViewModel {
        let vm = ChatViewModel()
        if let conv = conversationStore.conversations.first(where: { $0.id == conversationID }) {
            let msgs = conv.messages.sorted { $0.order < $1.order }.map(\.asChatMessage)
            AppState.appLogger.debug(
                "RESTORE conv id=\(conversationID.uuidString.prefix(6), privacy: .public) title[\(conv.title, privacy: .public)] messages=\(msgs.count, privacy: .public)"
            )
            vm.loadMessages(msgs, selectedModel: conv.selectedModel.isEmpty ? nil : conv.selectedModel)
            if let systemPrompt = conv.systemPrompt { vm.systemPrompt = systemPrompt }
            if let temperature = conv.temperature { vm.temperature = temperature }
            if let maxTokens = conv.maxTokens { vm.maxTokens = maxTokens }
            if let includeReasoning = conv.includeReasoning { vm.includeReasoning = includeReasoning }
        }
        vm.onTurnEnd = { [weak self] in self?.handleTurnEnd(for: conversationID) }
        chatViewModelCache[conversationID] = vm
        return vm
    }
}
