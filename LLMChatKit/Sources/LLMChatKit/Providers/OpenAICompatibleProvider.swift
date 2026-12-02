import Foundation

// MARK: - OpenAI-Compatible Provider

/// A `ChatProvider` that speaks the OpenAI `/chat/completions` SSE protocol.
///
/// Compatible with any backend that serves the same wire format
/// (llmserverplus, Ollama's OpenAI mode, LM Studio, etc.).
///
/// `authToken` is immutable after construction so that the type can conform
/// to `Sendable` without locking.  Create a new instance when the config
/// changes; instances are cheap.
public final class OpenAICompatibleProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    public let baseURL: URL
    public let authToken: String?

    private let session: URLSession

    public init(
        baseURL: URL,
        authToken: String? = nil,
        sessionConfiguration: URLSessionConfiguration? = nil
    ) {
        self.baseURL = baseURL
        self.authToken = authToken

        let config = sessionConfiguration ?? Self.makeSessionConfiguration()
        session = URLSession(configuration: config)
    }

    /// Session defaults for a local or remote OpenAI-compatible server.
    ///
    /// `firstByteTimeout` bounds the wait for *any* bytes, which for a local
    /// model includes queueing, model load, and prefill. A 30 s first-byte
    /// budget is never workable for a 27B-class local model, so the default is
    /// minutes. `totalTimeout` bounds the whole response and must stay larger.
    public static func makeSessionConfiguration(
        firstByteTimeout: TimeInterval? = nil,
        totalTimeout: TimeInterval? = nil
    ) -> URLSessionConfiguration {
        ProviderSessionConfiguration.make(
            firstByteTimeout: firstByteTimeout,
            totalTimeout: totalTimeout
        )
    }

    /// Distinguishes a slow server from an unreachable one.
    static func mapTransportError(_ error: Error) -> Error {
        guard let urlError = error as? URLError, urlError.code == .timedOut else {
            return error
        }
        return ProviderError.timedOut
    }

    // MARK: - ChatProvider

    /// Live model catalog from `GET /models`.
    public func fetchModels() async throws -> [ModelInfo] {
        var urlRequest = URLRequest(url: baseURL.appendingPathComponent("models"))
        if let authToken, !authToken.isEmpty {
            urlRequest.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        }
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            throw Self.mapTransportError(error)
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ProviderError.httpError(
                statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1,
                message: String(data: data, encoding: .utf8) ?? ""
            )
        }
        return try JSONDecoder().decode(ModelListResponse.self, from: data).data
    }

    public func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var streamRequest = request
                    streamRequest.stream = true

                    let urlRequest = try self.makeRequest(for: streamRequest)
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

                    var byteBuffer: [UInt8] = []
                    var lineBuffer = ""
                    var sseBuffer = ""
                    var accumulator = ToolCallAccumulator()

                    for try await byte in bytes {
                        if Task.isCancelled {
                            break
                        }

                        if byte == UInt8(ascii: "\n") {
                            if let line = String(bytes: byteBuffer, encoding: .utf8) {
                                lineBuffer = line
                            }
                            byteBuffer = []

                            if lineBuffer.isEmpty {
                                // SSE event boundary: dispatch the accumulated
                                // data payload.
                                if !sseBuffer.isEmpty {
                                    let data = sseBuffer
                                    sseBuffer = ""
                                    if data == "[DONE]" {
                                        continuation.finish()
                                        return
                                    }
                                    Self.process(
                                        data: data,
                                        accumulator: &accumulator,
                                        continuation: continuation
                                    )
                                }
                            } else if lineBuffer.hasPrefix(":") {
                                // SSE comment (e.g. `: keep-alive` keep-ups a
                                // local server emits while a model loads) —
                                // never touches the buffered event.
                            } else if lineBuffer.hasPrefix("data: ") {
                                let payload = String(lineBuffer.dropFirst(6))
                                // Multiple data lines in one event join with
                                // \n per the SSE spec.
                                sseBuffer = sseBuffer.isEmpty ? payload : sseBuffer + "\n" + payload
                            }
                            // Other field lines (event:, id:, retry:) carry
                            // nothing this client consumes.
                        } else {
                            byteBuffer.append(byte)
                        }
                    }

                    // Flush any remaining bytes
                    if
                        !byteBuffer.isEmpty,
                        let line = String(bytes: byteBuffer, encoding: .utf8),
                        line.hasPrefix("data: ")
                    {
                        let payload = String(line.dropFirst(6))
                        sseBuffer = sseBuffer.isEmpty ? payload : sseBuffer + "\n" + payload
                    }
                    if !sseBuffer.isEmpty, sseBuffer != "[DONE]" {
                        Self.process(
                            data: sseBuffer,
                            accumulator: &accumulator,
                            continuation: continuation
                        )
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.mapTransportError(error))
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    // MARK: - Private Helpers

    private func makeRequest(for request: ChatCompletionRequest) throws -> URLRequest {
        let url = baseURL.appendingPathComponent("chat/completions")
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        urlRequest.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        if let token = authToken, !token.isEmpty {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let body = OpenAIRequestBody(from: request)
        do {
            urlRequest.httpBody = try JSONEncoder().encode(body)
        } catch {
            throw ProviderError.encodingError(error)
        }

        return urlRequest
    }

    // MARK: - SSE Chunk Processing

    private static func process(
        data: String,
        accumulator: inout ToolCallAccumulator,
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) {
        guard let raw = data.data(using: .utf8) else { return }

        // Check for a server-level error object first
        if let errorResp = try? JSONDecoder().decode(StreamErrorResponse.self, from: raw) {
            continuation.yield(ChatStreamChunk(errorMessage: errorResp.error.message))
            continuation.finish()
            return
        }

        guard let chunk = try? JSONDecoder().decode(CompletionChunk.self, from: raw) else { return }
        let choice = chunk.choices?.first

        // Accumulate tool call deltas
        if let toolCallDeltas = choice?.delta?.toolCalls {
            for delta in toolCallDeltas {
                accumulator.update(from: delta)
            }
        }

        let finishReason = choice?.finishReason

        // When finish_reason == "tool_calls" emit the completed tool calls
        if finishReason == "tool_calls" {
            let calls = accumulator.finalize()
            if !calls.isEmpty {
                continuation.yield(ChatStreamChunk(toolCalls: calls, finishReason: "tool_calls"))
            }
            return
        }

        // Normal text/reasoning delta
        let delta = choice?.delta
        var usage: ChatUsage?
        if let raw = chunk.usage {
            usage = ChatUsage(
                promptTokens: raw.promptTokens,
                completionTokens: raw.completionTokens,
                totalTokens: raw.totalTokens
            )
        }

        let hasContent = delta?.content != nil || delta?.reasoning != nil || usage != nil
        let fr = finishReason == "stop" ? "stop" : finishReason
        if hasContent || fr != nil {
            continuation.yield(ChatStreamChunk(
                deltaReasoning: delta?.reasoning,
                deltaContent: delta?.content,
                usage: usage,
                finishReason: fr
            ))
        }
    }
}

