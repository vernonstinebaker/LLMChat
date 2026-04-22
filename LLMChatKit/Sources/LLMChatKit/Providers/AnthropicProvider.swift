import Foundation

// MARK: - Anthropic Provider

/// A `ChatProvider` that speaks the Anthropic Messages API over SSE.
///
/// Supports extended thinking (`thinking_delta`) in addition to regular
/// text streaming (`text_delta`).  All SSE framing and JSON decoding
/// is handled here; callers only see `ChatStreamChunk` values.
public final class AnthropicProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    // swiftlint:disable:next force_unwrapping
    public static let defaultBaseURL = URL(string: "https://api.anthropic.com/v1")!
    public static let anthropicVersion = "2023-06-01"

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

                    var eventType = ""
                    var inputTokens = 0

                    for try await line in bytes.lines {
                        if Task.isCancelled { break }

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
                            case "content_block_delta":
                                if let chunk = Self.parseContentBlockDelta(data) {
                                    continuation.yield(chunk)
                                }
                            case "message_delta":
                                if let outputTokens = Self.parseOutputTokens(data) {
                                    let usage = ChatUsage(
                                        promptTokens: inputTokens,
                                        completionTokens: outputTokens,
                                        totalTokens: inputTokens + outputTokens
                                    )
                                    continuation.yield(ChatStreamChunk(usage: usage))
                                }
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

    // MARK: - Private: SSE Parsers

    private static func parseInputTokens(_ data: String) -> Int? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicMessageStartEvent.self, from: raw) else { return nil }
        return obj.message?.usage?.inputTokens
    }

    private static func parseContentBlockDelta(_ data: String) -> ChatStreamChunk? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicContentBlockDeltaEvent.self, from: raw) else { return nil }
        switch obj.delta.type {
        case "text_delta":
            return ChatStreamChunk(deltaContent: obj.delta.text)
        case "thinking_delta":
            return ChatStreamChunk(deltaReasoning: obj.delta.thinking)
        default:
            return nil
        }
    }

    private static func parseOutputTokens(_ data: String) -> Int? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicMessageDeltaEvent.self, from: raw) else { return nil }
        return obj.usage?.outputTokens
    }

    private static func parseErrorMessage(_ data: String) -> String? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicErrorEvent.self, from: raw) else { return nil }
        return obj.error?.message
    }
}

// MARK: - Wire Types (Request)

private struct AnthropicRequestBody: Encodable {
    let model: String
    let system: String?
    let messages: [AnthropicMessage]
    let maxTokens: Int
    let stream: Bool
    let thinking: AnthropicThinkingConfig?

    enum CodingKeys: String, CodingKey {
        case model, system, messages, stream, thinking
        case maxTokens = "max_tokens"
    }

    init(from request: ChatCompletionRequest) {
        model = request.model
        system = request.messages.first { $0.role == "system" }?.content
        messages = request.messages
            .filter { $0.role != "system" }
            .map { AnthropicMessage(role: $0.role, content: $0.content) }
        maxTokens = request.maxTokens ?? 4096
        stream = true
        thinking = request.includeReasoning == true
            ? AnthropicThinkingConfig(type: "enabled", budgetTokens: 10000)
            : nil
    }
}

private struct AnthropicMessage: Encodable {
    let role: String
    let content: String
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

private struct AnthropicContentBlockDeltaEvent: Decodable {
    let delta: AnthropicDelta
}

private struct AnthropicDelta: Decodable {
    let type: String
    let text: String?
    let thinking: String?
}

private struct AnthropicMessageDeltaEvent: Decodable {
    let usage: AnthropicOutputUsage?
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
