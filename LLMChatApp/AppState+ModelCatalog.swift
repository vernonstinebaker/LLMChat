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
