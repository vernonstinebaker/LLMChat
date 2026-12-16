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
    private(set) var sortOrder: ConversationSortOrder = .recentlyUpdated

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

    func setMCPServerSelection(_ serverIDs: [UUID], for conversation: ConversationRecord) {
        guard
            let data = try? JSONEncoder().encode(serverIDs),
            let json = String(data: data, encoding: .utf8) else { return }

        conversation.mcpServersJSON = json
        conversation.updatedAt = Date()
        save()
        fetchConversations()
    }

    func setProjectRootPath(_ path: String?, for conversation: ConversationRecord) {
        let trimmedPath = path?.trimmingCharacters(in: .whitespacesAndNewlines)
        conversation.projectRootPath = trimmedPath?.isEmpty == false ? trimmedPath : nil
        conversation.updatedAt = Date()
        save()
        fetchConversations()
    }

    func setWorkspaceToolsEnabled(_ isEnabled: Bool, for conversation: ConversationRecord) {
        conversation.workspaceToolsEnabled = isEnabled
        if !isEnabled {
            conversation.workspaceMutatingToolsEnabled = false
        }
        conversation.updatedAt = Date()
        save()
        fetchConversations()
    }

    func setWorkspaceMutatingToolsEnabled(_ isEnabled: Bool, for conversation: ConversationRecord) {
        conversation.workspaceMutatingToolsEnabled = isEnabled
        if isEnabled {
            conversation.workspaceToolsEnabled = true
        }
        conversation.updatedAt = Date()
        save()
        fetchConversations()
    }

    func setPinned(_ isPinned: Bool, for conversation: ConversationRecord) {
        conversation.isPinned = isPinned
        conversation.updatedAt = Date()
        save()
        fetchConversations()
    }

    /// Re-sorts the in-memory list for `order`. Pinned conversations always
    /// float to the top.
    func resort(_ order: ConversationSortOrder) {
        sortOrder = order
        sortConversations()
    }

    func setChatParameters(_ parameters: ChatParameters, for conversation: ConversationRecord) {
        conversation.systemPrompt = parameters.systemPrompt
        conversation.temperature = parameters.temperature
        conversation.maxTokens = parameters.maxTokens
        conversation.includeReasoning = parameters.includeReasoning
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

    // MARK: - Search

    /// Returns conversations whose title, model, or message text matches
    /// `query` case-insensitively. An empty (or whitespace-only) query returns
    /// every conversation.
    func search(query: String) -> [ConversationRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return conversations }

        return conversations.filter { conversation in
            if conversation.title.localizedCaseInsensitiveContains(trimmed) {
                return true
            }
            if conversation.selectedModel.localizedCaseInsensitiveContains(trimmed) {
                return true
            }
            return conversation.messages.contains { message in
                message.content.localizedCaseInsensitiveContains(trimmed)
                    || (message.reasoningContent ?? "").localizedCaseInsensitiveContains(trimmed)
            }
        }
    }

    // MARK: - Import

    /// Creates a new conversation from a decoded archive. Decoding failures
    /// must surface before any records are written, so callers pass a decoded
    /// `ConversationArchive` (see `ConversationArchive.decoded(from:)`).
    @discardableResult
    func importArchive(_ archive: ConversationArchive) -> ConversationRecord {
        let conversation = ConversationRecord(title: archive.title, selectedModel: archive.selectedModel)
        conversation.systemPrompt = archive.systemPrompt
        conversation.temperature = archive.temperature
        conversation.maxTokens = archive.maxTokens
        conversation.includeReasoning = archive.includeReasoning
        modelContext.insert(conversation)

        for (order, message) in archive.messages.enumerated() {
            let chatMessage = ChatMessage(
                role: message.role,
                content: message.content,
                reasoningContent: message.reasoningContent,
                toolCalls: message.toolCalls,
                toolCallId: message.toolCallId,
                toolName: message.toolName
            )
            let record = MessageRecord.from(chatMessage, order: order, tokens: nil)
            modelContext.insert(record)
            conversation.messages.append(record)
        }

        save()
        fetchConversations()
        return conversation
    }

    // MARK: - Sync Messages

    /// Replace the stored messages for `conversation` with the current `messages` array.
    ///
    /// The `tokenCount` is attached to the last assistant message if present.
    /// Uses a diff approach to avoid deleting and recreating unchanged messages.
    func syncMessages(
        _ messages: [ChatMessage],
        tokenCount: TokenCount?,
        to conversation: ConversationRecord,
        usageByMessageID: [UUID: TokenCount] = [:]
    ) {
        let lastAssistantIndex = messages.indices.last(where: { messages[$0].role == "assistant" })

        // Diff: update existing, insert new, remove excess
        let existing = conversation.messages.sorted { $0.order < $1.order }
        let targetCount = messages.count
        let commonCount = min(existing.count, targetCount)

        // Update existing records in place where possible
        for index in 0 ..< commonCount {
            let msg = messages[index]
            let msgTokens = usageByMessageID[msg.id]
                ?? (index == lastAssistantIndex ? tokenCount : nil)
            applyMessage(msg, to: existing[index], tokens: msgTokens, order: index)
        }

        // Insert new messages if the array grew
        for index in commonCount ..< targetCount {
            let msg = messages[index]
            let msgTokens = usageByMessageID[msg.id]
                ?? (index == lastAssistantIndex ? tokenCount : nil)
            let record = MessageRecord.from(msg, order: index, tokens: msgTokens)
            record.attachmentsJSON = Self.attachmentsJSON(for: msg)
            modelContext.insert(record)
            conversation.messages.append(record)
        }

        // Remove excess messages if the array shrank
        if existing.count > targetCount {
            for record in existing[targetCount...] {
                conversation.messages.removeAll { $0 === record }
                modelContext.delete(record)
            }
        }

        conversation.updatedAt = Date()
        save()
        fetchConversations()
    }

    static func attachmentsJSON(for message: ChatMessage) -> String? {
        guard
            let attachments = message.attachments,
            !attachments.isEmpty,
            let data = try? JSONEncoder().encode(attachments) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Private Helpers

extension ConversationStore {
    private func applyMessage(
        _ msg: ChatMessage,
        to record: MessageRecord,
        tokens: TokenCount?,
        order: Int
    ) {
        record.role = msg.role
        record.content = msg.content
        record.reasoningContent = msg.reasoningContent
        record.promptTokens = tokens?.prompt ?? 0
        record.completionTokens = tokens?.completion ?? 0
        record.totalTokens = tokens?.total ?? 0
        record.order = order
        record.toolCallId = msg.toolCallId
        record.toolName = msg.toolName
        record.toolCallsJSON = if
            let toolCalls = msg.toolCalls,
            let data = try? JSONEncoder().encode(toolCalls)
        {
            String(data: data, encoding: .utf8)
        } else {
            nil
        }
        record.attachmentsJSON = Self.attachmentsJSON(for: msg)
    }

    private func sortConversations() {
        conversations.sort {
            if $0.isPinned != $1.isPinned {
                return $0.isPinned
            }
            switch sortOrder {
            case .recentlyUpdated: return $0.updatedAt > $1.updatedAt
            case .createdAt: return $0.createdAt > $1.createdAt
            case .title: return $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        }
    }

    private func fetchConversations() {
        let descriptor = FetchDescriptor<ConversationRecord>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        conversations = (try? modelContext.fetch(descriptor)) ?? []
        sortConversations()
    }

    private func save() {
        try? modelContext.save()
    }
}
