import XCTest
@testable import LLMChatKit

// MARK: - Tool Model Tests

final class ToolTests: XCTestCase {
    // MARK: - ToolDefinition

    func testToolDefinitionEncoding() throws {
        let tool = ToolDefinition(
            name: "get_weather",
            description: "Get the current weather for a location",
            inputSchema: [
                "type": "object",
                "properties": .object([
                    "location": .object([
                        "type": "string",
                        "description": "The city name"
                    ])
                ]),
                "required": ["location"]
            ]
        )
        XCTAssertEqual(tool.name, "get_weather")
        XCTAssertEqual(tool.description, "Get the current weather for a location")
        XCTAssertEqual(tool.inputSchema["type"], .string("object"))
    }

    func testToolDefinitionDefaultInputSchema() {
        let tool = ToolDefinition(name: "no_args", description: "Takes no arguments")
        XCTAssertTrue(tool.inputSchema.isEmpty)
    }

    func testToolDefinitionCodableRoundTrip() throws {
        let tool = ToolDefinition(
            name: "echo",
            description: "Echoes input",
            inputSchema: ["type": "object", "properties": .object([:])]
        )
        let data = try JSONEncoder().encode(tool)
        let decoded = try JSONDecoder().decode(ToolDefinition.self, from: data)
        XCTAssertEqual(tool, decoded)
    }

    func testToolDefinitionEquality() {
        let a = ToolDefinition(name: "foo", description: "bar")
        let b = ToolDefinition(name: "foo", description: "bar")
        let c = ToolDefinition(name: "baz", description: "bar")
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - ToolCall

    func testToolCallProperties() {
        let tc = ToolCall(id: "call_123", name: "get_weather", argumentsJSON: #"{"location":"SF"}"#)
        XCTAssertEqual(tc.id, "call_123")
        XCTAssertEqual(tc.name, "get_weather")
        XCTAssertEqual(tc.argumentsJSON, #"{"location":"SF"}"#)
    }

    func testToolCallCodableRoundTrip() throws {
        let tc = ToolCall(id: "call_abc", name: "lookup", argumentsJSON: #"{"query":"swift"}"#)
        let data = try JSONEncoder().encode(tc)
        let decoded = try JSONDecoder().decode(ToolCall.self, from: data)
        XCTAssertEqual(tc, decoded)
    }

    func testToolCallEquality() {
        let a = ToolCall(id: "x", name: "foo", argumentsJSON: "{}")
        let b = ToolCall(id: "x", name: "foo", argumentsJSON: "{}")
        let c = ToolCall(id: "y", name: "foo", argumentsJSON: "{}")
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}
