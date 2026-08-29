import Foundation
import LLMChatKit
import SwiftUI

// MARK: - Model Catalog State

/// Live model catalogs and provider reachability for the cloud providers.
@MainActor
@Observable
final class ModelCatalogState {
    var catalogs: [ProviderType: [ModelInfo]] = [:]
    var health: [ProviderType: Bool] = [:]
}

// MARK: - AppState Catalog Refresh & Auto-Correct

extension AppState {
    /// Fetch live model lists for the cloud providers (when keys exist),
    /// record reachability, and repair a stale selected model.
    func refreshCloudModelCatalogsAndAutoCorrect() async {
        await refreshCatalog(for: .anthropic)
        await refreshCatalog(for: .gemini)
        autoCorrectSelectedModel()
    }

    private func refreshCatalog(for provider: ProviderType) async {
        do {
            switch provider {
            case .anthropic:
                guard !anthropicAPIKey.isEmpty else { return }
                let client = AnthropicProvider(apiKey: anthropicAPIKey)
                let models = try await client.fetchModels()
                guard !models.isEmpty else { return }
                modelCatalogState.catalogs[provider] = models
                modelCatalogState.health[provider] = true
            case .gemini:
                guard !geminiAPIKey.isEmpty else { return }
                let client = GeminiProvider(apiKey: geminiAPIKey)
                let models = try await client.fetchModels()
                guard !models.isEmpty else { return }
                modelCatalogState.catalogs[provider] = models
                modelCatalogState.health[provider] = true
            case .openAICompatible:
                return
            }
        } catch {
            modelCatalogState.health[provider] = false
        }
    }

    /// Wraps `base` so oversized requests fold old turns into an LLM summary.
    func makeCompactingRuntime(base: some ChatRuntime) -> some ChatRuntime {
        let provider = makeBaseProvider()
        let model = chatViewModel.selectedModel
        let window = windowTokens(for: model)
        return CompactingChatRuntime(
            base: base,
            summarizer: { [self] source in
                try await summarizeTranscript(
                    source,
                    provider: provider,
                    model: model
                )
            },
            settingsProvider: {
                CompactionSettings(
                    enabled: UserDefaults.standard.bool(forKey: "llmchat_compaction_enabled"),
                    threshold: {
                        let value = UserDefaults.standard.double(forKey: "llmchat_compaction_threshold")
                        return value > 0 ? value : 0.8
                    }(),
                    tokenBudget: window ?? 128_000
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
        guard config.providerType != .openAICompatible else { return }
        let available = availableModels.map(\.id)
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
    }
}
