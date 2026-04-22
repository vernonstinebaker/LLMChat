import Foundation
import LLMChatKit
import SwiftData

/// Persistent record of a single chat message within a `ConversationRecord`.
///
/// Uses a static factory `from(_:order:tokens:)` rather than a convenience
/// initialiser because SwiftData `@Model` classes do not support `convenience init`.
@Model
final class MessageRecord {
    var id: UUID
    var role: String
    var content: String
    var reasoningContent: String?
    var promptTokens: Int
    var completionTokens: Int
    var totalTokens: Int
    /// Explicit insertion order so sorted restores reproduce the original sequence.
    var order: Int

    init(
        id: UUID = UUID(),
        role: String,
        content: String,
        reasoningContent: String? = nil,
        promptTokens: Int = 0,
        completionTokens: Int = 0,
        totalTokens: Int = 0,
        order: Int
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.reasoningContent = reasoningContent
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
        self.order = order
    }

    // MARK: - Factory

    static func from(_ message: ChatMessage, order: Int, tokens: TokenCount?) -> MessageRecord {
        MessageRecord(
            id: message.id,
            role: message.role,
            content: message.content,
            reasoningContent: message.reasoningContent,
            promptTokens: tokens?.prompt ?? 0,
            completionTokens: tokens?.completion ?? 0,
            totalTokens: tokens?.total ?? 0,
            order: order
        )
    }

    // MARK: - Conversion

    var asChatMessage: ChatMessage {
        ChatMessage(id: id, role: role, content: content, reasoningContent: reasoningContent)
    }
}
