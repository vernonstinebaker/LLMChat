import Foundation

// MARK: - Gemini Provider

/// A `ChatProvider` that speaks the Google Gemini `streamGenerateContent` API over SSE.
///
/// Model name is embedded in the URL path; the API key is appended as a
/// query parameter. Supports plain text, extended-thinking (`thought`)
/// parts, and function calls (`functionCall`) from the response.
public final class GeminiProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    public static let defaultBaseURL: URL = {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta") else {
            fatalError("Invalid hardcoded Gemini base URL")
        }
        return url
    }()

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
        session = ProviderHTTP.makeSession(
            configuration: sessionConfiguration,
            firstByteTimeout: 30,
            totalTimeout: 300
        )
    }

    /// Live model catalog from `GET /v1beta/models`.
    public func fetchModels() async throws -> [ModelInfo] {
        guard
            var components = URLComponents(
                url: baseURL.appendingPathComponent("models"),
                resolvingAgainstBaseURL: false
            ) else
        {
            throw ProviderError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "pageSize", value: "200")]
        guard let url = components.url else {
            throw ProviderError.invalidURL
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        let response = try await ProviderHTTP.fetchJSON(
            GeminiModelListResponse.self,
            request: urlRequest,
            session: session
        )
        return response.models.map { ModelInfo(id: $0.name, ownedBy: "google") }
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
            for try await line in bytes.lines {
                if Task.isCancelled {
                    break
                }
                guard line.hasPrefix("data: ") else { continue }
                let data = String(line.dropFirst(6))
                guard !data.isEmpty else { continue }
                for chunk in Self.parseChunks(from: data) {
                    continuation.yield(chunk)
                }
            }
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
        urlRequest.httpBody = try ProviderHTTP.encodeJSONBody(GeminiRequestBody(from: request))
        return urlRequest
    }

    // MARK: - Private: SSE Parser

    private static func parseChunks(from data: String) -> [ChatStreamChunk] {
        guard
            let raw = data.data(using: .utf8),
            let response = try? JSONDecoder().decode(GeminiStreamResponse.self, from: raw) else { return [] }

        var chunks: [ChatStreamChunk] = []
        let candidate = response.candidates?.first
        let finishReason = candidate?.finishReason

        if let parts = candidate?.content?.parts {
            chunks.append(contentsOf: parsePartChunks(parts: parts, finishReason: finishReason))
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

    private static func parsePartChunks(
        parts: [GeminiResponsePart],
        finishReason: String?
    ) -> [ChatStreamChunk] {
        var chunks: [ChatStreamChunk] = []
        var functionCalls: [ToolCall] = []

        for part in parts {
            if let fc = part.functionCall {
                let argsJSON = (try? JSONEncoder().encode(fc.args)).flatMap {
                    String(data: $0, encoding: .utf8)
                } ?? "{}"
                functionCalls.append(ToolCall(
                    id: "gemini_call_\(functionCalls.count)",
                    name: fc.name,
                    argumentsJSON: argsJSON
                ))
            } else if part.thought == true, let text = part.text, !text.isEmpty {
                chunks.append(ChatStreamChunk(deltaReasoning: text))
            } else if let text = part.text, !text.isEmpty {
                chunks.append(ChatStreamChunk(deltaContent: text))
            }
        }

        if !functionCalls.isEmpty {
            chunks.append(ChatStreamChunk(toolCalls: functionCalls, finishReason: finishReason))
        } else if finishReason == "STOP" {
            chunks.append(ChatStreamChunk(finishReason: "stop"))
        }

        return chunks
    }
}
