import Foundation

// MARK: - Anthropic Provider

/// A `ChatProvider` that speaks the Anthropic Messages API over SSE.
///
/// Supports extended thinking (`thinking_delta`), regular text streaming
/// (`text_delta`), and tool-use blocks (`tool_use`).  All SSE framing
/// and JSON decoding is handled here; callers only see `ChatStreamChunk` values.
public final class AnthropicProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    // swiftlint:disable:next force_unwrapping
    public static let defaultBaseURL = URL(string: "https://api.anthropic.com/v1")!
    public static let anthropicVersion = "2023-06-01"

    /// Live model catalog from `GET /v1/models`.
    public func fetchModels() async throws -> [ModelInfo] {
        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.anthropicVersion, forHTTPHeaderField: "anthropic-version")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ProviderError.httpError(
                statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1,
                message: String(data: data, encoding: .utf8) ?? ""
            )
        }
        return try JSONDecoder().decode(AnthropicModelListResponse.self, from: data).data.map {
            ModelInfo(id: $0.id, ownedBy: "anthropic")
        }
    }

    /// Hardcoded model list shown when the provider is selected.
    public static let knownModels: [ModelInfo] = [
        ModelInfo(id: "claude-opus-4-5", ownedBy: "anthropic"),
        ModelInfo(id: "claude-sonnet-4-5", ownedBy: "anthropic"),
        ModelInfo(id: "claude-haiku-3-5", ownedBy: "anthropic"),
        ModelInfo(id: "claude-opus-4-0", ownedBy: "anthropic"),
        ModelInfo(id: "claude-sonnet-4-0", ownedBy: "anthropic")
    ]

    public let baseURL: URL
    private let apiKey: String
    private let session: URLSession

    public init(
        apiKey: String,
        baseURL: URL? = nil,
        sessionConfiguration: URLSessionConfiguration? = nil
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL ?? Self.defaultBaseURL

        let config = sessionConfiguration ?? {
            let c = URLSessionConfiguration.default
            c.timeoutIntervalForRequest = 30
            c.timeoutIntervalForResource = 300
            return c
        }()
        session = URLSession(configuration: config)
    }

    // MARK: - ChatProvider

    public func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let urlRequest = try self.makeRequest(for: request)
                    let (bytes, response) = try await self.session.bytes(for: urlRequest)

                    guard let http = response as? HTTPURLResponse else {
                        continuation.finish(throwing: ProviderError.noConnection)
                        return
                    }

                    guard (200 ... 299).contains(http.statusCode) else {
                        var body = ""
                        for try await line in bytes.lines {
                            body += line
                        }
                        continuation.finish(throwing: ProviderError.httpError(
                            statusCode: http.statusCode,
                            message: body
                        ))
                        return
                    }

                    // Stateful SSE parser — tracks tool_use blocks across events
                    var eventType = ""
                    var inputTokens = 0
                    var toolBlocks: [Int: AnthropicToolUseAccumulator] = [:]

                    for try await line in bytes.lines {
                        if Task.isCancelled {
                            break
                        }

                        if line.hasPrefix("event: ") {
                            eventType = String(line.dropFirst(7))
                                .trimmingCharacters(in: .whitespaces)
                        } else if line.hasPrefix("data: ") {
                            let data = String(line.dropFirst(6))
                            switch eventType {
                            case "message_start":
                                if let tokens = Self.parseInputTokens(data) {
                                    inputTokens = tokens
                                }
                            case "content_block_start":
                                Self.handleBlockStart(
                                    data,
                                    toolBlocks: &toolBlocks
                                )
                            case "content_block_delta":
                                Self.handleBlockDelta(
                                    data,
                                    toolBlocks: &toolBlocks,
                                    continuation: continuation
                                )
                            case "message_delta":
                                Self.handleMessageDelta(
                                    data,
                                    inputTokens: inputTokens,
                                    toolBlocks: &toolBlocks,
                                    continuation: continuation
                                )
                            case "error":
                                if let msg = Self.parseErrorMessage(data) {
                                    continuation.yield(ChatStreamChunk(errorMessage: msg))
                                    continuation.finish()
                                    return
                                }
                            case "message_stop":
                                continuation.finish()
                                return
                            default:
                                break
                            }
                            eventType = ""
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { @Sendable _ in task.cancel() }
        }
    }

    // MARK: - Private: Request Builder

    private func makeRequest(for request: ChatCompletionRequest) throws -> URLRequest {
        let url = baseURL.appendingPathComponent("messages")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        urlRequest.setValue(Self.anthropicVersion, forHTTPHeaderField: "anthropic-version")

        if request.includeReasoning == true {
            urlRequest.setValue(
                "interleaved-thinking-2025-05-14",
                forHTTPHeaderField: "anthropic-beta"
            )
        }

        let body = AnthropicRequestBody(from: request)
        do {
            urlRequest.httpBody = try JSONEncoder().encode(body)
        } catch {
            throw ProviderError.encodingError(error)
        }
        return urlRequest
    }

    // MARK: - Private: SSE Handlers

    private static func handleBlockStart(
        _ data: String,
        toolBlocks: inout [Int: AnthropicToolUseAccumulator]
    ) {
        guard
            let raw = data.data(using: .utf8),
            let event = try? JSONDecoder().decode(AnthropicContentBlockStartEvent.self, from: raw) else { return }
        let block = event.contentBlock
        if block.type == "tool_use", let id = block.id, let name = block.name {
            toolBlocks[event.index] = AnthropicToolUseAccumulator(id: id, name: name)
        }
        // text blocks don't need tracking in content_block_start
    }

    private static func handleBlockDelta(
        _ data: String,
        toolBlocks: inout [Int: AnthropicToolUseAccumulator],
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) {
        guard
            let raw = data.data(using: .utf8),
            let event = try? JSONDecoder().decode(AnthropicContentBlockDeltaEvent.self, from: raw) else { return }
        switch event.delta.type {
        case "text_delta":
            if let text = event.delta.text {
                continuation.yield(ChatStreamChunk(deltaContent: text))
            }
        case "thinking_delta":
            if let thinking = event.delta.thinking {
                continuation.yield(ChatStreamChunk(deltaReasoning: thinking))
            }
        case "input_json_delta":
            if let partial = event.delta.partialJson {
                toolBlocks[event.index]?.argumentsJSON += partial
            }
        default:
            break
        }
    }

    private static func handleMessageDelta(
        _ data: String,
        inputTokens: Int,
        toolBlocks: inout [Int: AnthropicToolUseAccumulator],
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) {
        guard
            let raw = data.data(using: .utf8),
            let event = try? JSONDecoder().decode(AnthropicMessageDeltaEvent.self, from: raw) else { return }

        let stopReason = event.delta?.stopReason

        if stopReason == "tool_use" {
            // Emit accumulated tool calls
            let calls = toolBlocks
                .sorted { $0.key < $1.key }
                .map { _, acc in ToolCall(id: acc.id, name: acc.name, argumentsJSON: acc.argumentsJSON) }
            if !calls.isEmpty {
                continuation.yield(ChatStreamChunk(toolCalls: calls, finishReason: "tool_use"))
            }
        }

        if let outputTokens = event.usage?.outputTokens {
            let usage = ChatUsage(
                promptTokens: inputTokens,
                completionTokens: outputTokens,
                totalTokens: inputTokens + outputTokens
            )
            continuation.yield(ChatStreamChunk(usage: usage))
        }
    }

    private static func parseInputTokens(_ data: String) -> Int? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicMessageStartEvent.self, from: raw) else { return nil }
        return obj.message?.usage?.inputTokens
    }

    private static func parseErrorMessage(_ data: String) -> String? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicErrorEvent.self, from: raw) else { return nil }
        return obj.error?.message
    }
}

