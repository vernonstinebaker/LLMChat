import Foundation
import LLMChatKit

// MARK: - AppState Context Window

extension AppState {
    static let contextWindowResolverDefaultsKey = "llmchat_context_window_resolver"

    func loadContextWindowResolver() {
        guard
            let data = UserDefaults.standard.data(forKey: Self.contextWindowResolverDefaultsKey),
            let resolver = try? JSONDecoder().decode(ContextWindowResolver.self, from: data) else { return }
        contextWindowResolver = resolver
    }

    /// Records a server-reported context window when an error message carries
    /// one, so the badge self-corrects for models with unusual limits.
    func learnContextWindow(fromError message: String, model: String) {
        guard let window = ContextWindowResolver.parseContextWindow(fromError: message) else { return }
        contextWindowResolver.learn(model: model, window: window)
    }

    func windowTokens(for model: String) -> Int? {
        contextWindowResolver.window(forModel: model)
    }
}
