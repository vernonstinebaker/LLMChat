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
    var createdAt: Date
    var toolCallId: String?
    var toolName: String?
    var toolCallsJSON: String?
    var attachmentsJSON: String?

    init(
        id: UUID = UUID(),
        role: String,
        content: String,
        reasoningContent: String? = nil,
        promptTokens: Int = 0,
        completionTokens: Int = 0,
        totalTokens: Int = 0,
        order: Int,
        createdAt: Date = Date(),
        toolCallId: String? = nil,
        toolName: String? = nil,
        toolCallsJSON: String? = nil,
        attachmentsJSON: String? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.reasoningContent = reasoningContent
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.totalTokens = totalTokens
        self.order = order
        self.createdAt = createdAt
        self.toolCallId = toolCallId
        self.toolName = toolName
        self.toolCallsJSON = toolCallsJSON
        self.attachmentsJSON = attachmentsJSON
    }

    // MARK: - Factory

    static func from(_ message: ChatMessage, order: Int, tokens: TokenCount?) -> MessageRecord {
        let toolCallsJSON: String? = if
            let toolCalls = message.toolCalls,
            let data = try? JSONEncoder().encode(toolCalls)
        {
            String(data: data, encoding: .utf8)
        } else {
            nil
        }
        let attachmentsJSON: String? = if
            let attachments = message.attachments,
            let data = try? JSONEncoder().encode(attachments)
        {
            String(data: data, encoding: .utf8)
        } else {
            nil
        }

        return MessageRecord(
            id: message.id,
            role: message.role,
            content: message.content,
            reasoningContent: message.reasoningContent,
            promptTokens: tokens?.prompt ?? 0,
            completionTokens: tokens?.completion ?? 0,
            totalTokens: tokens?.total ?? 0,
            order: order,
            createdAt: Date(),
            toolCallId: message.toolCallId,
            toolName: message.toolName,
            toolCallsJSON: toolCallsJSON,
            attachmentsJSON: attachmentsJSON
        )
    }

    // MARK: - Conversion

    var asChatMessage: ChatMessage {
        let decodedToolCalls: [ToolCall]? = if
            let toolCallsJSON,
            let data = toolCallsJSON.data(using: .utf8)
        {
            try? JSONDecoder().decode([ToolCall].self, from: data)
        } else {
            nil
        }

        return ChatMessage(
            id: id,
            role: role,
            content: content,
            reasoningContent: reasoningContent,
            toolCalls: decodedToolCalls,
            toolCallId: toolCallId,
            toolName: toolName,
            attachments: asAttachments
        )
    }

    var asAttachments: [MessageAttachment]? {
        guard
            let attachmentsJSON,
            let data = attachmentsJSON.data(using: .utf8),
            let decoded = try? JSONDecoder().decode([MessageAttachment].self, from: data),
            !decoded.isEmpty else { return nil }
        return decoded
    }
}
