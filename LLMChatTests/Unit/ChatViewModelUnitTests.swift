@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - ChatViewModel Unit Tests (using MockProvider)

@MainActor
final class ChatViewModelUnitTests: XCTestCase {
    private final class RequestRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [ChatCompletionRequest] = []

        var lastRequest: ChatCompletionRequest? {
            lock.withLock { requests.last }
        }

        func record(_ request: ChatCompletionRequest) {
            lock.withLock {
                requests.append(request)
            }
        }
    }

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

    func testSendClearsInputAfterSend() {
        let vm = makeVM()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [
            ChatStreamChunk(deltaContent: "Hi")
        ])
        vm.send(provider: provider)
        XCTAssertTrue(vm.inputText.isEmpty)
    }

    func testSendRuntimeAppendsUserMessage() async throws {
        let vm = makeVM()
        vm.inputText = "Hi"
        let runtime = MockRuntime(events: [
            .contentDelta("Hello"),
            .contentDelta("!")
        ])

        vm.send(runtime: runtime)
        try await waitForNotStreaming(vm)

        XCTAssertEqual(vm.messages.first?.role, "user")
        XCTAssertEqual(vm.messages.first?.content, "Hi")
    }

    func testSendRuntimeAppendsAssistantReply() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let runtime = MockRuntime(events: [
            .contentDelta("Hi there!")
        ])

        vm.send(runtime: runtime)
        try await waitForNotStreaming(vm)

        let assistant = vm.messages.last
        XCTAssertEqual(assistant?.role, "assistant")
        XCTAssertEqual(assistant?.content, "Hi there!")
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

    func testSendRuntimeHandlesStructuredReasoning() async throws {
        let vm = makeVM()
        vm.inputText = "What is 2+2?"
        let runtime = MockRuntime(events: [
            .reasoningDelta("step 1"),
            .reasoningDelta(" step 2"),
            .contentDelta("4")
        ])

        vm.send(runtime: runtime)
        try await waitForNotStreaming(vm)

        let assistant = vm.messages.last
        XCTAssertEqual(assistant?.content, "4")
        XCTAssertEqual(assistant?.reasoningContent, "step 1 step 2")
    }

    func testSendRuntimeStoresAndClearsStreamingToolCalls() async throws {
        let vm = makeVM()
        vm.inputText = "What is the weather?"
        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        let runtime = BlockingMockRuntime(events: [
            .toolCalls([toolCall]),
            .contentDelta("The weather is Sunny")
        ], holdAfterEventCount: 1)

        vm.send(runtime: runtime)
        try await waitForCondition { vm.streamingToolCalls == [toolCall] }

        runtime.finish()
        try await waitForNotStreaming(vm)

        XCTAssertTrue(vm.streamingToolCalls.isEmpty)
        XCTAssertEqual(vm.messages.last?.content, "The weather is Sunny")
    }

    func testSendRuntimeClearsStreamingToolCallsOnStop() async throws {
        let vm = makeVM()
        vm.inputText = "What is the weather?"
        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        let runtime = BlockingMockRuntime(events: [
            .toolCalls([toolCall])
        ], holdAfterEventCount: 1)

        vm.send(runtime: runtime)
        try await waitForCondition { vm.streamingToolCalls == [toolCall] }

        vm.stop()

        XCTAssertTrue(vm.streamingToolCalls.isEmpty)
        XCTAssertFalse(vm.isStreaming)
    }

    // MARK: - Turn End Callback

    func testOnTurnEndFiresWhenStreamCompletes() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [ChatStreamChunk(deltaContent: "Hi there!")])
        var fireCount = 0
        vm.onTurnEnd = { fireCount += 1 }

        vm.send(provider: provider)
        try await waitForNotStreaming(vm)

        XCTAssertEqual(fireCount, 1)
    }

    func testOnTurnEndFiresOnceOnStop() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let runtime = BlockingMockRuntime(events: [.contentDelta("partial")], holdAfterEventCount: 1)
        var fireCount = 0
        vm.onTurnEnd = { fireCount += 1 }

        vm.send(runtime: runtime)
        try await waitForCondition { vm.isStreaming }

        vm.stop()

        XCTAssertEqual(fireCount, 1, "stop() must fire the turn-end callback exactly once")
        XCTAssertFalse(vm.isStreaming)
    }

    func testOnTurnEndFiresWhenStreamErrors() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [ChatStreamChunk(errorMessage: "Rate limit exceeded")])
        var fireCount = 0
        vm.onTurnEnd = { fireCount += 1 }

        vm.send(provider: provider)
        try await waitForNotStreaming(vm)

        XCTAssertEqual(fireCount, 1)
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

    func testSendRuntimeHandlesErrorEvent() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let runtime = MockRuntime(events: [
            .error("Rate limit exceeded")
        ])

        vm.send(runtime: runtime)
        try await waitForNotStreaming(vm)

        XCTAssertTrue(vm.messages.last?.content.contains("Rate limit exceeded") == true)
        XCTAssertEqual(vm.lastError, "Rate limit exceeded")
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

    // MARK: - Load Messages

    func testLoadMessagesRestoresConversation() {
        let vm = ChatViewModel()
        let msgs = [
            ChatMessage(role: "user", content: "What is 2+2?"),
            ChatMessage(role: "assistant", content: "4")
        ]
        vm.loadMessages(msgs, selectedModel: "gpt-4")
        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertEqual(vm.messages.first?.content, "What is 2+2?")
        XCTAssertEqual(vm.messages.last?.content, "4")
        XCTAssertEqual(vm.selectedModel, "gpt-4")
    }

    func testLoadMessagesKeepsModelWhenNilPassed() {
        let vm = makeVM(model: "existing-model")
        vm.loadMessages([ChatMessage(role: "user", content: "Hi")])
        XCTAssertEqual(vm.selectedModel, "existing-model")
    }

    func testSendPreservesExistingTranscriptMetadataInRequest() async throws {
        let vm = makeVM()
        let recorder = RequestRecorder()
        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: #"{"city":"SF"}"#)
        vm.loadMessages([
            ChatMessage(
                role: "assistant",
                content: "Need weather",
                reasoningContent: "Thinking...",
                toolCalls: [toolCall]
            ),
            ChatMessage(role: "tool", content: #"{"forecast":"Sunny"}"#, toolCallId: "call_1", toolName: "get_weather")
        ])
        vm.inputText = "Summarize it"

        let provider = MockProvider(events: [ChatStreamChunk(deltaContent: "Sunny in SF")], onStream: recorder.record)
        vm.send(provider: provider)
        try await waitForNotStreaming(vm)

        let request = try XCTUnwrap(recorder.lastRequest)
        XCTAssertEqual(request.messages.count, 4)

        let assistantMessage = request.messages[1]
        XCTAssertEqual(assistantMessage.role, "assistant")
        XCTAssertEqual(assistantMessage.content, "Need weather")
        XCTAssertEqual(assistantMessage.reasoningContent, "Thinking...")
        XCTAssertEqual(assistantMessage.toolCalls, [toolCall])

        let toolMessage = request.messages[2]
        XCTAssertEqual(toolMessage.role, "tool")
        XCTAssertEqual(toolMessage.content, #"{"forecast":"Sunny"}"#)
        XCTAssertEqual(toolMessage.toolCallId, "call_1")
        XCTAssertEqual(toolMessage.toolName, "get_weather")
    }

    func testSendProviderStillWorksViaRuntimeAdapter() async throws {
        let vm = makeVM()
        vm.inputText = "Hello"
        let provider = MockProvider(events: [
            ChatStreamChunk(deltaReasoning: "Thinking..."),
            ChatStreamChunk(deltaContent: "Hi through runtime")
        ])

        vm.send(provider: provider)
        try await waitForNotStreaming(vm)

        let assistant = vm.messages.last
        XCTAssertEqual(assistant?.content, "Hi through runtime")
        XCTAssertEqual(assistant?.reasoningContent, "Thinking...")
    }

    // MARK: - Regenerate Assistant Turn

    func testRegenerateTruncatesToNearestUserMessageAndResends() async throws {
        let vm = makeVM()
        vm.inputText = "q1"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a1")]))
        try await waitForNotStreaming(vm)
        vm.inputText = "q2"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a2")]))
        try await waitForNotStreaming(vm)

        let firstAssistant = try XCTUnwrap(vm.messages.first(where: { $0.role == "assistant" }))
        let recorder = RequestRecorder()
        vm.regenerateAssistantMessage(
            id: firstAssistant.id,
            runtime: MockRuntime(events: [.contentDelta("regenerated a1")], onStream: recorder.record)
        )
        try await waitForNotStreaming(vm)

        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertEqual(vm.messages[0].content, "q1")
        XCTAssertEqual(vm.messages[1].content, "regenerated a1")

        let request = try XCTUnwrap(recorder.lastRequest)
        XCTAssertEqual(request.messages.last?.content, "q1")
    }

    func testRegenerateIgnoresUnknownOrNonAssistantID() async throws {
        let vm = makeVM()
        vm.inputText = "q1"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a1")]))
        try await waitForNotStreaming(vm)
        let snapshot = vm.messages

        vm.regenerateAssistantMessage(id: UUID(), runtime: MockRuntime(events: []))
        let userMessage = try XCTUnwrap(vm.messages.first)
        vm.regenerateAssistantMessage(id: userMessage.id, runtime: MockRuntime(events: []))

        XCTAssertEqual(vm.messages.map(\.id), snapshot.map(\.id))
    }

    // MARK: - Delete Message

    func testDeletePlainAssistantRemovesOnlyThatMessage() async throws {
        let vm = makeVM()
        vm.inputText = "q1"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a1")]))
        try await waitForNotStreaming(vm)

        let assistant = try XCTUnwrap(vm.messages.first(where: { $0.role == "assistant" }))
        vm.deleteMessage(id: assistant.id)

        XCTAssertEqual(vm.messages.count, 1)
        XCTAssertEqual(vm.messages.first?.role, "user")
    }

    func testDeleteAssistantWithToolCallsAlsoDeletesToolResults() async throws {
        let vm = makeVM()
        vm.inputText = "q1"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a1")]))
        try await waitForNotStreaming(vm)
        let firstUser = try XCTUnwrap(vm.messages.first)

        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        let assistant = ChatMessage(
            role: "assistant",
            content: "",
            toolCalls: [toolCall]
        )
        let toolResult = ChatMessage(role: "tool", content: "Sunny", toolCallId: "call_1", toolName: "get_weather")
        vm.messages = [firstUser, assistant, toolResult]

        vm.deleteMessage(id: assistant.id)

        XCTAssertEqual(vm.messages.count, 1)
        XCTAssertEqual(vm.messages.first?.role, "user")
    }

    func testDeleteToolResultAlsoDeletesItsAssistantToolCall() async throws {
        let vm = makeVM()
        vm.inputText = "q1"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a1")]))
        try await waitForNotStreaming(vm)
        let firstUser = try XCTUnwrap(vm.messages.first)

        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        let assistant = ChatMessage(
            role: "assistant",
            content: "",
            toolCalls: [toolCall]
        )
        let toolResult = ChatMessage(role: "tool", content: "Sunny", toolCallId: "call_1", toolName: "get_weather")
        vm.messages = [firstUser, assistant, toolResult]

        vm.deleteMessage(id: toolResult.id)

        XCTAssertEqual(vm.messages.count, 1)
        XCTAssertEqual(vm.messages.first?.role, "user")
    }

    func testDeleteIsNoOpWhileStreaming() async throws {
        let vm = makeVM()
        vm.inputText = "Hi"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "Hello")]))
        try await waitForNotStreaming(vm)
        vm.inputText = "again"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "working")]))
        XCTAssertTrue(vm.isStreaming)

        let assistant = try XCTUnwrap(vm.messages.last)
        vm.deleteMessage(id: assistant.id)

        XCTAssertTrue(vm.messages.contains(where: { $0.id == assistant.id }))
    }

    // MARK: - Edit User Message

    func testEditUserMessageTruncatesAndResends() async throws {
        let vm = makeVM()
        vm.inputText = "v1"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a1")]))
        try await waitForNotStreaming(vm)
        vm.inputText = "second question"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a2")]))
        try await waitForNotStreaming(vm)

        let firstUser = try XCTUnwrap(vm.messages.first)
        let recorder = RequestRecorder()
        vm.editUserMessage(
            id: firstUser.id,
            content: "v1 edited",
            runtime: MockRuntime(events: [.contentDelta("edited reply")], onStream: recorder.record)
        )
        try await waitForNotStreaming(vm)

        XCTAssertEqual(vm.messages.count, 2)
        XCTAssertEqual(vm.messages[0].role, "user")
        XCTAssertEqual(vm.messages[0].content, "v1 edited")
        XCTAssertEqual(vm.messages[1].role, "assistant")
        XCTAssertEqual(vm.messages[1].content, "edited reply")

        let request = try XCTUnwrap(recorder.lastRequest)
        XCTAssertEqual(request.messages.count, 2)
        XCTAssertEqual(request.messages.last?.role, "user")
        XCTAssertEqual(request.messages.last?.content, "v1 edited")
    }

    func testEditUserMessageRemovesOrphanedToolTurns() async throws {
        let vm = makeVM()
        vm.inputText = "what weather?"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "Answered")]))
        try await waitForNotStreaming(vm)

        let firstUser = try XCTUnwrap(vm.messages.first)
        // Simulate a persisted agent turn: user -> assistant tool call -> tool result
        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        vm.messages = [
            firstUser,
            ChatMessage(role: "assistant", content: "", toolCalls: [toolCall]),
            ChatMessage(role: "tool", content: "Sunny", toolCallId: "call_1", toolName: "get_weather")
        ]

        let recorder = RequestRecorder()
        vm.editUserMessage(
            id: firstUser.id,
            content: "what weather in SF?",
            runtime: MockRuntime(events: [.contentDelta("Sunny in SF")], onStream: recorder.record)
        )
        try await waitForNotStreaming(vm)

        XCTAssertTrue(vm.messages.allSatisfy { $0.role != "tool" })
        XCTAssertTrue(vm.messages.allSatisfy { $0.toolCalls == nil })
        let request = try XCTUnwrap(recorder.lastRequest)
        XCTAssertEqual(request.messages.count, 2)
        XCTAssertTrue(request.messages.allSatisfy { $0.role != "tool" })
        XCTAssertEqual(request.messages.last?.content, "what weather in SF?")
    }

    func testEditUserMessageIsNoOpWhileStreaming() async throws {
        let vm = makeVM()
        vm.inputText = "Hi"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "Hello")]))
        try await waitForNotStreaming(vm)

        let firstUser = try XCTUnwrap(vm.messages.first)
        vm.inputText = "streaming now"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "working")]))
        XCTAssertTrue(vm.isStreaming)

        vm.editUserMessage(id: firstUser.id, content: "edited", runtime: MockRuntime(events: []))

        XCTAssertTrue(vm.isStreaming)
        XCTAssertEqual(vm.messages.first?.content, "Hi")
    }

    func testEditUserMessageIgnoresAssistantMessageID() async throws {
        let vm = makeVM()
        vm.inputText = "Hi"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "Hello")]))
        try await waitForNotStreaming(vm)

        let assistant = try XCTUnwrap(vm.messages.last)
        let messagesBefore = vm.messages
        vm.editUserMessage(id: assistant.id, content: "edited", runtime: MockRuntime(events: []))

        XCTAssertEqual(vm.messages.map(\.id), messagesBefore.map(\.id))
        XCTAssertEqual(vm.messages.count, 2)
    }

    // MARK: - ChatMessage Custom ID

    func testChatMessageInitWithCustomID() {
        let customID = UUID()
        let msg = ChatMessage(id: customID, role: "user", content: "Hello")
        XCTAssertEqual(msg.id, customID)
    }

    // MARK: - ChatMessageRole & ChatMessagePayload

    func testChatMessageRoleAndPayloadForAllCases() {
        let attachment = MessageAttachment(data: Data([0x01, 0x02]), mediaType: .png)
        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: #"{"city":"SF"}"#)

        let system = ChatMessage(role: "system", content: "Be concise")
        XCTAssertEqual(system.messageRole, .system)
        XCTAssertEqual(system.payload, .system("Be concise"))

        let user = ChatMessage(role: "user", content: "Look", attachments: [attachment])
        XCTAssertEqual(user.messageRole, .user)
        XCTAssertEqual(user.payload, .user(text: "Look", attachments: [attachment]))

        let assistant = ChatMessage(
            role: "assistant",
            content: "Checking",
            reasoningContent: "Need weather",
            toolCalls: [toolCall]
        )
        XCTAssertEqual(assistant.messageRole, .assistant)
        XCTAssertEqual(
            assistant.payload,
            .assistant(text: "Checking", reasoning: "Need weather", toolCalls: [toolCall])
        )

        let toolResult = ChatMessage(role: "tool", content: "Sunny", toolCallId: "call_1", toolName: "get_weather")
        XCTAssertEqual(toolResult.messageRole, .tool)
        XCTAssertEqual(
            toolResult.payload,
            .toolResult(callID: "call_1", name: "get_weather", output: "Sunny")
        )

        let custom = ChatMessage(role: "developer", content: "Internal rule")
        XCTAssertNil(custom.messageRole)
        XCTAssertEqual(custom.payload, .other(role: "developer", content: "Internal rule"))
    }

    func testChatMessageWireCodableRoundTrip() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let decoder = JSONDecoder()

        let normal = ChatMessage(role: "user", content: "Hello")
        let normalData = try encoder.encode(normal)
        let decodedNormal = try decoder.decode(ChatMessage.self, from: normalData)
        XCTAssertEqual(decodedNormal.role, "user")
        XCTAssertEqual(decodedNormal.content, "Hello")
        XCTAssertNotEqual(decodedNormal.id, normal.id)

        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        let assistantTools = ChatMessage(role: "assistant", content: "", toolCalls: [toolCall])
        let assistantData = try encoder.encode(assistantTools)
        let assistantJSON = try XCTUnwrap(
            JSONSerialization.jsonObject(with: assistantData) as? [String: Any]
        )
        XCTAssertTrue(assistantJSON["content"] is NSNull)
        XCTAssertNotNil(assistantJSON["tool_calls"])

        let toolResult = ChatMessage(role: "tool", content: "Sunny", toolCallId: "call_1", toolName: "get_weather")
        let toolData = try encoder.encode(toolResult)
        let decodedTool = try decoder.decode(ChatMessage.self, from: toolData)
        XCTAssertEqual(decodedTool.toolCallId, "call_1")
        XCTAssertEqual(decodedTool.toolName, "get_weather")
        XCTAssertEqual(decodedTool.content, "Sunny")

        let attachment = MessageAttachment(data: Data([0xFF, 0xD8]), mediaType: .jpeg)
        let withImage = ChatMessage(role: "user", content: "Describe", attachments: [attachment])
        let imageData = try encoder.encode(withImage)
        let imageJSON = try XCTUnwrap(
            JSONSerialization.jsonObject(with: imageData) as? [String: Any]
        )
        let parts = try XCTUnwrap(imageJSON["content"] as? [[String: Any]])
        XCTAssertEqual(parts.count, 2)
        XCTAssertEqual(parts[0]["type"] as? String, "text")
        XCTAssertEqual(parts[1]["type"] as? String, "image_url")
    }

    // MARK: - Stream Lifecycle & Pair Safety

    func testStreamLifecycleAttachesPendingUsageToFinalizedAssistantMessage() async throws {
        let vm = makeVM()
        vm.inputText = "Hi"
        let usage = ChatUsage(promptTokens: 12, completionTokens: 8, totalTokens: 20)
        let expectedTokens = TokenCount(prompt: 12, completion: 8, total: 20)
        let runtime = BlockingMockRuntime(
            events: [
                .usage(usage),
                .contentDelta("Hello")
            ],
            holdAfterEventCount: 1
        )

        vm.send(runtime: runtime)
        try await waitForCondition { vm.isStreaming && vm.tokenCount == expectedTokens }
        XCTAssertTrue(vm.usageByMessageID.isEmpty)

        runtime.finish()
        try await waitForNotStreaming(vm)

        let assistant = try XCTUnwrap(vm.messages.last(where: { $0.role == "assistant" }))
        XCTAssertEqual(vm.usageByMessageID[assistant.id], expectedTokens)
        XCTAssertFalse(vm.isStreaming)
    }

    func testStopWhileIdleDoesNotFireOnTurnEnd() {
        let vm = makeVM()
        var fireCount = 0
        vm.onTurnEnd = { fireCount += 1 }

        vm.stop()

        XCTAssertFalse(vm.isStreaming)
        XCTAssertEqual(fireCount, 0)
    }

    func testStopFinalizesStructuredReasoningInProgress() async throws {
        let vm = makeVM()
        vm.inputText = "Explain"
        let runtime = BlockingMockRuntime(
            events: [
                .reasoningDelta("step 1"),
                .contentDelta("partial answer")
            ],
            holdAfterEventCount: 2
        )

        vm.send(runtime: runtime)
        try await waitForCondition { vm.streamingContent == "partial answer" }

        vm.stop()

        XCTAssertFalse(vm.isStreaming)
        XCTAssertTrue(vm.streamingContent.isEmpty)
        XCTAssertEqual(vm.messages.last?.content, "partial answer")
        XCTAssertEqual(vm.messages.last?.reasoningContent, "step 1")
    }

    func testDeleteAssistantWithMultipleToolCallsDeletesAllToolResults() throws {
        let vm = makeVM()
        let user = ChatMessage(role: "user", content: "q1")
        let call1 = ToolCall(id: "call_1", name: "t1", argumentsJSON: "{}")
        let call2 = ToolCall(id: "call_2", name: "t2", argumentsJSON: "{}")
        let assistant = ChatMessage(role: "assistant", content: "", toolCalls: [call1, call2])
        let result1 = ChatMessage(role: "tool", content: "r1", toolCallId: "call_1", toolName: "t1")
        let result2 = ChatMessage(role: "tool", content: "r2", toolCallId: "call_2", toolName: "t2")
        let trailing = ChatMessage(role: "assistant", content: "done")
        vm.messages = [user, assistant, result1, result2, trailing]

        vm.deleteMessage(id: assistant.id)

        XCTAssertEqual(vm.messages.map(\.id), [user.id, trailing.id])
    }

    func testRegenerateIsNoOpWhileStreaming() async throws {
        let vm = makeVM()
        vm.inputText = "q1"
        vm.send(provider: MockProvider(events: [ChatStreamChunk(deltaContent: "a1")]))
        try await waitForNotStreaming(vm)

        let assistant = try XCTUnwrap(vm.messages.last)
        let runtime = BlockingMockRuntime(events: [.contentDelta("working")], holdAfterEventCount: 1)
        vm.inputText = "q2"
        vm.send(runtime: runtime)
        try await waitForCondition { vm.isStreaming }

        vm.regenerateAssistantMessage(id: assistant.id, runtime: MockRuntime(events: []))

        XCTAssertTrue(vm.isStreaming)
        XCTAssertTrue(vm.messages.contains(where: { $0.id == assistant.id }))
        vm.stop()
    }

    // MARK: - Private Helpers

    private func waitForNotStreaming(_ vm: ChatViewModel, timeout: TimeInterval = 5) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while vm.isStreaming {
            if Date() > deadline {
                throw NSError(
                    domain: "ChatViewModelUnitTests",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Timed out waiting for stream to finish"]
                )
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func waitForCondition(
        timeout: TimeInterval = 5,
        _ condition: @escaping @MainActor () -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline {
                throw NSError(
                    domain: "ChatViewModelUnitTests",
                    code: 2,
                    userInfo: [NSLocalizedDescriptionKey: "Timed out waiting for condition"]
                )
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}

// MARK: - Mock Provider

/// In-process provider that yields pre-configured chunks — no network.
private struct MockProvider: ChatProvider {
    let events: [ChatStreamChunk]
    var onStream: @Sendable (ChatCompletionRequest) -> Void = { _ in }

    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatStreamChunk, Error> {
        onStream(request)
        return AsyncThrowingStream { continuation in
            for event in events {
                continuation.yield(event)
            }
            continuation.finish()
        }
    }
}

private struct MockRuntime: ChatRuntime {
    let events: [ChatRuntimeEvent]
    var onStream: @Sendable (ChatCompletionRequest) -> Void = { _ in }

    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
        onStream(request)
        return AsyncThrowingStream { continuation in
            for event in events {
                continuation.yield(event)
            }
            continuation.finish()
        }
    }
}

private actor BlockingMockRuntimeGate {
    private var canFinish = false

    func release() {
        canFinish = true
    }

    func finishRequested() -> Bool {
        canFinish
    }
}

private final class BlockingMockRuntime: ChatRuntime, @unchecked Sendable {
    private let events: [ChatRuntimeEvent]
    private let holdAfterEventCount: Int
    private let gate = BlockingMockRuntimeGate()

    init(events: [ChatRuntimeEvent], holdAfterEventCount: Int) {
        self.events = events
        self.holdAfterEventCount = holdAfterEventCount
    }

    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
        AsyncThrowingStream { continuation in
            let emissionTask = Task.detached { [events, holdAfterEventCount, gate] in
                let immediateEvents = Array(events.prefix(holdAfterEventCount))
                let trailingEvents = Array(events.dropFirst(holdAfterEventCount))

                for event in immediateEvents {
                    continuation.yield(event)
                }

                while !Task.isCancelled {
                    if await gate.finishRequested() {
                        break
                    }

                    try? await Task.sleep(nanoseconds: 10_000_000)
                }

                guard !Task.isCancelled else {
                    continuation.finish()
                    return
                }

                for event in trailingEvents {
                    continuation.yield(event)
                }

                continuation.finish()
            }

            continuation.onTermination = { [gate] _ in
                emissionTask.cancel()
                Task {
                    await gate.release()
                }
            }
        }
    }

    func finish() {
        Task {
            await gate.release()
        }
    }
}
