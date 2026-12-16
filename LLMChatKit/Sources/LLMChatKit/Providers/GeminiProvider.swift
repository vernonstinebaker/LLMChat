import Foundation

// MARK: - Gemini Provider

/// A `ChatProvider` that speaks the Google Gemini `streamGenerateContent` API over SSE.
///
/// Model name is embedded in the URL path; the API key is appended as a
/// query parameter.  Supports both plain text, extended-thinking (`thought`)
/// parts, and function calls (`functionCall`) from the response.
public final class GeminiProvider: ChatProvider, @unchecked Sendable {
    // MARK: - Public API

    public static let defaultBaseURL = URL(string: "https://generativelanguage.googleapis.com/v1beta")!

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
        let (data, response) = try await session.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw ProviderError.httpError(
                statusCode: (response as? HTTPURLResponse)?.statusCode ?? -1,
                message: String(data: data, encoding: .utf8) ?? ""
            )
        }
        return try JSONDecoder().decode(GeminiModelListResponse.self, from: data).models.map {
            ModelInfo(id: $0.name, ownedBy: "google")
        }
    }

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
                        if Task.isCancelled {
                            break
                        }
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
        let candidate = response.candidates?.first
        let finishReason = candidate?.finishReason

        if let parts = candidate?.content?.parts {
            var functionCalls: [ToolCall] = []
            var callIndex = 0

            for part in parts {
                if let fc = part.functionCall {
                    // Encode args back to JSON string
                    let argsJSON = (try? JSONEncoder().encode(fc.args)).flatMap {
                        String(data: $0, encoding: .utf8)
                    } ?? "{}"
                    functionCalls.append(ToolCall(
                        id: "gemini_call_\(callIndex)",
                        name: fc.name,
                        argumentsJSON: argsJSON
                    ))
                    callIndex += 1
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
    let tools: [GeminiToolContainer]?

    init(from request: ChatCompletionRequest) {
        let systemPrompt = request.messages.first { $0.role == "system" }?.content
        systemInstruction = systemPrompt.map {
            GeminiContent(role: nil, parts: [GeminiPart(text: $0)])
        }
        contents = request.messages
            .filter { $0.role != "system" }
            .map(GeminiContent.init)
        generationConfig = GeminiGenerationConfig(
            maxOutputTokens: request.maxTokens,
            temperature: request.temperature
        )
        thinkingConfig = request.includeReasoning == true
            ? GeminiThinkingConfig(thinkingBudget: 10000)
            : nil
        if let t = request.tools, !t.isEmpty {
            tools = [GeminiToolContainer(functionDeclarations: t.map(GeminiFunctionDeclaration.init))]
        } else {
            tools = nil
        }
    }
}

private struct GeminiContent: Encodable {
    let role: String?
    let parts: [GeminiPart]

    init(role: String?, parts: [GeminiPart]) {
        self.role = role
        self.parts = parts
    }

    init(_ msg: ChatMessage) {
        if msg.role == "tool", let toolCallId = msg.toolCallId {
            role = "user"
            // Tool result → functionResponse part
            let resultValue: [String: JSONValue] = ["result": .string(msg.content)]
            // Use toolName if available, fall back to toolCallId for Gemini compatibility
            let responseName = msg.toolName ?? toolCallId
            parts = [GeminiPart(
                functionResponse: GeminiFunctionResponse(
                    name: responseName,
                    response: .object(resultValue)
                )
            )]
        } else if msg.role == "assistant", let tcs = msg.toolCalls, !tcs.isEmpty {
            role = "model"
            // Assistant function call echo (needed for multi-turn)
            parts = tcs.map { tc in
                let argsValue = JSONValue.parseObject(from: tc.argumentsJSON)
                return GeminiPart(functionCall: GeminiFunctionCallPart(name: tc.name, args: argsValue))
            }
        } else if let attachments = msg.attachments, !attachments.isEmpty {
            role = msg.role == "assistant" ? "model" : msg.role
            var imageParts = attachments.map { attachment in
                GeminiPart(inlineData: GeminiInlineDataPart(
                    mimeType: attachment.mediaType.rawValue,
                    data: attachment.base64
                ))
            }
            imageParts.append(GeminiPart(text: msg.content))
            parts = imageParts
        } else {
            role = msg.role == "assistant" ? "model" : msg.role
            parts = [GeminiPart(text: msg.content)]
        }
    }
}

private struct GeminiInlineDataPart: Encodable {
    let mimeType: String
    let data: String

    enum CodingKeys: String, CodingKey {
        case mimeType = "mime_type"
        case data
    }
}

private struct GeminiPart: Encodable {
    var text: String?
    var functionCall: GeminiFunctionCallPart?
    var functionResponse: GeminiFunctionResponse?
    var inlineData: GeminiInlineDataPart?

    init(text: String) {
        self.text = text
    }

    init(functionCall: GeminiFunctionCallPart) {
        self.functionCall = functionCall
    }

    init(functionResponse: GeminiFunctionResponse) {
        self.functionResponse = functionResponse
    }

    init(inlineData: GeminiInlineDataPart) {
        self.inlineData = inlineData
    }

    enum CodingKeys: String, CodingKey {
        case text
        case functionCall
        case functionResponse
        case inlineData = "inline_data"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(text, forKey: .text)
        try container.encodeIfPresent(functionCall, forKey: .functionCall)
        try container.encodeIfPresent(functionResponse, forKey: .functionResponse)
        try container.encodeIfPresent(inlineData, forKey: .inlineData)
    }
}

private struct GeminiFunctionCallPart: Encodable {
    let name: String
    let args: [String: JSONValue]
}

private struct GeminiFunctionResponse: Encodable {
    let name: String
    let response: JSONValue
}

private struct GeminiGenerationConfig: Encodable {
    let maxOutputTokens: Int?
    let temperature: Double?
}

private struct GeminiThinkingConfig: Encodable {
    let thinkingBudget: Int
}

private struct GeminiToolContainer: Encodable {
    let functionDeclarations: [GeminiFunctionDeclaration]
}

private struct GeminiFunctionDeclaration: Encodable {
    let name: String
    let description: String
    let parameters: [String: JSONValue]

    init(_ def: ToolDefinition) {
        name = def.name
        description = def.description
        parameters = def.inputSchema
    }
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
    let functionCall: GeminiResponseFunctionCall?
}

private struct GeminiResponseFunctionCall: Decodable {
    let name: String
    let args: [String: JSONValue]
}

private struct GeminiUsageMetadata: Decodable {
    let promptTokenCount: Int
    let candidatesTokenCount: Int
    let totalTokenCount: Int
}

// MARK: - JSONValue Helper

private extension JSONValue {
    static func parseObject(from jsonString: String) -> [String: JSONValue] {
        guard
            let data = jsonString.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(JSONValue.self, from: data),
            case let .object(obj) = decoded else { return [:] }
        return obj
    }
}

// MARK: - Model List Response

private struct GeminiModelListResponse: Decodable {
    struct Entry: Decodable {
        let name: String
    }

    let models: [Entry]
}
