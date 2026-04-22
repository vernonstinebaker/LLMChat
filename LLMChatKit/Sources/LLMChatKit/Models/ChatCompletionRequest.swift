import Foundation

/// Request payload for the OpenAI `/chat/completions` API.
public struct ChatCompletionRequest: Codable, Sendable {
    public var model: String
    public var messages: [ChatMessage]
    public var maxTokens: Int?
    public var temperature: Double?
    public var stream: Bool?
    public var includeReasoning: Bool?
    /// Tools the model may call.  Passed to providers that support tool calling.
    public var tools: [ToolDefinition]?
    /// Controls which tool (if any) is called.  Defaults to `"auto"` when tools are present.
    public var toolChoice: String?

    enum CodingKeys: String, CodingKey {
        case model, messages, stream, temperature, tools
        case maxTokens = "max_tokens"
        case includeReasoning = "include_reasoning"
        case toolChoice = "tool_choice"
    }

    public init(
        model: String,
        messages: [ChatMessage],
        maxTokens: Int? = nil,
        temperature: Double? = nil,
        stream: Bool? = nil,
        includeReasoning: Bool? = nil,
        tools: [ToolDefinition]? = nil,
        toolChoice: String? = nil
    ) {
        self.model = model
        self.messages = messages
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.stream = stream
        self.includeReasoning = includeReasoning
        self.tools = tools
        self.toolChoice = toolChoice
    }
}
