import Foundation

// MARK: - OpenAI-Compatible Provider

/// A `ChatProvider` that speaks the OpenAI `/chat/completions` SSE protocol.
///
/// Compatible with any backend that serves the same wire format
/// (llmserverplus, Ollama's OpenAI mode, LM Studio, etc.).
///
/// `authToken` is immutable after construction so that the type can conform
/// to `Sendable` without locking. Create a new instance when the config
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
        session = ProviderHTTP.makeSession(configuration: sessionConfiguration)
    }

    /// Session defaults for a local or remote OpenAI-compatible server.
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
        let response = try await ProviderHTTP.fetchJSON(
            ModelListResponse.self,
            request: urlRequest,
            session: session,
            mapError: Self.mapTransportError
        )
        return response.data
    }

    public func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        let urlRequest: URLRequest
        do {
            var streamRequest = request
            streamRequest.stream = true
            urlRequest = try makeRequest(for: streamRequest)
        } catch {
            return ProviderHTTP.failedStream(error)
        }
        return ProviderHTTP.openEventStream(
            request: urlRequest,
            session: session,
            mapError: Self.mapTransportError
        ) { bytes, continuation in
            var sse = SSEByteAccumulator()
            var accumulator = ToolCallAccumulator()
            for try await byte in bytes {
                if Task.isCancelled {
                    break
                }
                guard let data = sse.append(byte) else { continue }
                if data == "[DONE]" {
                    continuation.finish()
                    return
                }
                Self.process(data: data, accumulator: &accumulator, continuation: continuation)
            }
            if let trailing = sse.finish(), trailing != "[DONE]" {
                Self.process(data: trailing, accumulator: &accumulator, continuation: continuation)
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

        urlRequest.httpBody = try ProviderHTTP.encodeJSONBody(OpenAIRequestBody(from: request))
        return urlRequest
    }

    // MARK: - SSE Chunk Processing

    private static func process(
        data: String,
        accumulator: inout ToolCallAccumulator,
        continuation: AsyncThrowingStream<ChatStreamChunk, Error>.Continuation
    ) {
        guard let raw = data.data(using: .utf8) else { return }

        if let errorResp = try? JSONDecoder().decode(StreamErrorResponse.self, from: raw) {
            continuation.yield(ChatStreamChunk(errorMessage: errorResp.error.message))
            continuation.finish()
            return
        }

        guard let chunk = try? JSONDecoder().decode(CompletionChunk.self, from: raw) else { return }
        let choice = chunk.choices?.first

        if let toolCallDeltas = choice?.delta?.toolCalls {
            for delta in toolCallDeltas {
                accumulator.update(from: delta)
            }
        }

        let finishReason = choice?.finishReason
        if finishReason == "tool_calls" {
            let calls = accumulator.finalize()
            if !calls.isEmpty {
                continuation.yield(ChatStreamChunk(toolCalls: calls, finishReason: "tool_calls"))
            }
            return
        }

        let delta = choice?.delta
        let usage = chunk.usage.map {
            ChatUsage(
                promptTokens: $0.promptTokens,
                completionTokens: $0.completionTokens,
                totalTokens: $0.totalTokens
            )
        }
        let hasContent = delta?.content != nil || delta?.reasoning != nil || usage != nil
        if hasContent || finishReason != nil {
            continuation.yield(ChatStreamChunk(
                deltaReasoning: delta?.reasoning,
                deltaContent: delta?.content,
                usage: usage,
                finishReason: finishReason
            ))
        }
    }
}