// MARK: - Tool Call Accumulator

private struct ToolCallAccumulator {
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

// MARK: - Provider Errors

public enum ProviderError: LocalizedError, Sendable {
    case invalidURL
    case noConnection
    /// The server accepted the connection but did not respond in time. This is
    /// a latency problem (queueing, model load, or prefill), not reachability.
    case timedOut
    case httpError(statusCode: Int, message: String)
    case encodingError(Error)
    case networkError(Error)
    case mcpError(String)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid server URL"
        case .noConnection: "Cannot connect to server"
        case .timedOut: "The server timed out before responding — the model may still be loading or prefilling"
        case let .httpError(code, msg): "HTTP \(code): \(msg)"
        case let .encodingError(err): "Encoding error: \(err.localizedDescription)"
        case let .networkError(err): "Network error: \(err.localizedDescription)"
        case let .mcpError(msg): "MCP error: \(msg)"
        }
    }
}

// MARK: - Private: OpenAI Request Body

private struct OpenAIRequestBody: Encodable {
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

private struct OpenAITool: Encodable {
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

// MARK: - Private Decodable Types (wire format)

private struct CompletionChunk: Decodable {
    let choices: [ChunkChoice]?
    let usage: RawUsage?
}

private struct ChunkChoice: Decodable {
    let delta: ChunkDelta?
    let finishReason: String?

    enum CodingKeys: String, CodingKey {
        case delta
        case finishReason = "finish_reason"
    }
}

private struct ChunkDelta: Decodable {
    let content: String?
    let reasoning: String?
    let toolCalls: [ToolCallDelta]?

    enum CodingKeys: String, CodingKey {
        case content
        case reasoning = "reasoning_content"
        case toolCalls = "tool_calls"
    }
}

private struct ToolCallDelta: Decodable {
    let index: Int
    let id: String?
    let function: ToolCallFunctionDelta?
}

private struct ToolCallFunctionDelta: Decodable {
    let name: String?
    let arguments: String?
}

private struct RawUsage: Decodable {
    let promptTokens: Int
    let completionTokens: Int
    let totalTokens: Int

    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
    }
}

private struct StreamErrorResponse: Decodable {
    let error: StreamError
}

private struct StreamError: Decodable {
    let message: String
    let type: String?
}
