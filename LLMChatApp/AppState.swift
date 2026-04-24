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
            if config != oldValue { saveConfig() }
        }
    }

    // MARK: - Runtime State

    var availableModels: [ModelInfo] = []
    var isLoadingModels: Bool = false
    var modelsError: String?

    // MARK: - Model Preferences

    let modelPreferences = ModelPreferences()

    // MARK: - Keychain-backed API Keys

    var anthropicAPIKey: String = "" {
        didSet { keychain.store(anthropicAPIKey, for: .anthropicAPIKey) }
    }

    var geminiAPIKey: String = "" {
        didSet { keychain.store(geminiAPIKey, for: .geminiAPIKey) }
    }

    // MARK: - Active Provider

    var activeProvider: any ChatProvider {
        let baseProvider: any ChatProvider = switch config.providerType {
        case .openAICompatible:
            openAIProvider
        case .anthropic:
            AnthropicProvider(apiKey: anthropicAPIKey)
        case .gemini:
            GeminiProvider(apiKey: geminiAPIKey)
        }
        let clients = currentConversationMCPServers.compactMap { $0.makeClient() }
        guard !clients.isEmpty else { return baseProvider }
        return MCPClientProvider(base: baseProvider, clients: clients)
    }

    // MARK: - MCP Server Management

    var currentConversationMCPServers: [MCPServerConfig] {
        guard
            let id = currentConversationID,
            let conv = conversationStore.conversations.first(where: { $0.id == id }) else { return [] }
        let data = Data(conv.mcpServersJSON.utf8)
        return (try? JSONDecoder().decode([MCPServerConfig].self, from: data)) ?? []
    }

    func updateMCPServers(_ servers: [MCPServerConfig]) {
        guard
            let id = currentConversationID,
            let conv = conversationStore.conversations.first(where: { $0.id == id }),
            let data = try? JSONEncoder().encode(servers),
            let json = String(data: data, encoding: .utf8) else { return }
        conv.mcpServersJSON = json
    }

    // MARK: - Persistence

    private var modelContainer: ModelContainer
    let conversationStore: ConversationStore
    let chatViewModel: ChatViewModel

    private(set) var currentConversationID: UUID?

    // MARK: - Private

    private var openAIProvider: OpenAICompatibleProvider
    private let keychain = KeychainStore()

    // MARK: - Init

    init() {
        let cfg = AppState.loadConfig()
        config = cfg
        openAIProvider = AppState.makeOpenAIProvider(from: cfg)

        let isUITesting = CommandLine.arguments.contains("--uitesting")
        let container = AppState.makeModelContainer(inMemory: isUITesting)
        modelContainer = container

        let store = ConversationStore(modelContext: container.mainContext)
        conversationStore = store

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
        } else {
            let conv = store.createConversation(selectedModel: "")
            currentConversationID = conv.id
        }

        // Load keychain-backed keys after init properties are set.
        anthropicAPIKey = keychain.retrieve(for: .anthropicAPIKey) ?? ""
        geminiAPIKey = keychain.retrieve(for: .geminiAPIKey) ?? ""
    }

    // MARK: - Conversation Management

    func newConversation() {
        chatViewModel.clearConversation()
        let conv = conversationStore.createConversation(selectedModel: chatViewModel.selectedModel)
        currentConversationID = conv.id
    }

    func loadConversation(_ conversation: ConversationRecord) {
        currentConversationID = conversation.id
        let msgs = conversation.messages
            .sorted { $0.order < $1.order }
            .map(\.asChatMessage)
        chatViewModel.loadMessages(
            msgs,
            selectedModel: conversation.selectedModel.isEmpty ? nil : conversation.selectedModel
        )
    }

    func saveCurrentConversation() {
        guard
            let id = currentConversationID,
            let conv = conversationStore.conversations.first(where: { $0.id == id }) else { return }

        conversationStore.syncMessages(
            chatViewModel.messages,
            tokenCount: chatViewModel.tokenCount,
            to: conv
        )
        if conv.title == "New Conversation" {
            conversationStore.autoTitle(for: conv, from: chatViewModel.messages)
        }
    }

    func deleteConversation(_ conversation: ConversationRecord) {
        if conversation.id == currentConversationID {
            newConversation()
        }
        conversationStore.delete(conversation)
    }

    func renameConversation(_ conversation: ConversationRecord, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        conversationStore.setTitle(trimmed, for: conversation)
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

    private static func makeOpenAIProvider(from config: ServerConnectionConfig) -> OpenAICompatibleProvider {
        let url = config.baseURL ?? URL(string: "http://127.0.0.1:5801")! // swiftlint:disable:this force_unwrapping
        return OpenAICompatibleProvider(baseURL: url, authToken: config.authToken)
    }

    // MARK: - Model Container Factory

    private static func makeModelContainer(inMemory: Bool) -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(
                for: ConversationRecord.self, MessageRecord.self,
                configurations: configuration
            )
        } catch {
            fatalError("Failed to create SwiftData ModelContainer: \(error)")
        }
    }

    // MARK: - Config Persistence

    private static let configKey = "llmchat_connection_config"

    private func saveConfig() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: Self.configKey)
        }
    }

    static func loadConfig() -> ServerConnectionConfig {
        if
            let data = UserDefaults.standard.data(forKey: configKey),
            let cfg = try? JSONDecoder().decode(ServerConnectionConfig.self, from: data)
        {
            return cfg
        }
        return ServerConnectionConfig()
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

// MARK: - Model List Response (local decode type)

private struct ModelListResponse: Decodable {
    let data: [ModelInfo]
}
