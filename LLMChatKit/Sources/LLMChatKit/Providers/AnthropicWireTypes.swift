import Foundation

// MARK: - Anthropic SSE Event Types

enum AnthropicSSEEvent: String {
    case messageStart = "message_start"
    case contentBlockStart = "content_block_start"
    case contentBlockDelta = "content_block_delta"
    case contentBlockStop = "content_block_stop"
    case messageDelta = "message_delta"
    case messageStop = "message_stop"
    case ping
    case error
}

enum AnthropicDeltaType: String {
    case textDelta = "text_delta"
    case thinkingDelta = "thinking_delta"
    case inputJSONDelta = "input_json_delta"
}

// MARK: - Tool Use Accumulator

struct AnthropicToolUseAccumulator {
    let id: String
    let name: String
    var argumentsJSON: String = ""
}

// MARK: - Wire Types (Request)

struct AnthropicRequestBody: Encodable {
    let model: String
    let system: String?
    let messages: [AnthropicMessage]
    let maxTokens: Int
    let stream: Bool
    let thinking: AnthropicThinkingConfig?
    let tools: [AnthropicTool]?

    enum CodingKeys: String, CodingKey {
        case model, system, messages, stream, thinking, tools
        case maxTokens = "max_tokens"
    }

    init(from request: ChatCompletionRequest) {
        model = request.model
        system = request.messages.first { $0.role == "system" }?.content
        messages = request.messages
            .filter { $0.role != "system" }
            .map(AnthropicMessage.init)
        maxTokens = request.maxTokens ?? 4096
        stream = true
        thinking = request.includeReasoning == true
            ? AnthropicThinkingConfig(type: "enabled", budgetTokens: 10000)
            : nil
        tools = request.tools.map { $0.map(AnthropicTool.init) }
    }
}

struct AnthropicTool: Encodable {
    let name: String
    let description: String
    let inputSchema: [String: JSONValue]

    enum CodingKeys: String, CodingKey {
        case name, description
        case inputSchema = "input_schema"
    }

    init(_ def: ToolDefinition) {
        name = def.name
        description = def.description
        inputSchema = def.inputSchema
    }
}

struct AnthropicMessage: Encodable {
    let role: String
    let content: AnthropicMessageContent

    init(_ msg: ChatMessage) {
        // tool result messages: Anthropic expects role "user" with tool_result content block
        if msg.role == "tool", let toolCallId = msg.toolCallId {
            role = "user"
            content = .blocks([.toolResult(toolUseId: toolCallId, content: msg.content)])
        } else if msg.role == "assistant", let tcs = msg.toolCalls, !tcs.isEmpty {
            role = "assistant"
            var blocks: [AnthropicContentBlock] = []
            if !msg.content.isEmpty {
                blocks.append(.text(msg.content))
            }
            for tc in tcs {
                let inputValue = JSONValue.decodeObject(from: tc.argumentsJSON)
                blocks.append(.toolUse(id: tc.id, name: tc.name, input: inputValue))
            }
            content = .blocks(blocks)
        } else if let attachments = msg.attachments, !attachments.isEmpty {
            role = msg.role
            var blocks: [AnthropicContentBlock] = attachments.map {
                .image(AnthropicImageSource(mediaType: $0.mediaType.rawValue, data: $0.base64))
            }
            if !msg.content.isEmpty {
                blocks.append(.text(msg.content))
            }
            content = .blocks(blocks)
        } else {
            role = msg.role
            content = .text(msg.content)
        }
    }
}

enum AnthropicMessageContent: Encodable {
    case text(String)
    case blocks([AnthropicContentBlock])

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .text(s): try container.encode(s)
        case let .blocks(b): try container.encode(b)
        }
    }
}

enum AnthropicContentBlock: Encodable {
    case text(String)
    case image(AnthropicImageSource)
    case toolUse(id: String, name: String, input: [String: JSONValue])
    case toolResult(toolUseId: String, content: String)

    enum CodingKeys: String, CodingKey {
        case type, text, id, name, input, content, source
        case toolUseId = "tool_use_id"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .text(text):
            try container.encode("text", forKey: .type)
            try container.encode(text, forKey: .text)
        case let .image(source):
            try container.encode("image", forKey: .type)
            try container.encode(source, forKey: .source)
        case let .toolUse(id, name, input):
            try container.encode("tool_use", forKey: .type)
            try container.encode(id, forKey: .id)
            try container.encode(name, forKey: .name)
            try container.encode(input, forKey: .input)
        case let .toolResult(toolUseId, content):
            try container.encode("tool_result", forKey: .type)
            try container.encode(toolUseId, forKey: .toolUseId)
            try container.encode(content, forKey: .content)
        }
    }
}

struct AnthropicThinkingConfig: Encodable {
    let type: String
    let budgetTokens: Int

    enum CodingKeys: String, CodingKey {
        case type
        case budgetTokens = "budget_tokens"
    }
}

struct AnthropicImageSource: Encodable {
    let type = "base64"
    let mediaType: String
    let data: String

    enum CodingKeys: String, CodingKey {
        case type
        case mediaType = "media_type"
        case data
    }
}

// MARK: - Wire Types (Response)

struct AnthropicMessageStartEvent: Decodable {
    let message: AnthropicMessageStartPayload?
}

struct AnthropicMessageStartPayload: Decodable {
    let usage: AnthropicInputUsage?
}

struct AnthropicInputUsage: Decodable {
    let inputTokens: Int

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
    }
}

struct AnthropicContentBlockStartEvent: Decodable {
    let index: Int
    let contentBlock: AnthropicContentBlockDescriptor

    enum CodingKeys: String, CodingKey {
        case index
        case contentBlock = "content_block"
    }
}

struct AnthropicContentBlockDescriptor: Decodable {
    let type: String
    let id: String?
    let name: String?
}

struct AnthropicContentBlockDeltaEvent: Decodable {
    let index: Int
    let delta: AnthropicDelta
}

struct AnthropicDelta: Decodable {
    let type: String
    let text: String?
    let thinking: String?
    let partialJson: String?

    enum CodingKeys: String, CodingKey {
        case type, text, thinking
        case partialJson = "partial_json"
    }
}

struct AnthropicMessageDeltaEvent: Decodable {
    let delta: AnthropicMessageDelta?
    let usage: AnthropicOutputUsage?
}

struct AnthropicMessageDelta: Decodable {
    let stopReason: String?

    enum CodingKeys: String, CodingKey {
        case stopReason = "stop_reason"
    }
}

struct AnthropicOutputUsage: Decodable {
    let outputTokens: Int

    enum CodingKeys: String, CodingKey {
        case outputTokens = "output_tokens"
    }
}

struct AnthropicErrorEvent: Decodable {
    let error: AnthropicError?
}

struct AnthropicError: Decodable {
    let message: String
    let type: String?
}

struct AnthropicModelListResponse: Decodable {
    struct Entry: Decodable {
        let id: String
    }

    let data: [Entry]
}
