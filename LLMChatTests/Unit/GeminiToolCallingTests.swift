import XCTest
@testable import LLMChat
import LLMChatKit

// MARK: - Gemini Tool Calling Tests

@MainActor
final class GeminiToolCallingTests: XCTestCase {
    // MARK: - Lifecycle

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private func makeProvider() -> GeminiProvider {
        GeminiProvider(
            apiKey: "test-key",
            sessionConfiguration: MockURLProtocol.makeSessionConfig()
        )
    }

    private static let baseURLString = "https://generativelanguage.googleapis.com/v1beta"

    private func respond(status: Int = 200, body: String) {
        // Gemini model URL includes model name; use prefix match via wildcard logic
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/models/gemini-2.0-flash:streamGenerateContent",
            status: status
        )
        let data = body.data(using: .utf8)
        MockURLProtocol.requestHandler = { _ in (response, data) }
    }

    private func collectChunks(
        from provider: GeminiProvider,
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
            model: "gemini-2.0-flash",
            messages: [ChatMessage(role: "user", content: "What is the weather in SF?")],
            tools: tools
        )
    }

    // MARK: - Function Call Parsing

    func testParsesFunctionCallPart() async throws {
        respond(body: """
            data: {"candidates":[{"content":{"parts":[{"functionCall":{"name":"get_weather","args":{"location":"San Francisco"}}}],"role":"model"},"finishReason":"FUNCTION_CALL"}]}

            """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        let toolChunk = chunks.first { $0.toolCalls != nil }
        XCTAssertNotNil(toolChunk, "Expected a chunk with tool calls")
        XCTAssertEqual(toolChunk?.toolCalls?.count, 1)
        XCTAssertEqual(toolChunk?.toolCalls?.first?.name, "get_weather")
        let args = toolChunk?.toolCalls?.first?.argumentsJSON ?? ""
        XCTAssertTrue(args.contains("San Francisco"))
        XCTAssertEqual(toolChunk?.finishReason, "FUNCTION_CALL")
    }

    func testNormalResponseHasNoToolCalls() async throws {
        respond(body: """
            data: {"candidates":[{"content":{"parts":[{"text":"Hello"}],"role":"model"},"finishReason":"STOP"}]}

            """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertTrue(chunks.allSatisfy { $0.toolCalls == nil })
        XCTAssertTrue(chunks.contains { $0.deltaContent == "Hello" })
    }

    func testToolsEncodedInGeminiFormat() async throws {
        let capture = MockURLProtocol.RequestCapture()
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/models/gemini-2.0-flash:streamGenerateContent",
            status: 200
        )
        MockURLProtocol.requestHandler = { req in
            capture.request = req
            return (response, "data: {}\n".data(using: .utf8))
        }

        let tools = [ToolDefinition(
            name: "get_weather",
            description: "Get weather",
            inputSchema: ["type": "object"]
        )]
        _ = try await collectChunks(from: makeProvider(), request: makeRequest(tools: tools))

        let body = try XCTUnwrap(capture.request?.httpBody)
        let json = try JSONDecoder().decode([String: JSONValue].self, from: body)
        // Gemini uses "tools" with "functionDeclarations"
        guard case .array(let toolsArr) = json["tools"],
              case .object(let toolObj) = toolsArr.first,
              case .array(let decls) = toolObj["functionDeclarations"],
              case .object(let decl) = decls.first else {
            XCTFail("functionDeclarations not found in Gemini request body")
            return
        }
        XCTAssertEqual(decl["name"], .string("get_weather"))
        XCTAssertNotNil(decl["parameters"])
    }
}
