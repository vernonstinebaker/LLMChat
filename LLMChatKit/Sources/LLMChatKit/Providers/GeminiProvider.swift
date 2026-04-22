import Foundation

// MARK: - Gemini Provider

/// A `ChatProvider` that speaks the Google Gemini `streamGenerateContent` API over SSE.
///
/// Model name is embedded in the URL path; the API key is appended as a
/// query parameter.  Supports both plain text and extended-thinking (`thought`)
/// parts from the response.
public final class GeminiProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    // swiftlint:disable:next force_unwrapping
    public static let defaultBaseURL = URL(string: "https://generativelanguage.googleapis.com/v1beta")!

    /// Hardcoded model list shown when the provider is selected.
    public static let knownModels: [ModelInfo] = [
        ModelInfo(id: "gemini-2.5-pro-preview-05-06", ownedBy: "google"),
        ModelInfo(id: "gemini-2.5-flash-preview-05-20", ownedBy: "google"),
        ModelInfo(id: "gemini-2.0-flash", ownedBy: "google"),
        ModelInfo(id: "gemini-1.5-pro", ownedBy: "google"),
        ModelInfo(id: "gemini-1.5-flash", ownedBy: "google")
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

                    for try await line in bytes.lines {
                        if Task.isCancelled { break }
                        guard line.hasPrefix("data: ") else { continue }
                        let data = String(line.dropFirst(6))
                        guard !data.isEmpty else { continue }
                        Self.parseChunks(from: data).forEach { continuation.yield($0) }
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
        // Strip a leading "models/" prefix if the user copied the full resource name.
        let modelName = request.model.hasPrefix("models/")
            ? String(request.model.dropFirst("models/".count))
            : request.model

        var components = URLComponents(
            url: baseURL.appendingPathComponent("models/\(modelName):streamGenerateContent"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(name: "alt", value: "sse"),
            URLQueryItem(name: "key", value: apiKey)
        ]

        guard let url = components?.url else {
            throw ProviderError.invalidURL
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")

        let body = GeminiRequestBody(from: request)
        do {
            urlRequest.httpBody = try JSONEncoder().encode(body)
        } catch {
            throw ProviderError.encodingError(error)
        }
        return urlRequest
    }

    // MARK: - Private: SSE Parser

    private static func parseChunks(from data: String) -> [ChatStreamChunk] {
        guard
            let raw = data.data(using: .utf8),
            let response = try? JSONDecoder().decode(GeminiStreamResponse.self, from: raw) else { return [] }

        var chunks: [ChatStreamChunk] = []

        if let parts = response.candidates?.first?.content?.parts {
            for part in parts {
                if part.thought == true, let text = part.text, !text.isEmpty {
                    chunks.append(ChatStreamChunk(deltaReasoning: text))
                } else if let text = part.text, !text.isEmpty {
                    chunks.append(ChatStreamChunk(deltaContent: text))
                }
            }
        }

        if let meta = response.usageMetadata {
            let usage = ChatUsage(
                promptTokens: meta.promptTokenCount,
                completionTokens: meta.candidatesTokenCount,
                totalTokens: meta.totalTokenCount
            )
            chunks.append(ChatStreamChunk(usage: usage))
        }

        return chunks
    }
}

// MARK: - Wire Types (Request)

private struct GeminiRequestBody: Encodable {
    let systemInstruction: GeminiContent?
    let contents: [GeminiContent]
    let generationConfig: GeminiGenerationConfig
    let thinkingConfig: GeminiThinkingConfig?

    init(from request: ChatCompletionRequest) {
        let systemPrompt = request.messages.first { $0.role == "system" }?.content
        systemInstruction = systemPrompt.map {
            GeminiContent(role: nil, parts: [GeminiPart(text: $0)])
        }
        contents = request.messages
            .filter { $0.role != "system" }
            .map { msg in
                let role = msg.role == "assistant" ? "model" : msg.role
                return GeminiContent(role: role, parts: [GeminiPart(text: msg.content)])
            }
        generationConfig = GeminiGenerationConfig(
            maxOutputTokens: request.maxTokens,
            temperature: request.temperature
        )
        thinkingConfig = request.includeReasoning == true
            ? GeminiThinkingConfig(thinkingBudget: 10000)
            : nil
    }
}

private struct GeminiContent: Encodable {
    let role: String?
    let parts: [GeminiPart]
}

private struct GeminiPart: Encodable {
    let text: String
}

private struct GeminiGenerationConfig: Encodable {
    let maxOutputTokens: Int?
    let temperature: Double?
}

private struct GeminiThinkingConfig: Encodable {
    let thinkingBudget: Int
}

// MARK: - Wire Types (Response)

private struct GeminiStreamResponse: Decodable {
    let candidates: [GeminiCandidate]?
    let usageMetadata: GeminiUsageMetadata?
}

private struct GeminiCandidate: Decodable {
    let content: GeminiResponseContent?
    let finishReason: String?
}

private struct GeminiResponseContent: Decodable {
    let parts: [GeminiResponsePart]?
    let role: String?
}

private struct GeminiResponsePart: Decodable {
    let text: String?
    let thought: Bool?
}

private struct GeminiUsageMetadata: Decodable {
    let promptTokenCount: Int
    let candidatesTokenCount: Int
    let totalTokenCount: Int
}
