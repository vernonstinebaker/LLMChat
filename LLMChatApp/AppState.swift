import Foundation
import LLMChatKit
import SwiftData

// MARK: - Server Connection Config

struct ServerConnectionConfig: Codable, Equatable {
    var serverURL: String
    var authToken: String?

    var baseURL: URL? {
        var urlString = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !urlString.hasPrefix("http://"), !urlString.hasPrefix("https://") {
            urlString = "http://\(urlString)"
        }
        return URL(string: urlString)
    }

    static let defaultServerURL = "http://127.0.0.1:5801"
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

    // MARK: - Provider

    private(set) var provider: OpenAICompatibleProvider

    // MARK: - Persistence

    private var modelContainer: ModelContainer
    let conversationStore: ConversationStore
    let chatViewModel: ChatViewModel
    private(set) var currentConversationID: UUID?

    // MARK: - Init

    init() {
        let cfg = AppState.loadConfig()
        config = cfg
        provider = AppState.makeProvider(from: cfg)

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

    // MARK: - Provider Factory

    func rebuildProvider() {
        provider = AppState.makeProvider(from: config)
    }

    private static func makeProvider(from config: ServerConnectionConfig) -> OpenAICompatibleProvider {
        let url = config.baseURL ?? URL(string: "http://127.0.0.1:5801")!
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
        return ServerConnectionConfig(serverURL: defaultServerURL)
    }

    private static var defaultServerURL: String {
        ServerConnectionConfig.defaultServerURL
    }

    // MARK: - Model Loading

    func loadModels() async {
        isLoadingModels = true
        modelsError = nil
        defer { isLoadingModels = false }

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
