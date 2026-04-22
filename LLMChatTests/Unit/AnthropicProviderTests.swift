import XCTest
@testable import LLMChat
import LLMChatKit

// MARK: - AnthropicProvider Unit Tests

@MainActor
final class AnthropicProviderTests: XCTestCase {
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

    private func makeRequest(model: String = "claude-opus-4-5") -> ChatCompletionRequest {
        ChatCompletionRequest(
            model: model,
            messages: [ChatMessage(role: "user", content: "Hello")]
        )
    }

    // MARK: - Text Content

    func testStreamYieldsTextContent() async throws {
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
        XCTAssertTrue(chunks.contains { $0.deltaContent == "Hello" })
    }

    // MARK: - Reasoning (thinking_delta)

    func testStreamYieldsReasoningContent() async throws {
        respond(body: """
            event: message_start
            data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":0}}}

            event: content_block_start
            data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}

            event: content_block_delta
            data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Let me think"}}

            event: content_block_stop
            data: {"type":"content_block_stop","index":0}

            event: content_block_start
            data: {"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}

            event: content_block_delta
            data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"42"}}

            event: content_block_stop
            data: {"type":"content_block_stop","index":1}

            event: message_delta
            data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":20}}

            event: message_stop
            data: {"type":"message_stop"}

            """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertTrue(chunks.contains { $0.deltaReasoning == "Let me think" })
        XCTAssertTrue(chunks.contains { $0.deltaContent == "42" })
    }

    // MARK: - Usage Accumulation

    func testStreamYieldsUsageCombiningInputAndOutput() async throws {
        respond(body: """
            event: message_start
            data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":10,"output_tokens":0}}}

            event: content_block_delta
            data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hi"}}

            event: message_delta
            data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":5}}

            event: message_stop
            data: {"type":"message_stop"}

            """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        let usageChunk = chunks.first { $0.usage != nil }
        XCTAssertNotNil(usageChunk)
        XCTAssertEqual(usageChunk?.usage?.promptTokens, 10)
        XCTAssertEqual(usageChunk?.usage?.completionTokens, 5)
        XCTAssertEqual(usageChunk?.usage?.totalTokens, 15)
    }

    // MARK: - HTTP Error

    func testHTTPErrorThrows() async {
        respond(status: 401, body: """
            {"type":"error","error":{"type":"authentication_error","message":"Invalid API key"}}
            """)

        do {
            _ = try await collectChunks(from: makeProvider(), request: makeRequest())
            XCTFail("Expected ProviderError.httpError to be thrown")
        } catch let error as ProviderError {
            if case let .httpError(code, _) = error {
                XCTAssertEqual(code, 401)
            } else {
                XCTFail("Expected httpError, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Request Headers

    func testRequestContainsAPIKeyAndVersionHeaders() async throws {
        respond(body: """
            event: message_stop
            data: {"type":"message_stop"}

            """)

        let capture = MockURLProtocol.RequestCapture()
        let existingHandler = MockURLProtocol.requestHandler
        MockURLProtocol.requestHandler = { request in
            capture.request = request
            return try existingHandler!(request) // swiftlint:disable:this force_unwrapping
        }

        _ = try? await collectChunks(from: makeProvider(), request: makeRequest())

        XCTAssertEqual(capture.request?.value(forHTTPHeaderField: "x-api-key"), "test-key")
        XCTAssertNotNil(capture.request?.value(forHTTPHeaderField: "anthropic-version"))
    }

    // MARK: - Known Models

    func testKnownModelsIsNonEmpty() {
        XCTAssertFalse(AnthropicProvider.knownModels.isEmpty)
        XCTAssertTrue(AnthropicProvider.knownModels.allSatisfy { !$0.id.isEmpty })
    }
}
