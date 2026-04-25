@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - OpenAI Tool Calling Tests

@MainActor
final class OpenAIToolCallingTests: XCTestCase {
    // MARK: - Lifecycle

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeProvider() -> OpenAICompatibleProvider {
        OpenAICompatibleProvider(
            baseURL: URL(string: "http://localhost:5801")!, // swiftlint:disable:this force_unwrapping
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
    }

    private static let baseURLString = "http://localhost:5801"

    private func respond(status: Int = 200, body: String) {
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/chat/completions",
            status: status
        )
        let data = body.data(using: .utf8)
        MockURLProtocol.requestHandler = { _ in (response, data) }
    }

    private func collectChunks(
        from provider: OpenAICompatibleProvider,
        request: ChatCompletionRequest
    ) async throws -> [ChatStreamChunk] {
        var chunks: [ChatStreamChunk] = []
        for try await chunk in provider.stream(request) {
            chunks.append(chunk)
        }
        return chunks
    }

    private func makeRequest(tools: [ToolDefinition]? = nil) -> ChatCompletionRequest {
        ChatCompletionRequest(
            model: "gpt-4o",
            messages: [ChatMessage(role: "user", content: "What is the weather in SF?")],
            tools: tools
        )
    }

    // MARK: - Tool Call Accumulation

    func testAccumulatesStreamingToolCallsAndYieldsWhenComplete() async throws {
        respond(body: """
        data: {"choices":[{"delta":{"role":"assistant","tool_calls":[{"index":0,"id":"call_abc","type":"function","function":{"name":"get_weather","arguments":""}}]},"finish_reason":null}]}

        data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\\"loc"}}]},"finish_reason":null}]}

        data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"ation\\":\\"SF\\"}"}}]},"finish_reason":null}]}

        data: {"choices":[{"delta":{},"finish_reason":"tool_calls"}]}

        data: [DONE]
        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        let toolChunk = chunks.first { $0.toolCalls != nil }
        XCTAssertNotNil(toolChunk, "Expected a chunk with tool calls")
        let tcs = toolChunk?.toolCalls
        XCTAssertEqual(tcs?.count, 1)
        XCTAssertEqual(tcs?.first?.id, "call_abc")
        XCTAssertEqual(tcs?.first?.name, "get_weather")
        XCTAssertEqual(tcs?.first?.argumentsJSON, #"{"location":"SF"}"#)
        XCTAssertEqual(toolChunk?.finishReason, "tool_calls")
    }

    func testAccumulatesMultipleToolCalls() async throws {
        respond(body: """
        data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"c1","type":"function","function":{"name":"foo","arguments":""}},{"index":1,"id":"c2","type":"function","function":{"name":"bar","arguments":""}}]},"finish_reason":null}]}

        data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{}"}},{"index":1,"function":{"arguments":"{}"}}]},"finish_reason":null}]}

        data: {"choices":[{"delta":{},"finish_reason":"tool_calls"}]}

        data: [DONE]
        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        let tcs = chunks.compactMap(\.toolCalls).first
        XCTAssertEqual(tcs?.count, 2)
        XCTAssertEqual(tcs?[0].name, "foo")
        XCTAssertEqual(tcs?[1].name, "bar")
    }

    func testNoToolCallsYieldedForNormalResponse() async throws {
        respond(body: """
        data: {"choices":[{"delta":{"content":"Hello"},"finish_reason":null}]}

        data: {"choices":[{"delta":{},"finish_reason":"stop"}]}

        data: [DONE]
        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertTrue(chunks.allSatisfy { $0.toolCalls == nil })
        XCTAssertTrue(chunks.contains { $0.deltaContent == "Hello" })
    }

    func testToolsEncodedInRequest() async throws {
        let capture = MockURLProtocol.RequestCapture()
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/chat/completions",
            status: 200
        )
        MockURLProtocol.requestHandler = { req in
            capture.request = req
            return (response, "data: [DONE]\n".data(using: .utf8))
        }

        let tools = [ToolDefinition(
            name: "get_weather",
            description: "Get weather",
            inputSchema: ["type": "object"]
        )]
        let request = makeRequest(tools: tools)
        _ = try await collectChunks(from: makeProvider(), request: request)

        let body = try XCTUnwrap(capture.request?.httpBody)
        let json = try JSONDecoder().decode([String: JSONValue].self, from: body)
        let toolsValue = json["tools"]
        XCTAssertNotNil(toolsValue, "tools should be present in request body")
    }

    func testIncludeReasoningEncodedInRequest() async throws {
        let capture = MockURLProtocol.RequestCapture()
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/chat/completions",
            status: 200
        )
        MockURLProtocol.requestHandler = { req in
            capture.request = req
            return (response, "data: [DONE]\n".data(using: .utf8))
        }

        let request = ChatCompletionRequest(
            model: "gpt-4o",
            messages: [ChatMessage(role: "user", content: "Hello")],
            includeReasoning: true
        )
        _ = try await collectChunks(from: makeProvider(), request: request)

        let body = try XCTUnwrap(capture.request?.httpBody)
        let json = try JSONDecoder().decode([String: JSONValue].self, from: body)
        XCTAssertEqual(json["include_reasoning"], .bool(true))
    }

    // MARK: - Tool result message encoding

    func testToolResultMessageEncodesCorrectly() throws {
        var msg = ChatMessage(role: "tool", content: "Sunny, 72°F")
        msg.toolCallId = "call_abc"
        let data = try JSONEncoder().encode(msg)
        let json = try JSONDecoder().decode([String: JSONValue].self, from: data)
        XCTAssertEqual(json["role"], .string("tool"))
        XCTAssertEqual(json["content"], .string("Sunny, 72°F"))
        XCTAssertEqual(json["tool_call_id"], .string("call_abc"))
    }

    func testAssistantToolCallMessageEncodesCorrectly() throws {
        var msg = ChatMessage(role: "assistant", content: "")
        msg.toolCalls = [ToolCall(id: "call_1", name: "get_weather", argumentsJSON: #"{"location":"SF"}"#)]
        let data = try JSONEncoder().encode(msg)
        let json = try JSONDecoder().decode([String: JSONValue].self, from: data)
        XCTAssertEqual(json["role"], .string("assistant"))
        // content should be null
        XCTAssertEqual(json["content"], .null)
        XCTAssertNotNil(json["tool_calls"])
    }
}
