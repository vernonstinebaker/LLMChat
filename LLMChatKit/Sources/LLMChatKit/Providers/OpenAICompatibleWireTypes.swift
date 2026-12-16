import Foundation

// MARK: - SSE Byte Accumulator

struct SSEByteAccumulator {
    private var byteBuffer: [UInt8] = []
    private var sseBuffer = ""

    mutating func append(_ byte: UInt8) -> String? {
        guard byte == UInt8(ascii: "\n") else {
            byteBuffer.append(byte)
            return nil
        }
        let line = String(bytes: byteBuffer, encoding: .utf8) ?? ""
        byteBuffer.removeAll(keepingCapacity: true)
        return processLine(line)
    }

    mutating func finish() -> String? {
        if !byteBuffer.isEmpty {
            let line = String(bytes: byteBuffer, encoding: .utf8) ?? ""
            byteBuffer.removeAll()
            _ = processLine(line)
        }
        guard !sseBuffer.isEmpty else { return nil }
        let payload = sseBuffer
        sseBuffer = ""
        return payload
    }

    private mutating func processLine(_ line: String) -> String? {
        if line.isEmpty {
            // SSE event boundary: dispatch the accumulated data payload.
            guard !sseBuffer.isEmpty else { return nil }
            let payload = sseBuffer
            sseBuffer = ""
            return payload
        }
        if line.hasPrefix(":") {
            // SSE comment (e.g. `: keep-alive` while a local server loads a model) —
            // never touches the buffered event.
            return nil
        }
        if line.hasPrefix("data: ") {
            let payload = String(line.dropFirst(6))
            // Multiple data lines in one event join with \n per the SSE spec.
            sseBuffer = sseBuffer.isEmpty ? payload : sseBuffer + "\n" + payload
        }
        return nil
    }
}

// MARK: - Tool Call Accumulator

struct ToolCallAccumulator {
    private struct Partial {
        var id: String
        var name: String
        var arguments: String
    }

    private var partials: [Int: Partial] = [:]

    mutating func update(from delta: ToolCallDelta) {
        let index = delta.index
        if var existing = partials[index] {
            existing.arguments += delta.function?.arguments ?? ""
            if let name = delta.function?.name, !name.isEmpty, existing.name.isEmpty {
                existing.name = name
            }
            if let id = delta.id, !id.isEmpty, existing.id.isEmpty {
                existing.id = id
            }
            partials[index] = existing
        } else {
            partials[index] = Partial(
                id: delta.id ?? "",
                name: delta.function?.name ?? "",
                arguments: delta.function?.arguments ?? ""
            )
        }
    }

    func finalize() -> [ToolCall] {
        partials
            .sorted { $0.key < $1.key }
            .map { _, v in ToolCall(id: v.id, name: v.name, argumentsJSON: v.arguments) }
    }
}

// MARK: - OpenAI Request Body

struct OpenAIRequestBody: Encodable {
    let model: String
    let messages: [ChatMessage]
    let maxTokens: Int?
    let temperature: Double?
    let stream: Bool
    let includeReasoning: Bool?
    let tools: [OpenAITool]?
    let toolChoice: String?

    enum CodingKeys: String, CodingKey {
        case model, messages, stream, temperature, tools
        case maxTokens = "max_tokens"
        case includeReasoning = "include_reasoning"
        case toolChoice = "tool_choice"
    }

    init(from request: ChatCompletionRequest) {
        model = request.model
        messages = request.messages
        maxTokens = request.maxTokens
        temperature = request.temperature
        stream = true
        includeReasoning = request.includeReasoning
        if let t = request.tools, !t.isEmpty {
            tools = t.map(OpenAITool.init)
            toolChoice = request.toolChoice ?? "auto"
        } else {
            tools = nil
            toolChoice = nil
        }
    }
}

struct OpenAITool: Encodable {
    let type = "function"
    let function: OpenAIFunction

    struct OpenAIFunction: Encodable {
        let name: String
        let description: String
        let parameters: [String: JSONValue]
    }

    init(_ def: ToolDefinition) {
        function = OpenAIFunction(
            name: def.name,
            description: def.description,
            parameters: def.inputSchema
        )
    }
}

// MARK: - Wire Types (Response)

struct CompletionChunk: Decodable {
    let choices: [ChunkChoice]?
    let usage: RawUsage?
}

struct ChunkChoice: Decodable {
    let delta: ChunkDelta?
    let finishReason: String?

    enum CodingKeys: String, CodingKey {
        case delta
        case finishReason = "finish_reason"
    }
}

struct ChunkDelta: Decodable {
    let content: String?
    let reasoning: String?
    let toolCalls: [ToolCallDelta]?

    enum CodingKeys: String, CodingKey {
        case content
        case reasoning = "reasoning_content"
        case toolCalls = "tool_calls"
    }
}

struct ToolCallDelta: Decodable {
    let index: Int
    let id: String?
    let function: ToolCallFunctionDelta?
}

struct ToolCallFunctionDelta: Decodable {
    let name: String?
    let arguments: String?
}

struct RawUsage: Decodable {
    let promptTokens: Int
    let completionTokens: Int
    let totalTokens: Int

    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
    }
}

struct StreamErrorResponse: Decodable {
    let error: StreamError
}

struct StreamError: Decodable {
    let message: String
    let type: String?
}
