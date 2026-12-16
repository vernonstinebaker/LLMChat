import Foundation

public enum ChatMessageRole: String, Codable, Sendable, Equatable, Hashable {
    case system
    case user
    case assistant
    case tool
}

public enum ChatMessagePayload: Equatable, Sendable {
    case system(String)
    case user(text: String, attachments: [MessageAttachment])
    case assistant(text: String, reasoning: String?, toolCalls: [ToolCall]?)
    case toolResult(callID: String, name: String?, output: String)
    case other(role: String, content: String)
}

/// A single chat message with optional reasoning content and tool-call data.
///
/// Used both as an in-memory model (with `id` for `Identifiable`) and
/// as the wire format for the `/chat/completions` API.  The `id` field
/// is excluded from encoding/decoding via custom `CodingKeys`.
///
/// Encoding follows the OpenAI wire format:
/// - Normal message: `{"role":"user","content":"…"}`
/// - Assistant with tool calls: `{"role":"assistant","content":null,"tool_calls":[…]}`
/// - Tool result: `{"role":"tool","content":"…","tool_call_id":"…"}`
public struct ChatMessage: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var role: String
    public var content: String
    public var reasoningContent: String?
    /// Completed tool calls requested by the assistant (role == "assistant").
    public var toolCalls: [ToolCall]?
    /// The tool call this result message belongs to (role == "tool").
    public var toolCallId: String?
    /// The name of the tool that was called (role == "tool").
    /// Required by some providers (e.g. Gemini) that match responses by name.
    public var toolName: String?
    /// Images attached to a user message. Not part of the default OpenAI wire
    /// encoding as a property — attachments transform the `content` field into
    /// multipart content parts.
    public var attachments: [MessageAttachment]?

    public var messageRole: ChatMessageRole? {
        ChatMessageRole(rawValue: role)
    }

    public var payload: ChatMessagePayload {
        switch messageRole {
        case .system:
            .system(content)
        case .user:
            .user(text: content, attachments: attachments ?? [])
        case .assistant:
            .assistant(text: content, reasoning: reasoningContent, toolCalls: toolCalls)
        case .tool:
            .toolResult(callID: toolCallId ?? "", name: toolName, output: content)
        case nil:
            .other(role: role, content: content)
        }
    }

    enum CodingKeys: String, CodingKey {
        case role, content
        case reasoningContent = "reasoning_content"
        case toolCalls = "tool_calls"
        case toolCallId = "tool_call_id"
        case toolName = "tool_name"
    }

    public init(
        id: UUID = UUID(),
        role: String,
        content: String,
        reasoningContent: String? = nil,
        toolCalls: [ToolCall]? = nil,
        toolCallId: String? = nil,
        toolName: String? = nil,
        attachments: [MessageAttachment]? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.reasoningContent = reasoningContent
        self.toolCalls = toolCalls
        self.toolCallId = toolCallId
        self.toolName = toolName
        self.attachments = attachments
    }

    public init(
        id: UUID = UUID(),
        role: ChatMessageRole,
        content: String,
        reasoningContent: String? = nil,
        toolCalls: [ToolCall]? = nil,
        toolCallId: String? = nil,
        toolName: String? = nil,
        attachments: [MessageAttachment]? = nil
    ) {
        self.init(
            id: id,
            role: role.rawValue,
            content: content,
            reasoningContent: reasoningContent,
            toolCalls: toolCalls,
            toolCallId: toolCallId,
            toolName: toolName,
            attachments: attachments
        )
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = UUID()
        role = try container.decode(String.self, forKey: .role)
        content = (try? container.decode(String.self, forKey: .content)) ?? ""
        reasoningContent = try container.decodeIfPresent(String.self, forKey: .reasoningContent)
        toolCalls = try container.decodeIfPresent([ToolCall].self, forKey: .toolCalls)
        toolCallId = try container.decodeIfPresent(String.self, forKey: .toolCallId)
        toolName = try container.decodeIfPresent(String.self, forKey: .toolName)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(role, forKey: .role)
        if let toolCallId {
            // Tool result message
            try container.encode(content, forKey: .content)
            try container.encode(toolCallId, forKey: .toolCallId)
            try container.encodeIfPresent(toolName, forKey: .toolName)
        } else if let toolCalls, !toolCalls.isEmpty {
            // Assistant message with pending tool calls — content may be nil
            if content.isEmpty {
                try container.encodeNil(forKey: .content)
            } else {
                try container.encode(content, forKey: .content)
            }
            let wire = toolCalls.map(OpenAIWireToolCall.init)
            try container.encode(wire, forKey: .toolCalls)
        } else if let attachments, !attachments.isEmpty, role != "assistant" {
            // Message with image attachments — OpenAI multipart content parts
            var parts: [[String: AnyEncodable]] = []
            if !content.isEmpty {
                parts.append(["type": AnyEncodable("text"), "text": AnyEncodable(content)])
            }
            for attachment in attachments {
                parts.append([
                    "type": AnyEncodable("image_url"),
                    "image_url": AnyEncodable(OpenAIWireImageURL(url: attachment.dataURL))
                ])
            }
            try container.encode(parts, forKey: .content)
            try container.encodeIfPresent(reasoningContent, forKey: .reasoningContent)
        } else {
            // Normal message
            try container.encode(content, forKey: .content)
            try container.encodeIfPresent(reasoningContent, forKey: .reasoningContent)
        }
    }
}

// MARK: - OpenAI Wire Helpers

/// Type-erasing encodable wrapper for mixed JSON part dictionaries.
private struct AnyEncodable: Encodable {
    private let encodeFunc: (Encoder) throws -> Void

    init(_ value: some Encodable) {
        encodeFunc = { try value.encode(to: $0) }
    }

    func encode(to encoder: Encoder) throws {
        try encodeFunc(encoder)
    }
}

private struct OpenAIWireImageURL: Encodable {
    let url: String
}

// MARK: - OpenAI Wire Tool Call

/// Internal helper for encoding `ToolCall` in OpenAI's `tool_calls` format.
private struct OpenAIWireToolCall: Encodable {
    let id: String
    let type = "function"
    let function: OpenAIWireFunction

    struct OpenAIWireFunction: Encodable {
        let name: String
        let arguments: String
    }

    init(_ tc: ToolCall) {
        id = tc.id
        function = OpenAIWireFunction(name: tc.name, arguments: tc.argumentsJSON)
    }
}
