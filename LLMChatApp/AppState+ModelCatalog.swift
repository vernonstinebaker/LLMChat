import Foundation
import LLMChatKit
import SwiftUI

// MARK: - Provider Catalog Status

enum ProviderCatalogStatus: Equatable, Sendable {
    case idle
    case loading
    case loaded([ModelInfo])
    case failed(String)
}

// MARK: - Model Catalog State

/// Live model catalogs and provider reachability, keyed by provider profile.
@MainActor
@Observable
final class ModelCatalogState {
    var statuses: [UUID: ProviderCatalogStatus] = [:]

    func status(for providerID: UUID) -> ProviderCatalogStatus {
        statuses[providerID] ?? .idle
    }

    var catalogs: [UUID: [ModelInfo]] {
        get {
            var result: [UUID: [ModelInfo]] = [:]
            for (id, status) in statuses {
                if case let .loaded(models) = status {
                    result[id] = models
                }
            }
            return result
        }
        set {
            for (id, models) in newValue {
                statuses[id] = .loaded(models)
            }
            for (id, status) in statuses where newValue[id] == nil {
                if case .loaded = status {
                    statuses[id] = nil
                }
            }
        }
    }

    var health: [UUID: Bool] {
        get {
            var result: [UUID: Bool] = [:]
            for (id, status) in statuses {
                switch status {
                case .loaded:
                    result[id] = true
                case .failed:
                    result[id] = false
                case .idle, .loading:
                    break
                }
            }
            return result
        }
        set {
            for (id, isHealthy) in newValue {
                if isHealthy {
                    if case .loaded = statuses[id] { continue }
                    statuses[id] = .loaded([])
                } else {
                    if case .failed = statuses[id] { continue }
                    statuses[id] = .failed("Unavailable")
                }
            }
            for (id, status) in statuses where newValue[id] == nil {
                switch status {
                case .loaded, .failed:
                    statuses[id] = nil
                case .idle, .loading:
                    break
                }
            }
        }
    }
}

// MARK: - AppState Catalog Refresh & Auto-Correct

extension AppState {
    private static let fallbackServerURL = URL(string: "http://127.0.0.1:5801")!

    var providerHealthForActiveProfile: Bool? {
        guard let profile = activeProviderProfile else { return nil }
        return modelCatalogState.health[profile.id]
    }

    static func resolveServerURL(_ raw: String) -> URL {
        URL(string: raw) ?? fallbackServerURL
    }

    func loadModels() async {
        isLoadingModels = true
        modelsError = nil
        defer { isLoadingModels = false }

        await refreshCloudModelCatalogsAndAutoCorrect()
        chatViewModel.loadModels(from: availableModels)
    }

    /// Fetch live model lists for every enabled provider profile, record
    /// reachability, and repair a stale selected model.
    func refreshCloudModelCatalogsAndAutoCorrect() async {
        for profile in providerProfiles where profile.isEnabled {
            _ = try? await fetchModels(for: profile)
        }
        refreshAvailableModels()
        autoCorrectSelectedModel()
    }

    /// Aggregates models across enabled provider profiles (deduplicated by id,
    /// first profile wins).
    func refreshAvailableModels() {
        var seen = Set<String>()
        var models: [ModelInfo] = []
        for profile in providerProfiles where profile.isEnabled {
            for model in modelCatalogState.catalogs[profile.id] ?? [] where !seen.contains(model.id) {
                seen.insert(model.id)
                models.append(model)
            }
        }
        if !models.isEmpty {
            availableModels = models
        }
    }

    func fetchModels(for profile: ProviderProfile) async throws -> [ModelInfo] {
        modelCatalogState.statuses[profile.id] = .loading
        let url = Self.resolveServerURL(profile.resolvedBaseURL)
        // OpenAI-compatible servers vary: some serve /models at the root,
        // others under /v1. Try the configured base first, then /v1.
        var candidates = [url]
        if profile.type == .openAICompatible, !url.path.hasSuffix("/v1") {
            candidates.append(url.appendingPathComponent("v1"))
        }

        var lastError: Error = ProviderError.invalidURL
        for candidate in candidates {
            do {
                let models = try await fetchModels(profile: profile, baseURL: candidate)
                modelCatalogState.statuses[profile.id] = .loaded(models)
                return models
            } catch {
                lastError = error
            }
        }
        modelCatalogState.statuses[profile.id] = .failed(lastError.localizedDescription)
        throw lastError
    }

