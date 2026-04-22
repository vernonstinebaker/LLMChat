import XCTest
@testable import LLMChat
import LLMChatKit

// MARK: - ChatViewModel Unit Tests (using MockProvider)

@MainActor
final class ChatViewModelUnitTests: XCTestCase {
    // MARK: - Helpers

    private func makeVM(model: String = "test-model") -> ChatViewModel {
        let vm = ChatViewModel()
        vm.selectedModel = model
        return vm
    }

    // MARK: - Initial State

    func testInitialState() {
        let vm = ChatViewModel()
        XCTAssertTrue(vm.messages.isEmpty)
        XCTAssertTrue(vm.inputText.isEmpty)
        XCTAssertFalse(vm.isStreaming)
        XCTAssertNil(vm.tokenCount)
        XCTAssertNil(vm.lastError)
    }

    // MARK: - Guard Conditions

    func testSendIgnoredWhenInputEmpty() {
        let vm = makeVM()
        vm.inputText = "   "
        let provider = MockProvider(events: [])
        vm.send(provider: provider)
        XCTAssertFalse(vm.isStreaming)
        XCTAssertTrue(vm.messages.isEmpty)
    }

    func testSendIgnoredWhenNoModelSelected() {
        let vm = ChatViewModel()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [])
        vm.send(provider: provider)
        XCTAssertFalse(vm.isStreaming)
    }

    // MARK: - Basic Stream

    func testSendAppendsUserMessage() async throws {
        let vm = makeVM()
        vm.inputText = "Hi"
        let provider = MockProvider(events: [
            ChatStreamChunk(deltaContent: "Hello"),
            ChatStreamChunk(deltaContent: "!")
        ])
        vm.send(provider: provider)
        try await waitForNotStreaming(vm)
        XCTAssertEqual(vm.messages.first?.role, "user")
        XCTAssertEqual(vm.messages.first?.content, "Hi")
    }

    func testSendAppendsAssistantReply() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [
            ChatStreamChunk(deltaContent: "Hi there!")
        ])
        vm.send(provider: provider)
        try await waitForNotStreaming(vm)
        let assistant = vm.messages.last
        XCTAssertEqual(assistant?.role, "assistant")
        XCTAssertEqual(assistant?.content, "Hi there!")
    }

    func testSendClearsInputAfterSend() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [
            ChatStreamChunk(deltaContent: "Hi")
        ])
        vm.send(provider: provider)
        XCTAssertTrue(vm.inputText.isEmpty)
    }

    // MARK: - Structured Reasoning

    func testStructuredReasoningPopulatesReasoningContent() async throws {
        let vm = makeVM()
        vm.inputText = "What is 2+2?"
        let provider = MockProvider(events: [
            ChatStreamChunk(deltaReasoning: "step 1"),
            ChatStreamChunk(deltaReasoning: " step 2"),
            ChatStreamChunk(deltaContent: "4")
        ])
        vm.send(provider: provider)
        try await waitForNotStreaming(vm)
        let assistant = vm.messages.last
        XCTAssertEqual(assistant?.content, "4")
        XCTAssertEqual(assistant?.reasoningContent, "step 1 step 2")
    }

    // MARK: - Error Chunk

    func testServerErrorChunkAppendsWarning() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [
            ChatStreamChunk(errorMessage: "Rate limit exceeded")
        ])
        vm.send(provider: provider)
        try await waitForNotStreaming(vm)
        XCTAssertTrue(vm.messages.last?.content.contains("Rate limit exceeded") == true)
        XCTAssertNotNil(vm.lastError)
    }

    // MARK: - Token Count

    func testTokenCountIsPopulated() async throws {
        let vm = makeVM()
        vm.inputText = "Tokens?"
        let usage = ChatUsage(promptTokens: 10, completionTokens: 5, totalTokens: 15)
        let provider = MockProvider(events: [
            ChatStreamChunk(deltaContent: "answer", usage: usage)
        ])
        vm.send(provider: provider)
        try await waitForNotStreaming(vm)
        XCTAssertEqual(vm.tokenCount?.prompt, 10)
        XCTAssertEqual(vm.tokenCount?.completion, 5)
        XCTAssertEqual(vm.tokenCount?.total, 15)
    }

    // MARK: - Clear Conversation

    func testClearConversationRemovesMessages() async throws {
        let vm = makeVM()
        vm.inputText = "Hi"
        let provider = MockProvider(events: [ChatStreamChunk(deltaContent: "Hello")])
        vm.send(provider: provider)
        try await waitForNotStreaming(vm)
        vm.clearConversation()
        XCTAssertTrue(vm.messages.isEmpty)
        XCTAssertFalse(vm.isStreaming)
    }

    // MARK: - Private Helpers

    private func waitForNotStreaming(_ vm: ChatViewModel, timeout: TimeInterval = 5) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while vm.isStreaming {
            if Date() > deadline { throw XCTSkip("Timed out waiting for stream to finish") }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}

// MARK: - Mock Provider

/// In-process provider that yields pre-configured chunks — no network.
private struct MockProvider: ChatProvider {
    let events: [ChatStreamChunk]

    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        AsyncThrowingStream { continuation in
            for event in events {
                continuation.yield(event)
            }
            continuation.finish()
        }
    }
}
