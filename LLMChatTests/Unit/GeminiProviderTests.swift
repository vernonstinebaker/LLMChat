@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - GeminiProvider Unit Tests

@MainActor
final class GeminiProviderTests: XCTestCase {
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

    private static let baseURLString = "https://generativelanguage.googleapis.com"

    private func respond(status: Int = 200, body: String) {
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString,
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

    private func makeRequest(model: String = "gemini-2.0-flash") -> ChatCompletionRequest {
        ChatCompletionRequest(
            model: model,
            messages: [ChatMessage(role: "user", content: "Hello")]
        )
    }

    // MARK: - Text Content

    func testStreamYieldsTextContent() async throws {
        respond(body: """
        data: {"candidates":[{"content":{"parts":[{"text":"Hello!"}],"role":"model"},"finishReason":"STOP"}]}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertTrue(chunks.contains { $0.deltaContent == "Hello!" })
    }

    // MARK: - Multiple Chunks

    func testStreamYieldsMultipleTextChunks() async throws {
        respond(body: """
        data: {"candidates":[{"content":{"parts":[{"text":"Hel"}],"role":"model"}}]}

        data: {"candidates":[{"content":{"parts":[{"text":"lo!"}],"role":"model"},"finishReason":"STOP"}]}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        let textChunks = chunks.compactMap(\.deltaContent)
        XCTAssertEqual(textChunks.joined(), "Hello!")
    }

    // MARK: - Reasoning Content (thought parts)

    func testStreamYieldsReasoningFromThoughtParts() async throws {
        respond(body: """
        data: {"candidates":[{"content":{"parts":[{"text":"Let me think","thought":true},{"text":"42"}],"role":"model"},"finishReason":"STOP"}]}

        """)

        let chunks = try await collectChunks(from: makeProvider(), request: makeRequest())
        XCTAssertTrue(chunks.contains { $0.deltaReasoning == "Let me think" })
        XCTAssertTrue(chunks.contains { $0.deltaContent == "42" })
    }

    // MARK: - Usage Metadata

    func testStreamIncludesUsageFromLastChunk() async throws {
        respond(body: """
        data: {"candidates":[{"content":{"parts":[{"text":"Hi"}],"role":"model"},"finishReason":"STOP"}],"usageMetadata":{"promptTokenCount":10,"candidatesTokenCount":5,"totalTokenCount":15}}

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
        respond(status: 403, body: """
        {"error":{"code":403,"message":"API key not valid","status":"PERMISSION_DENIED"}}
        """)

        do {
            _ = try await collectChunks(from: makeProvider(), request: makeRequest())
            XCTFail("Expected ProviderError.httpError to be thrown")
        } catch let error as ProviderError {
            if case let .httpError(code, message) = error {
                XCTAssertEqual(code, 403)
                XCTAssertTrue(message.contains("API key not valid"), "Expected error body in message, got: \(message)")
            } else {
                XCTFail("Expected httpError, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testFetchModelsHTTPErrorPropagatesBody() async {
        let response = MockURLProtocol.makeResponse(
            urlString: Self.baseURLString + "/v1beta/models",
            status: 500
        )
        MockURLProtocol.requestHandler = { _ in (response, Data("internal error".utf8)) }

        do {
            _ = try await makeProvider().fetchModels()
            XCTFail("Expected ProviderError.httpError to be thrown")
        } catch let error as ProviderError {
            guard case let .httpError(code, message) = error else {
                return XCTFail("Expected httpError, got \(error)")
            }
            XCTAssertEqual(code, 500)
            XCTAssertEqual(message, "internal error")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Invalid URL & Cancellation

    func testInvalidBaseURLThrowsError() async {
        let provider = GeminiProvider(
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

    func testBadURLErrorFromTransportPropagates() async {
        MockURLProtocol.requestHandler = { _ in throw URLError(.badURL) }

        do {
            _ = try await collectChunks(from: makeProvider(), request: makeRequest())
            XCTFail("Expected URLError(.badURL)")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .badURL)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testStreamCancellationStopsEarly() async throws {
        respond(body: """
        data: {"candidates":[{"content":{"parts":[{"text":"First"}],"role":"model"}}]}

        data: {"candidates":[{"content":{"parts":[{"text":"Second"}],"role":"model"},"finishReason":"STOP"}]}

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
        XCTAssertEqual(result, ["First"])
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

    // MARK: - URL Contains API Key

    func testRequestURLContainsAPIKey() async {
        respond(body: """
        data: {"candidates":[{"content":{"parts":[{"text":"Hi"}],"role":"model"},"finishReason":"STOP"}]}

        """)

        let capture = MockURLProtocol.RequestCapture()
        let existingHandler = MockURLProtocol.requestHandler
        MockURLProtocol.requestHandler = { request in
            capture.request = request
            return try existingHandler!(request) // swiftlint:disable:this force_unwrapping
        }

        _ = try? await collectChunks(from: makeProvider(), request: makeRequest())

        let urlString = capture.request?.url?.absoluteString ?? ""
        XCTAssertTrue(urlString.contains("key=test-key"), "URL should contain API key, got: \(urlString)")
    }

    // MARK: - Model in URL

    func testRequestURLContainsModelName() async {
        respond(body: """
        data: {"candidates":[{"content":{"parts":[{"text":"Hi"}],"role":"model"},"finishReason":"STOP"}]}

        """)

        let capture = MockURLProtocol.RequestCapture()
        let existingHandler = MockURLProtocol.requestHandler
        MockURLProtocol.requestHandler = { request in
            capture.request = request
            return try existingHandler!(request) // swiftlint:disable:this force_unwrapping
        }

        _ = try? await collectChunks(from: makeProvider(), request: makeRequest(model: "gemini-2.0-flash"))

        let urlString = capture.request?.url?.absoluteString ?? ""
        XCTAssertTrue(
            urlString.contains("gemini-2.0-flash"),
            "URL should contain model name, got: \(urlString)"
        )
    }

    // MARK: - Known Models

    func testKnownModelsIsNonEmpty() {
        XCTAssertFalse(GeminiProvider.knownModels.isEmpty)
        XCTAssertTrue(GeminiProvider.knownModels.allSatisfy { !$0.id.isEmpty })
    }
}
