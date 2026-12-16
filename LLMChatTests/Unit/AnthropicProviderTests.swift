@testable import LLMChat
import LLMChatKit
import XCTest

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
        let errorBody = """
        {"type":"error","error":{"type":"authentication_error","message":"Invalid API key"}}
        """
        respond(status: 401, body: errorBody)

        do {
            _ = try await collectChunks(from: makeProvider(), request: makeRequest())
            XCTFail("Expected ProviderError.httpError to be thrown")
        } catch let error as ProviderError {
            if case let .httpError(code, message) = error {
                XCTAssertEqual(code, 401)
                XCTAssertTrue(message.contains("Invalid API key"), "Expected error body in message, got: \(message)")
            } else {
                XCTFail("Expected httpError, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testFetchModelsHTTPErrorPropagatesBody() async {
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/models",
            status: 429
        )
        MockURLProtocol.requestHandler = { _ in (response, Data("rate limited".utf8)) }

        do {
            _ = try await makeProvider().fetchModels()
            XCTFail("Expected ProviderError.httpError to be thrown")
        } catch let error as ProviderError {
            guard case let .httpError(code, message) = error else {
                return XCTFail("Expected httpError, got \(error)")
            }
            XCTAssertEqual(code, 429)
            XCTAssertEqual(message, "rate limited")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - SSE Event Lifecycle & Edge Cases

    func testStreamStopsAtMessageStopAndIgnoresTrailingEvents() async throws {
        respond(body: """
        event: message_start
        data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":4,"output_tokens":0}}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"First"}}

        event: message_stop
        data: {"type":"message_stop"}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Trailing"}}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertEqual(chunks.compactMap(\.deltaContent), ["First"])
    }

    func testStreamYieldsErrorChunkAndFinishesOnSSEErrorEvent() async throws {
        respond(body: """
        event: message_start
        data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":4,"output_tokens":0}}}

        event: error
        data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Ignored"}}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertEqual(chunks.compactMap(\.errorMessage), ["Overloaded"])
        XCTAssertTrue(chunks.compactMap(\.deltaContent).isEmpty)
    }

    func testStreamIgnoresUnknownSSEEventTypes() async throws {
        respond(body: """
        event: ping
        data: {"type":"ping"}

        event: message_start
        data: {"type":"message_start","message":{"id":"m1","usage":{"input_tokens":8,"output_tokens":0}}}

        event: future_event
        data: {"foo":"bar"}

        event: content_block_start
        data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"OK"}}

        event: content_block_stop
        data: {"type":"content_block_stop","index":0}

        event: message_delta
        data: {"type":"message_delta","delta":{"stop_reason":"end_turn"},"usage":{"output_tokens":3}}

        event: message_stop
        data: {"type":"message_stop"}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertEqual(chunks.compactMap(\.deltaContent), ["OK"])
        XCTAssertEqual(chunks.compactMap(\.usage).first, ChatUsage(promptTokens: 8, completionTokens: 3, totalTokens: 11))
    }

    // MARK: - Invalid URL & Cancellation

    func testInvalidBaseURLThrowsError() async {
        let provider = AnthropicProvider(
            apiKey: "test-key",
            baseURL: URL(string: "not-a-valid-url"),
            sessionConfiguration: .ephemeral
        )

        do {
            _ = try await collectChunks(from: provider, request: makeRequest())
            XCTFail("Expected URL error")
        } catch {
            XCTAssertTrue(error is URLError || error is ProviderError)
        }
    }

    func testStreamCancellationStopsEarly() async throws {
        respond(body: """
        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"One"}}

        event: content_block_delta
        data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Two"}}

        event: message_stop
        data: {"type":"message_stop"}

        """)

        let provider = makeProvider()
        let task = Task {
            var collected: [String] = []
            for try await chunk in provider.stream(makeRequest()) {
                if let text = chunk.deltaContent {
                    collected.append(text)
                    break
                }
            }
            return collected
        }

        let result = try await task.value
        XCTAssertEqual(result, ["One"])
    }

    func testTransportCancellationPropagates() async {
        MockURLProtocol.requestHandler = { _ in throw URLError(.cancelled) }

        do {
            _ = try await collectChunks(from: makeProvider(), request: makeRequest())
            XCTFail("Expected cancellation error")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .cancelled)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Request Headers

    func testRequestContainsAPIKeyAndVersionHeaders() async {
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
