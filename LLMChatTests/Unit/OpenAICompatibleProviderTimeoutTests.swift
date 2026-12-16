@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - OpenAI-Compatible Provider Timeout Tests

final class OpenAICompatibleProviderTimeoutTests: XCTestCase {
    // MARK: - Lifecycle

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    // MARK: - Helpers

    private static let baseURLString = "http://127.0.0.1:5801"

    private func makeProvider(
        _ configuration: URLSessionConfiguration? = MockURLProtocol.makeSessionConfig()
    ) -> OpenAICompatibleProvider {
        OpenAICompatibleProvider(
            baseURL: URL(string: Self.baseURLString)!, // swiftlint:disable:this force_unwrapping
            authToken: nil,
            sessionConfiguration: configuration
        )
    }

    private func respond(status: Int = 200, body: String) {
        let response = MockURLProtocol.makeResponse(urlString: Self.baseURLString, status: status)
        MockURLProtocol.requestHandler = { _ in (response, body.data(using: .utf8)) }
    }

    // MARK: - Tests

    func testDefaultConfigurationAllowsMinutesForTheFirstByte() {
        let config = OpenAICompatibleProvider.makeSessionConfiguration()

        // A local 27B model legitimately needs minutes before its first token;
        // 30 s is never a workable first-byte budget for it.
        XCTAssertGreaterThan(config.timeoutIntervalForRequest, 60)
        XCTAssertGreaterThan(config.timeoutIntervalForResource, config.timeoutIntervalForRequest)
    }

    func testDefaultConfigurationKeepsFirstByteAndTotalDistinct() {
        let config = OpenAICompatibleProvider.makeSessionConfiguration(
            firstByteTimeout: 45,
            totalTimeout: 600
        )
        XCTAssertEqual(config.timeoutIntervalForRequest, 45)
        XCTAssertEqual(config.timeoutIntervalForResource, 600)
    }

    func testTransportTimeoutSurfacesAsTimeoutRatherThanConnectionFailure() async {
        MockURLProtocol.requestHandler = { _ in throw URLError(.timedOut) }

        let provider = makeProvider()
        let request = ChatCompletionRequest(
            model: "mlx-community/Qwen3.8-27B-4bit",
            messages: [ChatMessage(role: "user", content: "hi")]
        )

        do {
            for try await _ in provider.stream(request) {
                XCTFail("expected no chunks")
            }
            XCTFail("expected a timeout error")
        } catch let error as ProviderError {
            guard case .timedOut = error else {
                return XCTFail("expected .timedOut, got \(error)")
            }
            let description = error.errorDescription ?? ""
            XCTAssertTrue(
                description.localizedCaseInsensitiveContains("timed out")
                    || description.localizedCaseInsensitiveContains("timeout"),
                "description should name the timeout, got: \(description)"
            )
            XCTAssertFalse(
                description.localizedCaseInsensitiveContains("cannot connect"),
                "a timeout must not be reported as a connection failure"
            )
        } catch {
            XCTFail("expected ProviderError, got \(error)")
        }
    }

    func testFetchModelsTimeoutSurfacesAsTimeout() async {
        MockURLProtocol.requestHandler = { _ in throw URLError(.timedOut) }

        let provider = makeProvider()
        do {
            _ = try await provider.fetchModels()
            XCTFail("expected a timeout error")
        } catch let error as ProviderError {
            guard case .timedOut = error else {
                return XCTFail("expected .timedOut, got \(error)")
            }
        } catch {
            XCTFail("expected ProviderError, got \(error)")
        }
    }

    func testSuccessfulStreamIsUnchanged() async throws {
        respond(body: """
        data: {"choices":[{"delta":{"content":"ok"},"finish_reason":"stop"}]}

        data: [DONE]

        """)

        let provider = makeProvider()
        let request = ChatCompletionRequest(
            model: "mlx-community/Qwen3.8-27B-4bit",
            messages: [ChatMessage(role: "user", content: "hi")]
        )

        var text = ""
        for try await chunk in provider.stream(request) {
            text += chunk.deltaContent ?? ""
        }
        XCTAssertEqual(text, "ok")
    }

    func testHTTPErrorPropagatesBodyOnStream() async {
        respond(status: 502, body: "upstream overloaded")

        let provider = makeProvider()
        let request = ChatCompletionRequest(
            model: "mlx-community/Qwen3.8-27B-4bit",
            messages: [ChatMessage(role: "user", content: "hi")]
        )

        do {
            for try await _ in provider.stream(request) {
                XCTFail("expected no chunks")
            }
            XCTFail("expected httpError")
        } catch let error as ProviderError {
            guard case let .httpError(code, message) = error else {
                return XCTFail("expected .httpError, got \(error)")
            }
            XCTAssertEqual(code, 502)
            XCTAssertEqual(message, "upstream overloaded")
        } catch {
            XCTFail("expected ProviderError, got \(error)")
        }
    }

    func testFetchModelsHTTPErrorPropagatesBody() async {
        respond(status: 401, body: "unauthorized")

        let provider = makeProvider()
        do {
            _ = try await provider.fetchModels()
            XCTFail("expected httpError")
        } catch let error as ProviderError {
            guard case let .httpError(code, message) = error else {
                return XCTFail("expected .httpError, got \(error)")
            }
            XCTAssertEqual(code, 401)
            XCTAssertEqual(message, "unauthorized")
        } catch {
            XCTFail("expected ProviderError, got \(error)")
        }
    }

    func testInvalidBaseURLThrowsError() async {
        let provider = OpenAICompatibleProvider(
            baseURL: URL(string: "not-a-valid-url")!, // swiftlint:disable:this force_unwrapping
            sessionConfiguration: .ephemeral
        )
        let request = ChatCompletionRequest(
            model: "test-model",
            messages: [ChatMessage(role: "user", content: "hi")]
        )

        do {
            for try await _ in provider.stream(request) {
                XCTFail("expected no chunks")
            }
            XCTFail("expected URL error")
        } catch {
            XCTAssertTrue(error is URLError || error is ProviderError)
        }
    }

    func testMultiLineDataPayloadJoinsWithNewlines() async throws {
        respond(body: """
        data: {"choices":[{"delta":
        data: {"content":"split"},"finish_reason":"stop"}]}

        data: [DONE]

        """)

        let provider = makeProvider()
        let request = ChatCompletionRequest(
            model: "test-model",
            messages: [ChatMessage(role: "user", content: "hi")]
        )

        var text = ""
        for try await chunk in provider.stream(request) {
            text += chunk.deltaContent ?? ""
        }
        XCTAssertEqual(text, "split")
    }

    func testStreamCancellationStopsEarly() async throws {
        respond(body: """
        data: {"choices":[{"delta":{"content":"one"}}]}

        data: {"choices":[{"delta":{"content":"two"},"finish_reason":"stop"}]}

        data: [DONE]

        """)

        let provider = makeProvider()
        let request = ChatCompletionRequest(
            model: "test-model",
            messages: [ChatMessage(role: "user", content: "hi")]
        )

        let task = Task {
            var collected: [String] = []
            for try await chunk in provider.stream(request) {
                if let text = chunk.deltaContent {
                    collected.append(text)
                    break
                }
            }
            return collected
        }

        let result = try await task.value
        XCTAssertEqual(result, ["one"])
    }
}