// MARK: - Tool Use Accumulator

private struct AnthropicToolUseAccumulator {
    let id: String
    let name: String
    var argumentsJSON: String = ""
}

// MARK: - Wire Types (Request)

private struct AnthropicRequestBody: Encodable {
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

private struct AnthropicTool: Encodable {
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

private struct AnthropicMessage: Encodable {
    let role: String
    let content: AnthropicMessageContent

    init(_ msg: ChatMessage) {
        // tool result messages: Anthropic expects role "user" with tool_result content block
        if msg.role == "tool", let toolCallId = msg.toolCallId {
            role = "user"
            content = .blocks([
                AnthropicContentBlock(
                    type: "tool_result",
                    toolUseId: toolCallId,
                    contentString: msg.content
                )
            ])
        } else if msg.role == "assistant", let tcs = msg.toolCalls, !tcs.isEmpty {
            // assistant message with tool calls
            role = "assistant"
            var blocks: [AnthropicContentBlock] = []
            if !msg.content.isEmpty {
                blocks.append(AnthropicContentBlock(type: "text", text: msg.content))
            }
            for tc in tcs {
                let inputValue = JSONValue.parseObject(from: tc.argumentsJSON)
                blocks.append(AnthropicContentBlock(type: "tool_use", id: tc.id, name: tc.name, input: inputValue))
            }
            content = .blocks(blocks)
        } else if let attachments = msg.attachments, !attachments.isEmpty {
            role = msg.role
            var blocks: [AnthropicContentBlock] = []
            for attachment in attachments {
                blocks.append(AnthropicContentBlock(
                    type: "image",
                    source: AnthropicImageSource(
                        mediaType: attachment.mediaType.rawValue,
                        data: attachment.base64
                    )
                ))
            }
            if !msg.content.isEmpty {
                blocks.append(AnthropicContentBlock(type: "text", text: msg.content))
            }
            content = .blocks(blocks)
        } else {
            role = msg.role
            content = .text(msg.content)
        }
    }
}

private enum AnthropicMessageContent: Encodable {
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

private struct AnthropicContentBlock: Encodable {
    let type: String
    var text: String?
    var id: String?
    var name: String?
    var input: [String: JSONValue]?
    var toolUseId: String?
    var contentString: String?
    var source: AnthropicImageSource?

