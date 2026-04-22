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
    private let encoder: JSONEncoder

    public init(
        baseURL: URL,
        authToken: String? = nil,
        sessionConfiguration: URLSessionConfiguration? = nil
    ) {
        self.baseURL = baseURL
        self.authToken = authToken

        let config = sessionConfiguration ?? {
            let c = URLSessionConfiguration.default
            c.timeoutIntervalForRequest = 30
            c.timeoutIntervalForResource = 300
            return c
        }()
        session = URLSession(configuration: config)

        encoder = JSONEncoder()
    }

    // MARK: - ChatProvider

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

                    for try await byte in bytes {
                        if Task.isCancelled { break }

                        if byte == UInt8(ascii: "\n") {
                            if let line = String(bytes: byteBuffer, encoding: .utf8) {
                                lineBuffer = line
                            }
                            byteBuffer = []

                            if lineBuffer.isEmpty {
                                // SSE event boundary
                                if sseBuffer.hasPrefix("data: ") {
                                    let data = String(sseBuffer.dropFirst(6))
                                    sseBuffer = ""
                                    if data == "[DONE]" {
                                        continuation.finish()
                                        return
                                    }
                                    if let chunk = Self.parse(data: data) {
                                        continuation.yield(chunk)
                                        if chunk.errorMessage != nil {
                                            continuation.finish()
                                            return
                                        }
                                    }
                                }
                                sseBuffer = ""
                            } else {
                                sseBuffer = lineBuffer
                                lineBuffer = ""
                            }
                        } else {
                            byteBuffer.append(byte)
                        }
                    }

                    // Flush any remaining bytes
                    if !byteBuffer.isEmpty, let line = String(bytes: byteBuffer, encoding: .utf8) {
                        sseBuffer = line
                    }
                    if sseBuffer.hasPrefix("data: ") {
                        let data = String(sseBuffer.dropFirst(6))
                        if data != "[DONE]", let chunk = Self.parse(data: data) {
                            continuation.yield(chunk)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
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

        do {
            urlRequest.httpBody = try encoder.encode(request)
        } catch {
            throw ProviderError.encodingError(error)
        }

        return urlRequest
    }

    // MARK: - SSE Chunk Parsing

    private static func parse(data: String) -> ChatStreamChunk? {
        guard let raw = data.data(using: .utf8) else { return nil }

        // Check for a server-level error object first
        if let errorResp = try? JSONDecoder().decode(StreamErrorResponse.self, from: raw) {
            return ChatStreamChunk(errorMessage: errorResp.error.message)
        }

        // Regular completion chunk
        if let chunk = try? JSONDecoder().decode(CompletionChunk.self, from: raw) {
            let delta = chunk.choices?.first?.delta
            var usage: ChatUsage?
            if let raw = chunk.usage {
                usage = ChatUsage(
                    promptTokens: raw.promptTokens,
                    completionTokens: raw.completionTokens,
                    totalTokens: raw.totalTokens
                )
            }
            return ChatStreamChunk(
                deltaReasoning: delta?.reasoning,
                deltaContent: delta?.content,
                usage: usage
            )
        }

        return nil
    }
}

// MARK: - Provider Errors

public enum ProviderError: LocalizedError, Sendable {
    case invalidURL
    case noConnection
    case httpError(statusCode: Int, message: String)
    case encodingError(Error)
    case networkError(Error)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid server URL"
        case .noConnection: "Cannot connect to server"
        case let .httpError(code, msg): "HTTP \(code): \(msg)"
        case let .encodingError(err): "Encoding error: \(err.localizedDescription)"
        case let .networkError(err): "Network error: \(err.localizedDescription)"
        }
    }
}

// MARK: - Private Decodable Types (wire format)

private struct CompletionChunk: Decodable {
    let choices: [ChunkChoice]?
    let usage: RawUsage?
}

private struct ChunkChoice: Decodable {
    let delta: ChunkDelta?
}

private struct ChunkDelta: Decodable {
    let content: String?
    let reasoning: String?

    enum CodingKeys: String, CodingKey {
        case content
        case reasoning = "reasoning_content"
    }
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
