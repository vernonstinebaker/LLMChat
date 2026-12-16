import Foundation

// MARK: - Wire Types (Request)

struct GeminiRequestBody: Encodable {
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

struct GeminiContent: Encodable {
    let role: String?
    let parts: [GeminiPart]

    init(role: String?, parts: [GeminiPart]) {
        self.role = role
        self.parts = parts
    }

    init(_ msg: ChatMessage) {
        if msg.role == "tool", let toolCallId = msg.toolCallId {
            role = "user"
            let resultValue: [String: JSONValue] = ["result": .string(msg.content)]
            let responseName = msg.toolName ?? toolCallId
            parts = [GeminiPart(
                functionResponse: GeminiFunctionResponse(
                    name: responseName,
                    response: .object(resultValue)
                )
            )]
        } else if msg.role == "assistant", let tcs = msg.toolCalls, !tcs.isEmpty {
            role = "model"
            parts = tcs.map { tc in
                let argsValue = JSONValue.decodeObject(from: tc.argumentsJSON)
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

struct GeminiInlineDataPart: Encodable {
    let mimeType: String
    let data: String

    enum CodingKeys: String, CodingKey {
        case mimeType = "mime_type"
        case data
    }
}

struct GeminiPart: Encodable {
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

struct GeminiFunctionCallPart: Encodable {
    let name: String
    let args: [String: JSONValue]
}

struct GeminiFunctionResponse: Encodable {
    let name: String
    let response: JSONValue
}

struct GeminiGenerationConfig: Encodable {
    let maxOutputTokens: Int?
    let temperature: Double?
}

struct GeminiThinkingConfig: Encodable {
    let thinkingBudget: Int
}

struct GeminiToolContainer: Encodable {
    let functionDeclarations: [GeminiFunctionDeclaration]
}

struct GeminiFunctionDeclaration: Encodable {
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

struct GeminiStreamResponse: Decodable {
    let candidates: [GeminiCandidate]?
    let usageMetadata: GeminiUsageMetadata?
}

struct GeminiCandidate: Decodable {
    let content: GeminiResponseContent?
    let finishReason: String?
}

struct GeminiResponseContent: Decodable {
    let parts: [GeminiResponsePart]?
    let role: String?
}

struct GeminiResponsePart: Decodable {
    let text: String?
    let thought: Bool?
    let functionCall: GeminiResponseFunctionCall?
}

struct GeminiResponseFunctionCall: Decodable {
    let name: String
    let args: [String: JSONValue]
}

struct GeminiUsageMetadata: Decodable {
    let promptTokenCount: Int
    let candidatesTokenCount: Int
    let totalTokenCount: Int
}

struct GeminiModelListResponse: Decodable {
    struct Entry: Decodable {
        let name: String
    }

    let models: [Entry]
}
