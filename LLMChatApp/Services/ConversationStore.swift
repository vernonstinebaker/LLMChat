import Foundation
import LLMChatKit
import SwiftData

/// Manages the SwiftData persistence layer for chat conversations.
///
/// All mutation methods call `save()` and `fetchConversations()` to keep the
/// in-memory `conversations` array in sync with the persistent store.
@MainActor
@Observable
final class ConversationStore {
    // MARK: - State

    private(set) var conversations: [ConversationRecord] = []

    // MARK: - Private

    private let modelContext: ModelContext

    // MARK: - Init

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
        fetchConversations()
    }

    // MARK: - Create

    @discardableResult
    func createConversation(selectedModel: String) -> ConversationRecord {
        let conv = ConversationRecord(title: "New Conversation", selectedModel: selectedModel)
        modelContext.insert(conv)
        save()
        fetchConversations()
        return conv
    }

    // MARK: - Delete

    func delete(_ conversation: ConversationRecord) {
        modelContext.delete(conversation)
        save()
        fetchConversations()
    }

    // MARK: - Update Title

    func setTitle(_ title: String, for conversation: ConversationRecord) {
        conversation.title = title
        conversation.updatedAt = Date()
        save()
    }

    /// Derive a title from the first user message in `messages`.
    ///
    /// No-ops when there is no user message.
    func autoTitle(for conversation: ConversationRecord, from messages: [ChatMessage]) {
        guard let firstUser = messages.first(where: { $0.role == "user" }) else { return }
        let raw = firstUser.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = raw.count > 50 ? String(raw.prefix(50)) + "…" : raw
        setTitle(title, for: conversation)
    }

    // MARK: - Sync Messages

    /// Replace the stored messages for `conversation` with the current `messages` array.
    ///
    /// The `tokenCount` is attached to the last assistant message if present.
    func syncMessages(
        _ messages: [ChatMessage],
        tokenCount: TokenCount?,
        to conversation: ConversationRecord
    ) {
        for existing in conversation.messages {
            modelContext.delete(existing)
        }
        conversation.messages = []

        let lastAssistantIndex = messages.indices.last(where: { messages[$0].role == "assistant" })

        for (index, message) in messages.enumerated() {
            let msgTokens = index == lastAssistantIndex ? tokenCount : nil
            let record = MessageRecord.from(message, order: index, tokens: msgTokens)
            modelContext.insert(record)
            conversation.messages.append(record)
        }

        conversation.updatedAt = Date()
        save()
        fetchConversations()
    }

    // MARK: - Private Helpers

    private func fetchConversations() {
        let descriptor = FetchDescriptor<ConversationRecord>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        conversations = (try? modelContext.fetch(descriptor)) ?? []
    }

    private func save() {
        try? modelContext.save()
    }
}
