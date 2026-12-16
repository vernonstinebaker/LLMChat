import Foundation

// MARK: - Anthropic Provider

/// A `ChatProvider` that speaks the Anthropic Messages API over SSE.
///
/// Supports extended thinking (`thinking_delta`), regular text streaming
/// (`text_delta`), and tool-use blocks (`tool_use`). All SSE framing
/// and JSON decoding is handled here; callers only see `ChatStreamChunk` values.
public final class AnthropicProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    public static let defaultBaseURL: URL = {
        guard let url = URL(string: "https://api.anthropic.com/v1") else {
            fatalError("Invalid hardcoded Anthropic base URL")
        }
        return url
    }()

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
        session = ProviderHTTP.makeSession(
            configuration: sessionConfiguration,
            firstByteTimeout: 30,
            totalTimeout: 300
        )
    }

    /// Live model catalog from `GET /v1/models`.
    public func fetchModels() async throws -> [ModelInfo] {
        var request = URLRequest(url: baseURL.appendingPathComponent("models"))
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue(Self.anthropicVersion, forHTTPHeaderField: "anthropic-version")
        let response = try await ProviderHTTP.fetchJSON(
            AnthropicModelListResponse.self,
            request: request,
            session: session
        )
        return response.data.map { ModelInfo(id: $0.id, ownedBy: "anthropic") }
    }

    // MARK: - ChatProvider

    public func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        let urlRequest: URLRequest
        do {
            urlRequest = try makeRequest(for: request)
        } catch {
            return ProviderHTTP.failedStream(error)
        }
        return ProviderHTTP.openEventStream(request: urlRequest, session: session) { bytes, continuation in
            var parser = AnthropicSSEParser()
            for try await line in bytes.lines {
                if Task.isCancelled {
                    break
                }
                if parser.processLine(line, continuation: continuation) {
                    return
                }
            }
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

        urlRequest.httpBody = try ProviderHTTP.encodeJSONBody(AnthropicRequestBody(from: request))
        return urlRequest
    }
}

// MARK: - SSE Parser

private struct AnthropicSSEParser {
    private var currentEvent: AnthropicSSEEvent?
    private var inputTokens = 0
    private var toolBlocks: [Int: AnthropicToolUseAccumulator] = [:]

    /// Returns `true` when the stream should terminate (`error` with message or `message_stop`).
    mutating func processLine(
        _ line: String,
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) -> Bool {
        if line.hasPrefix("event: ") {
            let rawName = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            currentEvent = AnthropicSSEEvent(rawValue: rawName)
            return false
        }
        guard line.hasPrefix("data: ") else {
            return false
        }
        let data = String(line.dropFirst(6))
        defer { currentEvent = nil }
        guard let event = currentEvent else {
            return false
        }
        return dispatch(event: event, data: data, continuation: continuation)
    }

    private mutating func dispatch(
        event: AnthropicSSEEvent,
        data: String,
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) -> Bool {
        switch event {
        case .messageStart:
            if let tokens = parseInputTokens(data) {
                inputTokens = tokens
            }
        case .contentBlockStart:
            handleBlockStart(data)
        case .contentBlockDelta:
            handleBlockDelta(data, continuation: continuation)
        case .contentBlockStop, .ping:
            break
        case .messageDelta:
            handleMessageDelta(data, continuation: continuation)
        case .error:
            if let msg = parseErrorMessage(data) {
                continuation.yield(ChatStreamChunk(errorMessage: msg))
                continuation.finish()
                return true
            }
        case .messageStop:
            continuation.finish()
            return true
        }
        return false
    }

    private mutating func handleBlockStart(_ data: String) {
        guard
            let raw = data.data(using: .utf8),
            let event = try? JSONDecoder().decode(AnthropicContentBlockStartEvent.self, from: raw) else { return }
        let block = event.contentBlock
        if block.type == "tool_use", let id = block.id, let name = block.name {
            toolBlocks[event.index] = AnthropicToolUseAccumulator(id: id, name: name)
        }
    }

    private mutating func handleBlockDelta(
        _ data: String,
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) {
        guard
            let raw = data.data(using: .utf8),
            let event = try? JSONDecoder().decode(AnthropicContentBlockDeltaEvent.self, from: raw),
            let deltaType = AnthropicDeltaType(rawValue: event.delta.type) else { return }
        switch deltaType {
        case .textDelta:
            if let text = event.delta.text {
                continuation.yield(ChatStreamChunk(deltaContent: text))
            }
        case .thinkingDelta:
            if let thinking = event.delta.thinking {
                continuation.yield(ChatStreamChunk(deltaReasoning: thinking))
            }
        case .inputJSONDelta:
            if let partial = event.delta.partialJson {
                toolBlocks[event.index]?.argumentsJSON += partial
            }
        }
    }

    private func handleMessageDelta(
        _ data: String,
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) {
        guard
            let raw = data.data(using: .utf8),
            let event = try? JSONDecoder().decode(AnthropicMessageDeltaEvent.self, from: raw) else { return }

        if event.delta?.stopReason == "tool_use" {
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

    private func parseInputTokens(_ data: String) -> Int? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicMessageStartEvent.self, from: raw) else { return nil }
        return obj.message?.usage?.inputTokens
    }

    private func parseErrorMessage(_ data: String) -> String? {
        guard
            let raw = data.data(using: .utf8),
            let obj = try? JSONDecoder().decode(AnthropicErrorEvent.self, from: raw) else { return nil }
        return obj.error?.message
    }
}
