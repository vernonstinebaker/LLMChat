import Foundation
import LLMChatKit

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

    // MARK: - Init

    init() {
        let cfg = AppState.loadConfig()
        config = cfg
        provider = AppState.makeProvider(from: cfg)
    }

    // MARK: - Provider Factory

    func rebuildProvider() {
        provider = AppState.makeProvider(from: config)
    }

    private static func makeProvider(from config: ServerConnectionConfig) -> OpenAICompatibleProvider {
        let url = config.baseURL ?? URL(string: "http://127.0.0.1:5801")!
        return OpenAICompatibleProvider(baseURL: url, authToken: config.authToken)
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
