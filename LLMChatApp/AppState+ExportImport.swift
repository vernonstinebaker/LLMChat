import Foundation
import LLMChatKit

// MARK: - AppState Export / Import

extension AppState {
    func markdownExport(for conversation: ConversationRecord) -> String {
        let messages = conversation.messages
            .sorted { $0.order < $1.order }
            .map(\.asChatMessage)
        return ConversationMarkdownExporter.export(
            title: conversation.title,
            model: conversation.selectedModel.isEmpty ? "unknown" : conversation.selectedModel,
            date: conversation.updatedAt,
            messages: messages
        )
    }

    func archive(for conversation: ConversationRecord) -> ConversationArchive {
        let messages = conversation.messages
            .sorted { $0.order < $1.order }
            .map(\.asChatMessage)
        return ConversationArchive(
            title: conversation.title,
            selectedModel: conversation.selectedModel,
            systemPrompt: conversation.systemPrompt,
            temperature: conversation.temperature,
            maxTokens: conversation.maxTokens,
            includeReasoning: conversation.includeReasoning,
            messages: messages
        )
    }

    @discardableResult
    func importConversationArchive(from url: URL) throws -> ConversationRecord {
        let data = try Data(contentsOf: url)
        let archive = try ConversationArchive.decoded(from: data)
        return conversationStore.importArchive(archive)
    }
}
