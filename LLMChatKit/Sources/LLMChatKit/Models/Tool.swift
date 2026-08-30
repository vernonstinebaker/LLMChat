import Foundation

// MARK: - Tool Definition

/// Defines a tool (function) that can be called by the LLM.
///
/// Providers translate this into their own wire format:
/// - OpenAI: `{"type":"function","function":{…}}`
/// - Anthropic: `{"name":…,"input_schema":{…}}`
/// - Gemini: `{"functionDeclarations":[{…}]}`
public struct ToolDefinition: Codable, Hashable, Sendable, Equatable, Identifiable {
    /// The tool's unique name, used when submitting results.
    public let name: String
    /// Human-readable description of what the tool does.
    public let description: String

    /// Identifiable conformance keyed on the tool name (unique per server).
    public var id: String {
        name
    }

    /// JSON Schema describing the input parameters.
    public let inputSchema: [String: JSONValue]

    public init(
        name: String,
        description: String,
        inputSchema: [String: JSONValue] = [:]
    ) {
        self.name = name
        self.description = description
        self.inputSchema = inputSchema
    }
}

// MARK: - Tool Call

/// A tool invocation requested by the LLM during a streaming response.
///
/// After executing the tool, submit the result back to the LLM as a
/// provider-specific tool result message.
public struct ToolCall: Codable, Hashable, Sendable, Equatable {
    /// Provider-assigned identifier used when submitting tool results.
    public let id: String
    /// The name of the tool to invoke.
    public let name: String
    /// The call arguments as a JSON-encoded string.
    public let argumentsJSON: String

    public init(id: String, name: String, argumentsJSON: String) {
        self.id = id
        self.name = name
        self.argumentsJSON = argumentsJSON
    }
}
