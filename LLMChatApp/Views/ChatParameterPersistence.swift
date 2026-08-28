import LLMChatKit
import SwiftUI

// MARK: - Chat Parameter Persistence

extension View {
    /// Persists chat parameter edits onto the current conversation so they
    /// survive relaunch and follow the conversation across devices of one store.
    func persistsChatParameters(_ appState: AppState, _ viewModel: ChatViewModel) -> some View {
        onChange(of: viewModel.systemPrompt) { _, _ in appState.persistChatParameters() }
            .onChange(of: viewModel.temperature) { _, _ in appState.persistChatParameters() }
            .onChange(of: viewModel.maxTokens) { _, _ in appState.persistChatParameters() }
            .onChange(of: viewModel.includeReasoning) { _, _ in appState.persistChatParameters() }
    }
}