    private func fetchModels(profile: ProviderProfile, baseURL: URL) async throws -> [ModelInfo] {
        let apiKey = providerAPIKey(for: profile)
        switch profile.type {
        case .openAICompatible:
            return try await OpenAICompatibleProvider(
                baseURL: baseURL,
                authToken: apiKey.isEmpty ? nil : apiKey
            ).fetchModels()
        case .anthropic:
            return try await AnthropicProvider(apiKey: apiKey, baseURL: baseURL).fetchModels()
        case .gemini:
            return try await GeminiProvider(apiKey: apiKey, baseURL: baseURL).fetchModels()
        }
    }

    func makeProvider(for profile: ProviderProfile?) -> any ChatProvider {
        guard let profile else { return openAIProvider }
        let url = Self.resolveServerURL(profile.resolvedBaseURL)
        let apiKey = providerAPIKey(for: profile)
        let configuration = profile.sessionConfiguration
        switch profile.type {
        case .openAICompatible:
            return OpenAICompatibleProvider(
                baseURL: url,
                authToken: apiKey.isEmpty ? nil : apiKey,
                sessionConfiguration: configuration
            )
        case .anthropic:
            return AnthropicProvider(apiKey: apiKey, baseURL: url, sessionConfiguration: configuration)
        case .gemini:
            return GeminiProvider(apiKey: apiKey, baseURL: url, sessionConfiguration: configuration)
        }
    }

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

    /// Resolve the provider for the current request: conversation's recorded
    /// profile, else profile whose catalog contains the selected model, else active.
    func providerProfileForCurrentModel() -> ProviderProfile? {
        if
            let id = currentConversation?.providerProfileID,
            let profile = providerProfiles.first(where: { $0.id == id && $0.isEnabled })
        {
            return profile
        }
        let model = chatViewModel.selectedModel
        if !model.isEmpty {
            let match = providerProfiles.first {
                $0.isEnabled && modelCatalogState.catalogs[$0.id]?.contains { $0.id == model } == true
            }
            if let match { return match }
        }
        return activeProviderProfile
    }

    static func makeOpenAIProvider(from config: ServerConnectionConfig) -> OpenAICompatibleProvider {
        OpenAICompatibleProvider(baseURL: config.baseURL ?? fallbackServerURL, authToken: config.authToken)
    }

    /// Wraps `base` so oversized requests fold old turns into an LLM summary.
    func makeCompactingRuntime(
        base: any ChatRuntime,
        provider: any ChatProvider,
        model: String
    ) -> any ChatRuntime {
        let window = windowTokens(for: model)
        return CompactingChatRuntime(
            base: base,
            summarizer: { [self] source in
                try await summarizeTranscript(source, provider: provider, model: model)
            },
            settingsProvider: {
                CompactionSettings(
                    enabled: UserDefaults.standard.bool(forKey: "llmchat_compaction_enabled"),
                    threshold: {
                        let value = UserDefaults.standard.double(forKey: "llmchat_compaction_threshold")
                        return value > 0 ? value : 0.8
                    }(),
                    tokenBudget: CompactionBudget.tokenBudget(window: window)
                )
            }
        )
    }

    private func summarizeTranscript(
        _ source: [ChatMessage],
        provider: any ChatProvider,
        model: String
    ) async throws -> String {
        let request = ChatCompletionRequest(
            model: model,
            messages: [
                ChatMessage(
                    role: "system",
                    content: "You compress conversation segments into concise briefings. "
                        + "Preserve goals, key facts, decisions, and unresolved questions."
                ),
                ChatMessage(role: "user", content: CompactionPlanner.summaryRequestText(for: source))
            ],
            maxTokens: 1024
        )
        var text = ""
        for try await chunk in provider.stream(request) {
            if let delta = chunk.deltaContent {
                text += delta
            }
        }
        guard !text.isEmpty else {
            throw CompactionSkipError.emptySummary
        }
        return text
    }

    /// If the current conversation's model is no longer available, silently
    /// repair it to a favorite or the first available model.
    func autoCorrectSelectedModel() {
        let profile = providerProfileForCurrentModel()
        let profileModels = profile.flatMap { modelCatalogState.catalogs[$0.id] }
        let available = (profileModels ?? availableModels).map(\.id)
        guard !available.isEmpty else { return }
        let favorites = modelPreferences.favoriteModelIDs.sorted()
        guard
            let replacement = ModelAutoCorrector.correct(
                selected: chatViewModel.selectedModel,
                available: available,
                favorites: favorites
            ) else { return }
        chatViewModel.selectedModel = replacement
        currentConversation?.selectedModel = replacement
        if let profile {
            currentConversation?.providerProfileID = profile.id
        }
    }
}
