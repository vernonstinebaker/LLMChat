import LLMChatKit
import XCTest

// MARK: - OpenAICompatibleProvider Integration Tests

final class OpenAICompatibleProviderIntegrationTests: XCTestCase {
    private var server: MockLLMServer!
    private var serverPort: UInt16!

    override func setUp() async throws {
        server = MockLLMServer()
        serverPort = try await server.start(onPort: 0)
        await server.registerRoutes()
    }

    override func tearDown() async throws {
        await server.stop()
    }

    private func makeProvider() -> OpenAICompatibleProvider {
        let url = URL(string: "http://127.0.0.1:\(serverPort!)")! // swiftlint:disable:this force_unwrapping
        return OpenAICompatibleProvider(baseURL: url)
    }

    private func makeRequest(model: String = "test-model") -> ChatCompletionRequest {
        ChatCompletionRequest(
            model: model,
            messages: [ChatMessage(role: "user", content: "Hello")],
            stream: true
        )
    }

    // MARK: - Plain Stream

    func testPlainStreamYieldsContentChunks() async throws {
        let provider = makeProvider()
        let request = makeRequest()

        var content = ""
        for try await chunk in provider.stream(request) {
            if let delta = chunk.deltaContent {
                content += delta
            }
        }
        XCTAssertEqual(content, "Hello there!")
    }

    // MARK: - Structured Reasoning Stream

    func testStructuredReasoningStream() async throws {
        await server.setChatStreamEvents(TestFixtures.structuredReasoningStreamEvents)
        let provider = makeProvider()

        var reasoning = ""
        var content = ""
        for try await chunk in provider.stream(makeRequest()) {
            if let delta = chunk.deltaReasoning {
                reasoning += delta
            }
            if let delta = chunk.deltaContent {
                content += delta
            }
        }
        XCTAssertEqual(reasoning, "step 1 step 2")
        XCTAssertEqual(content, "final answer")
    }

    // MARK: - Inverted Reasoning Stream

    func testInvertedReasoningStream() async throws {
        await server.setChatStreamEvents(TestFixtures.invertedReasoningStreamEvents)
        let provider = makeProvider()

        var reasoning = ""
        var content = ""
        for try await chunk in provider.stream(makeRequest()) {
            if let delta = chunk.deltaReasoning {
                reasoning += delta
            }
            if let delta = chunk.deltaContent {
                content += delta
            }
        }
        XCTAssertFalse(content.isEmpty)
        XCTAssertEqual(reasoning, "4")
    }

    // MARK: - Compatibility Reasoning Stream

    func testCompatibilityReasoningStream() async throws {
        await server.setChatStreamEvents(TestFixtures.compatibilityReasoningStreamEvents)
        let provider = makeProvider()

        var allContent = ""
        for try await chunk in provider.stream(makeRequest()) {
            if let delta = chunk.deltaContent {
                allContent += delta
            }
        }
        XCTAssertTrue(allContent.contains("step 1"))
        XCTAssertTrue(allContent.contains("final"))
    }

    // MARK: - Full ViewModel Integration

    @MainActor
    func testViewModelWithRealProviderAndMockServer() async throws {
        let vm = ChatViewModel()
        vm.selectedModel = "test-model"
        vm.inputText = "Say hello"

        let provider = makeProvider()
        vm.send(provider: provider)

        let deadline = Date().addingTimeInterval(10)
        while vm.isStreaming {
            if Date() > deadline {
                XCTFail("Stream timed out")
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }

        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertEqual(vm.messages[0].role, "user")
        XCTAssertEqual(vm.messages[1].role, "assistant")
        XCTAssertEqual(vm.messages[1].content, "Hello there!")
    }

    // MARK: - Structured Reasoning ViewModel Integration

    @MainActor
    func testViewModelStructuredReasoningIntegration() async throws {
        await server.setChatStreamEvents(TestFixtures.structuredReasoningStreamEvents)
        let vm = ChatViewModel()
        vm.selectedModel = "test-model"
        vm.inputText = "Reason about this"

        let provider = makeProvider()
        vm.send(provider: provider)

        let deadline = Date().addingTimeInterval(10)
        while vm.isStreaming {
            if Date() > deadline {
                XCTFail("Stream timed out")
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }

        let assistant = vm.messages.last
        XCTAssertEqual(assistant?.content, "final answer")
        XCTAssertEqual(assistant?.reasoningContent, "step 1 step 2")
    }

    // MARK: - Inverted Reasoning ViewModel Integration

    @MainActor
    func testViewModelInvertedReasoningIntegration() async throws {
        await server.setChatStreamEvents(TestFixtures.invertedReasoningStreamEvents)
        let vm = ChatViewModel()
        vm.selectedModel = "test-model"
        vm.inputText = "Calculate"

        let provider = makeProvider()
        vm.send(provider: provider)

        let deadline = Date().addingTimeInterval(10)
        while vm.isStreaming {
            if Date() > deadline {
                XCTFail("Stream timed out")
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }

        let assistant = vm.messages.last
        XCTAssertNotNil(assistant)
        // The inverted case: reasoning = thinking chain, content = answer
        XCTAssertEqual(assistant?.content, "4")
        XCTAssertNotNil(assistant?.reasoningContent)
    }

    // MARK: - Generic Reasoning-Only ViewModel Integration

    @MainActor
    func testViewModelGenericReasoningOnlyIntegration() async throws {
        await server.setChatStreamEvents(TestFixtures.genericReasoningOnlyStreamEvents)
        let vm = ChatViewModel()
        vm.selectedModel = "test-model"
        vm.inputText = "Say hi"

        let provider = makeProvider()
        vm.send(provider: provider)

        let deadline = Date().addingTimeInterval(10)
        while vm.isStreaming {
            if Date() > deadline {
                XCTFail("Stream timed out")
                return
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }

        let assistant = vm.messages.last
        XCTAssertNotNil(assistant)
        // Reasoning-only: whole response stored as reasoning, content may be empty
        let hasContent = !(assistant?.content.isEmpty ?? true)
        let hasReasoning = assistant?.reasoningContent != nil
        XCTAssertTrue(hasContent || hasReasoning, "Expected either content or reasoningContent")
    }

    // MARK: - 404 Error

    func testHTTPErrorThrows() async throws {
        let url =
            try XCTUnwrap(URL(
                string: "http://127.0.0.1:\(serverPort!)/unknown-path"
            )) // swiftlint:disable:this force_unwrapping
        let badProvider = OpenAICompatibleProvider(baseURL: url)

        do {
            for try await _ in badProvider.stream(makeRequest()) {}
            XCTFail("Expected error to be thrown")
        } catch {
            // Expected
        }
    }
}