    enum CodingKeys: String, CodingKey {
        case type, text, id, name, input, content, source
        case toolUseId = "tool_use_id"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(type, forKey: .type)
        switch type {
        case "image":
            try c.encodeIfPresent(source, forKey: .source)
        case "text":
            try c.encodeIfPresent(text, forKey: .text)
        case "tool_use":
            try c.encodeIfPresent(id, forKey: .id)
            try c.encodeIfPresent(name, forKey: .name)
            try c.encodeIfPresent(input, forKey: .input)
        case "tool_result":
            try c.encodeIfPresent(toolUseId, forKey: .toolUseId)
            try c.encodeIfPresent(contentString, forKey: .content)
        default:
            break
        }
    }

    init(
        type: String,
        text: String? = nil,
        id: String? = nil,
        name: String? = nil,
        input: [String: JSONValue]? = nil,
        toolUseId: String? = nil,
        contentString: String? = nil,
        source: AnthropicImageSource? = nil
    ) {
        self.type = type
        self.text = text
        self.id = id
        self.name = name
        self.input = input
        self.source = source
        self.toolUseId = toolUseId
        self.contentString = contentString
    }
}

private struct AnthropicThinkingConfig: Encodable {
    let type: String
    let budgetTokens: Int

    enum CodingKeys: String, CodingKey {
        case type
        case budgetTokens = "budget_tokens"
    }
}

// MARK: - Wire Types (Response)

private struct AnthropicImageSource: Encodable {
    let type = "base64"
    let mediaType: String
    let data: String

    enum CodingKeys: String, CodingKey {
        case type
        case mediaType = "media_type"
        case data
    }
}

private struct AnthropicMessageStartEvent: Decodable {
    let message: AnthropicMessageStartPayload?
}

private struct AnthropicMessageStartPayload: Decodable {
    let usage: AnthropicInputUsage?
}

private struct AnthropicInputUsage: Decodable {
    let inputTokens: Int

    enum CodingKeys: String, CodingKey {
        case inputTokens = "input_tokens"
    }
}

private struct AnthropicContentBlockStartEvent: Decodable {
    let index: Int
    let contentBlock: AnthropicContentBlockDescriptor

    enum CodingKeys: String, CodingKey {
        case index
        case contentBlock = "content_block"
    }
}

private struct AnthropicContentBlockDescriptor: Decodable {
    let type: String
    let id: String?
    let name: String?
}

private struct AnthropicContentBlockDeltaEvent: Decodable {
    let index: Int
    let delta: AnthropicDelta
}

private struct AnthropicDelta: Decodable {
    let type: String
    let text: String?
    let thinking: String?
    let partialJson: String?

    enum CodingKeys: String, CodingKey {
        case type, text, thinking
        case partialJson = "partial_json"
    }
}

private struct AnthropicMessageDeltaEvent: Decodable {
    let delta: AnthropicMessageDelta?
    let usage: AnthropicOutputUsage?
}

private struct AnthropicMessageDelta: Decodable {
    let stopReason: String?

    enum CodingKeys: String, CodingKey {
        case stopReason = "stop_reason"
    }
}

private struct AnthropicOutputUsage: Decodable {
    let outputTokens: Int

    enum CodingKeys: String, CodingKey {
        case outputTokens = "output_tokens"
    }
}

private struct AnthropicErrorEvent: Decodable {
    let error: AnthropicError?
}

private struct AnthropicError: Decodable {
    let message: String
    let type: String?
}

// MARK: - JSONValue Helper

private extension JSONValue {
    /// Decode a JSON string into a `[String: JSONValue]` object, falling back to empty.
    static func parseObject(from jsonString: String) -> [String: JSONValue] {
        guard
            let data = jsonString.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(JSONValue.self, from: data),
            case let .object(obj) = decoded else { return [:] }
        return obj
    }
}

// MARK: - Model List Response

private struct AnthropicModelListResponse: Decodable {
    struct Entry: Decodable {
        let id: String
    }

    let data: [Entry]
}
