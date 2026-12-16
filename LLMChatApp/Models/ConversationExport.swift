import Foundation
import LLMChatKit

// MARK: - Conversation Markdown Exporter

/// Renders a conversation as a human-readable Markdown document.
enum ConversationMarkdownExporter {
    static func export(title: String, model: String, date: Date, messages: [ChatMessage]) -> String {
        var lines: [String] = []
        let dateString = date.formatted(date: .abbreviated, time: .shortened)
        lines.append("# \(title)")
        lines.append("")
        lines.append("*Exported from LLMChat · model: \(model) · \(dateString)*")
        lines.append("")

        for message in messages {
            switch message.messageRole {
            case .user:
                lines.append("## User")
                lines.append("")
                lines.append(message.content)
            case .assistant:
                lines.append("## Assistant")
                lines.append("")
                if let reasoning = message.reasoningContent, !reasoning.isEmpty {
                    for reasoningLine in reasoning.split(separator: "\n", omittingEmptySubsequences: false) {
                        lines.append("> \(reasoningLine)")
                    }
                    lines.append("")
                }
                lines.append(message.content)
                if let toolCalls = message.toolCalls, !toolCalls.isEmpty {
                    for call in toolCalls {
                        lines.append("")
                        lines.append("**Tool call: `\(call.name)`**")
                        lines.append("")
                        lines.append("```json")
                        lines.append(prettyJSON(call.argumentsJSON))
                        lines.append("```")
                    }
                }
            case .tool:
                lines.append("### Tool result: `\(message.toolName ?? "unknown")`")
                lines.append("")
                lines.append("```")
                lines.append(message.content)
                lines.append("```")
            case .system, .none:
                lines.append("## \(message.role.capitalized)")
                lines.append("")
                lines.append(message.content)
            }
            lines.append("")
        }

        return lines.joined(separator: "\n")
    }

    private static func prettyJSON(_ raw: String) -> String {
        guard
            let data = raw.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
            let text = String(data: pretty, encoding: .utf8) else
        {
            return raw
        }
        return text
    }
}

// MARK: - Conversation Archive

/// Versioned JSON envelope for backing up and restoring a conversation.
struct ConversationArchive: Codable {
    static let currentVersion = 1

    var version: Int = ConversationArchive.currentVersion
    var title: String
    var selectedModel: String
    var systemPrompt: String?
    var temperature: Double?
    var maxTokens: Int?
    var includeReasoning: Bool?
    var messages: [ArchivedMessage]

    struct ArchivedMessage: Codable {
        var role: String
        var content: String
        var reasoningContent: String?
        var toolCallId: String?
        var toolName: String?
        var toolCalls: [ToolCall]?
    }

    func encodedData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decoded(from data: Data) throws -> ConversationArchive {
        let archive = try JSONDecoder().decode(ConversationArchive.self, from: data)
        guard archive.version == currentVersion else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: [],
                debugDescription: "Unsupported archive version \(archive.version)"
            ))
        }
        return archive
    }

    init(
        title: String,
        selectedModel: String,
        systemPrompt: String?,
        temperature: Double?,
        maxTokens: Int?,
        includeReasoning: Bool?,
        messages: [ChatMessage]
    ) {
        version = Self.currentVersion
        self.title = title
        self.selectedModel = selectedModel
        self.systemPrompt = systemPrompt
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.includeReasoning = includeReasoning
        self.messages = messages.map { message in
            ArchivedMessage(
                role: message.role,
                content: message.content,
                reasoningContent: message.reasoningContent,
                toolCallId: message.toolCallId,
                toolName: message.toolName,
                toolCalls: message.toolCalls
            )
        }
    }
}
