import Foundation
import LLMChatKit
import SwiftUI

// MARK: - Model Catalog State

/// Live model catalogs and provider reachability, keyed by provider profile.
@MainActor
@Observable
final class ModelCatalogState {
    var catalogs: [UUID: [ModelInfo]] = [:]
    var health: [UUID: Bool] = [:]
}

// MARK: - AppState Catalog Refresh & Auto-Correct

extension AppState {
    /// Fetch live model lists for every enabled provider profile, record
    /// reachability, and repair a stale selected model.
    func refreshCloudModelCatalogsAndAutoCorrect() async {
        for profile in providerProfiles where profile.isEnabled {
            await refreshCatalog(for: profile)
        }
        refreshAvailableModels()
        autoCorrectSelectedModel()
    }

    private func refreshCatalog(for profile: ProviderProfile) async {
        do {
            let models = try await fetchModels(for: profile)
            guard !models.isEmpty else { return }
            modelCatalogState.catalogs[profile.id] = models
            modelCatalogState.health[profile.id] = true
        } catch {
            modelCatalogState.health[profile.id] = false
        }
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
        let url = URL(string: profile.resolvedBaseURL) ??
            URL(string: "http://127.0.0.1:5801")! // swiftlint:disable:this force_unwrapping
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
                modelCatalogState.catalogs[profile.id] = models
                modelCatalogState.health[profile.id] = true
                return models
            } catch {
                lastError = error
            }
        }
        modelCatalogState.health[profile.id] = false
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
