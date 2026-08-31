@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - Anthropic Tool Calling Tests

@MainActor
final class AnthropicToolCallingTests: XCTestCase {
    // MARK: - Lifecycle

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeProvider() -> AnthropicProvider {
        AnthropicProvider(
            apiKey: "test-key",
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
    }

    private static let baseURLString = "https://api.anthropic.com/v1"

    private func respond(status: Int = 200, body: String) {
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/messages",
            status: status
        )
        let data = body.data(using: .utf8)
        MockURLProtocol.requestHandler = { _ in (response, data) }
    }

    private func collectChunks(
        from provider: AnthropicProvider,
        request: ChatCompletionRequest
    ) async throws -> [ChatStreamChunk] {
        var chunks: [ChatStreamChunk] = []
        for try await chunk in provider.stream(request) {
            chunks.append(chunk)
        }
        return chunks
    }

    private func captureRequestBodyJSON(
        for request: ChatCompletionRequest
    ) async throws -> [String: JSONValue] {
        let capture = MockURLProtocol.RequestCapture()
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/messages",
            status: 200
        )
        MockURLProtocol.requestHandler = { req in
            capture.request = req
            return (response, """
            event: message_stop
            data: {\"type\":\"message_stop\"}

            """.data(using: .utf8))
        }

        _ = try await collectChunks(from: makeProvider(), request: request)

        let body = try XCTUnwrap(capture.request?.httpBody)
        return try JSONDecoder().decode([String: JSONValue].self, from: body)
    }

    private func makeRequest(tools: [ToolDefinition]? = nil) -> ChatCompletionRequest {
        ChatCompletionRequest(
            model: "claude-sonnet-4-5",
            messages: [ChatMessage(role: "user", content: "What is the weather in SF?")],
            tools: tools
        )
    }

    // MARK: - Tool Use Blocks

    func testParsesToolUseBlock() async throws {
        respond(body: """
        event: message_start
        data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":15,"output_tokens":0}}}

        event: content_block_start
        data: {"type":"content_block_start","index":0,"content_block":{"type":"tool_use","id":"toolu_abc","name":"get_weather","input":{}}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta","partial_json":"{\\"location\\":"}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"input_json_delta","partial_json":"\\"San Francisco\\"}"}}

        event: content_block_stop
        data: {"type":"content_block_stop","index":0}

        event: message_delta
        data: {"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":20}}

        event: message_stop
        data: {"type":"message_stop"}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        let toolChunk = chunks.first { $0.toolCalls != nil }
        XCTAssertNotNil(toolChunk, "Expected a chunk with tool calls")
        XCTAssertEqual(toolChunk?.toolCalls?.count, 1)
        XCTAssertEqual(toolChunk?.toolCalls?.first?.id, "toolu_abc")
        XCTAssertEqual(toolChunk?.toolCalls?.first?.name, "get_weather")
        let args = toolChunk?.toolCalls?.first?.argumentsJSON ?? ""
        XCTAssertTrue(args.contains("San Francisco"), "arguments should contain location")
    }

    func testParsesToolUseMixedWithText() async throws {
        respond(body: """
        event: message_start
        data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":0}}}

        event: content_block_start
        data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Let me check"}}

        event: content_block_stop
        data: {"type":"content_block_stop","index":0}

        event: content_block_start
        data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"toolu_xyz","name":"lookup","input":{}}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{}"}}

        event: content_block_stop
        data: {"type":"content_block_stop","index":1}

        event: message_delta
        data: {"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":10}}

        event: message_stop
        data: {"type":"message_stop"}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertTrue(chunks.contains { $0.deltaContent == "Let me check" })
        XCTAssertNotNil(chunks.first { $0.toolCalls != nil })
    }

    func testAssistantToolUseMapsToToolCalls() async throws {
        respond(body: """
        event: message_start
        data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":0}}}

        event: content_block_start
        data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Checking now."}}

        event: content_block_stop
        data: {"type":"content_block_stop","index":0}

        event: content_block_start
        data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"toolu_123","name":"get_weather","input":{}}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\\"location\\":\\"SF\\"}"}}

        event: content_block_stop
        data: {"type":"content_block_stop","index":1}

        event: message_delta
        data: {"type":"message_delta","delta":{"stop_reason":"tool_use"},"usage":{"output_tokens":10}}

        event: message_stop
        data: {"type":"message_stop"}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        let toolChunk = try XCTUnwrap(chunks.first { $0.toolCalls != nil })

        XCTAssertTrue(chunks.contains { $0.deltaContent == "Checking now." })
        XCTAssertEqual(toolChunk.finishReason, "tool_use")
        XCTAssertEqual(toolChunk.toolCalls?.count, 1)
        XCTAssertEqual(toolChunk.toolCalls?.first?.id, "toolu_123")
        XCTAssertEqual(toolChunk.toolCalls?.first?.name, "get_weather")
        XCTAssertEqual(toolChunk.toolCalls?.first?.argumentsJSON, #"{"location":"SF"}"#)
    }

    func testNormalResponseHasNoToolCalls() async throws {
        respond(body: """
        event: message_start
        data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":0}}}

        event: content_block_start
        data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hello"}}

        event: content_block_stop
        data: {"type":"content_block_stop","index":0}

        event: message_delta
        data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":5}}

        event: message_stop
        data: {"type":"message_stop"}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertTrue(chunks.allSatisfy { $0.toolCalls == nil })
    }

    func testToolsEncodedInAnthropicFormat() async throws {
        let capture = MockURLProtocol.RequestCapture()
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/messages",
            status: 200
        )
        MockURLProtocol.requestHandler = { req in
            capture.request = req
            return (response, """
            event: message_stop
            data: {"type":"message_stop"}

            """.data(using: .utf8))
        }

        let tools = [ToolDefinition(
            name: "get_weather",
            description: "Get weather",
            inputSchema: ["type": "object"]
        )]
        _ = try await collectChunks(from: makeProvider(), request: makeRequest(tools: tools))

        let body = try XCTUnwrap(capture.request?.httpBody)
        let json = try JSONDecoder().decode([String: JSONValue].self, from: body)
        // Anthropic uses "tools" array with "input_schema"
        guard
            case let .array(toolsArr) = json["tools"],
            case let .object(toolObj) = toolsArr.first else
        {
            XCTFail("tools array not found in Anthropic request body")
            return
        }
        XCTAssertEqual(toolObj["name"], .string("get_weather"))
        XCTAssertNotNil(toolObj["input_schema"], "input_schema should be present")
    }

    func testToolResultMessageEncodesCorrectly() async throws {
        let request = ChatCompletionRequest(
            model: "claude-sonnet-4-5",
            messages: [
                ChatMessage(role: "user", content: "Weather?"),
                ChatMessage(
                    role: "tool",
                    content: "Sunny, 72F",
                    toolCallId: "toolu_123",
                    toolName: "get_weather"
                )
            ]
        )

        let json = try await captureRequestBodyJSON(for: request)
        guard
            case let .array(messages) = json["messages"],
            messages.count == 2,
            case let .object(toolResultMessage) = messages[1],
            case let .array(blocks) = toolResultMessage["content"],
            case let .object(block) = blocks.first else
        {
            return XCTFail("Expected Anthropic tool_result message in request body")
        }

        XCTAssertEqual(toolResultMessage["role"], .string("user"))
        XCTAssertEqual(block["type"], .string("tool_result"))
        XCTAssertEqual(block["tool_use_id"], .string("toolu_123"))
        XCTAssertEqual(block["content"], .string("Sunny, 72F"))
    }
}
