@testable import LLMChat
import LLMChatKit
import SwiftData
import XCTest

// MARK: - ConversationStore Unit Tests

@MainActor
final class ConversationStoreTests: XCTestCase {
    // MARK: - Fixtures

    private var container: ModelContainer!
    private var store: ConversationStore!

    override func setUpWithError() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try ModelContainer(
            for: ConversationRecord.self, MessageRecord.self,
            configurations: config
        )
        store = ConversationStore(modelContext: container.mainContext)
    }

    override func tearDownWithError() throws {
        store = nil
        container = nil
    }

    // MARK: - Create

    func testCreateConversationAddsToList() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        XCTAssertEqual(store.conversations.count, 1)
        XCTAssertEqual(conv.selectedModel, "gpt-4")
        XCTAssertFalse(conv.title.isEmpty)
    }

    func testCreateTwoConversationsNewestFirst() {
        store.createConversation(selectedModel: "a")
        Thread.sleep(forTimeInterval: 0.01)
        store.createConversation(selectedModel: "b")
        XCTAssertEqual(store.conversations.count, 2)
        XCTAssertEqual(store.conversations.first?.selectedModel, "b")
    }

    // MARK: - Delete

    func testDeleteConversationRemovesFromList() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        store.delete(conv)
        XCTAssertTrue(store.conversations.isEmpty)
    }

    // MARK: - Set Title

    func testSetTitleUpdatesConversation() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        store.setTitle("My Chat", for: conv)
        XCTAssertEqual(conv.title, "My Chat")
    }

    // MARK: - Auto Title

    func testAutoTitleUsesFirstUserMessage() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let msgs = [ChatMessage(role: "user", content: "Tell me about Swift concurrency")]
        store.autoTitle(for: conv, from: msgs)
        XCTAssertTrue(conv.title.contains("Tell me about"))
    }

    func testAutoTitleTruncatesLongMessages() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let longContent = String(repeating: "a", count: 200)
        let msgs = [ChatMessage(role: "user", content: longContent)]
        store.autoTitle(for: conv, from: msgs)
        XCTAssertLessThanOrEqual(conv.title.count, 60)
    }

    func testAutoTitleIgnoresSystemMessages() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let msgs = [
            ChatMessage(role: "system", content: "System prompt"),
            ChatMessage(role: "user", content: "Hello!")
        ]
        store.autoTitle(for: conv, from: msgs)
        XCTAssertTrue(conv.title.contains("Hello"))
    }

    func testAutoTitleNoopsWhenNoUserMessage() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let originalTitle = conv.title
        store.autoTitle(for: conv, from: [ChatMessage(role: "system", content: "sys")])
        XCTAssertEqual(conv.title, originalTitle)
    }

    // MARK: - Sync Messages

    func testSyncMessagesStoresMessages() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let msgs = [
            ChatMessage(role: "user", content: "Hi"),
            ChatMessage(role: "assistant", content: "Hello!")
        ]
        let tokens = TokenCount(prompt: 10, completion: 5, total: 15)
        store.syncMessages(msgs, tokenCount: tokens, to: conv)
        XCTAssertEqual(conv.messages.count, 2)
    }

    func testSyncMessagesReplacesExistingMessages() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        store.syncMessages([ChatMessage(role: "user", content: "First")], tokenCount: nil, to: conv)
        store.syncMessages(
            [
                ChatMessage(role: "user", content: "First"),
                ChatMessage(role: "assistant", content: "Second reply")
            ],
            tokenCount: nil,
            to: conv
        )
        XCTAssertEqual(conv.messages.count, 2)
    }

    func testSyncMessagesUpdatesTimestamp() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let before = conv.updatedAt
        Thread.sleep(forTimeInterval: 0.01)
        store.syncMessages([ChatMessage(role: "user", content: "Hi")], tokenCount: nil, to: conv)
        XCTAssertGreaterThan(conv.updatedAt, before)
    }

    // MARK: - Round Trip

    func testMessageRoundTripPreservesContent() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let originalMsg = ChatMessage(role: "assistant", content: "42", reasoningContent: "thinking…")
        store.syncMessages([originalMsg], tokenCount: nil, to: conv)
        let restored = conv.messages.sorted { $0.order < $1.order }.map(\.asChatMessage)
        XCTAssertEqual(restored.first?.content, "42")
        XCTAssertEqual(restored.first?.reasoningContent, "thinking…")
    }

    func testMessageRoundTripPreservesID() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let customID = UUID()
        let msg = ChatMessage(id: customID, role: "user", content: "Hi")
        store.syncMessages([msg], tokenCount: nil, to: conv)
        let restored = conv.messages.sorted { $0.order < $1.order }.map(\.asChatMessage)
        XCTAssertEqual(restored.first?.id, customID)
    }

    func testMessageRoundTripPreservesAssistantToolCalls() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let toolCall = ToolCall(id: "call_1", name: "get_weather", argumentsJSON: "{}")
        let msg = ChatMessage(role: "assistant", content: "", toolCalls: [toolCall])

        store.syncMessages([msg], tokenCount: nil, to: conv)

        let restored = conv.messages.sorted { $0.order < $1.order }.map(\.asChatMessage)
        XCTAssertEqual(restored.first?.toolCalls, [toolCall])
    }

    func testProjectRootPathRoundTripPersistsOnConversation() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        store.setProjectRootPath("/tmp/MyProject", for: conv)

        XCTAssertEqual(store.conversations.first?.projectRootPath, "/tmp/MyProject")
    }

    func testEmptyProjectRootPathClearsConversationValue() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        store.setProjectRootPath("/tmp/MyProject", for: conv)

        store.setProjectRootPath("   ", for: conv)

        XCTAssertNil(store.conversations.first?.projectRootPath)
    }

    func testWorkspaceToolsEnabledRoundTripPersistsOnConversation() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        store.setWorkspaceToolsEnabled(true, for: conv)

        XCTAssertEqual(store.conversations.first?.workspaceToolsEnabled, true)
    }

    func testWorkspaceToolsDisabledByDefault() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        XCTAssertFalse(conv.workspaceToolsEnabled)
    }

    func testWorkspaceMutatingToolsEnabledRoundTripPersistsOnConversation() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        store.setWorkspaceMutatingToolsEnabled(true, for: conv)

        XCTAssertEqual(store.conversations.first?.workspaceMutatingToolsEnabled, true)
    }

    func testWorkspaceMutatingToolsDisabledByDefault() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        XCTAssertFalse(conv.workspaceMutatingToolsEnabled)
    }

    // MARK: - Attachments

    func testAttachmentsRoundTripThroughSync() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let attachment = MessageAttachment(data: Data("img".utf8), mediaType: .png)
        let messages = [ChatMessage(role: "user", content: "see this", attachments: [attachment])]

        store.syncMessages(messages, tokenCount: nil, to: conv)

        let record = conv.messages.first
        XCTAssertNotNil(record?.attachmentsJSON)
        let restored = record?.asChatMessage
        XCTAssertEqual(restored?.attachments?.count, 1)
        XCTAssertEqual(restored?.attachments?.first?.mediaType, .png)
    }

    // MARK: - Pinning

    func testPinRoundTripPersistsOnConversation() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        store.setPinned(true, for: conv)

        XCTAssertEqual(store.conversations.first { $0.id == conv.id }?.isPinned, true)
    }

    func testUnpinnedByDefault() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        XCTAssertFalse(conv.isPinned)
    }

    func testPinnedConversationsSortBeforeUnpinned() {
        let older = store.createConversation(selectedModel: "a")
        Thread.sleep(forTimeInterval: 0.01)
        let newer = store.createConversation(selectedModel: "b")
        // Newest-first by default: newer, older
        XCTAssertEqual(store.conversations.first?.id, newer.id)

        store.setPinned(true, for: older)

        XCTAssertEqual(store.conversations.first?.id, older.id)
        XCTAssertEqual(store.conversations.last?.id, newer.id)
    }

    func testSortByTitleIsAlphabeticalPinnedFirst() {
        let pinned = store.createConversation(selectedModel: "a")
        store.setTitle("Zebra", for: pinned)
        let apple = store.createConversation(selectedModel: "b")
        store.setTitle("Apple", for: apple)
        let banana = store.createConversation(selectedModel: "c")
        store.setTitle("banana", for: banana)

        store.setPinned(true, for: pinned)
        store.resort(.title)

        XCTAssertEqual(store.conversations.map(\.title).first, "Zebra")
        XCTAssertEqual(store.conversations.dropFirst().map(\.title), ["Apple", "banana"])
    }

    func testSortByCreatedAtNewestFirst() {
        let first = store.createConversation(selectedModel: "a")
        Thread.sleep(forTimeInterval: 0.01)
        let second = store.createConversation(selectedModel: "b")

        store.resort(.createdAt)

        XCTAssertEqual(store.conversations.first?.id, second.id)
        XCTAssertEqual(store.conversations.last?.id, first.id)
    }

    // MARK: - Chat Parameters

    // MARK: - Search

    @MainActor
    private func seedConversation(store: ConversationStore, title: String, model: String, content: String) {
        let conv = store.createConversation(selectedModel: model)
        store.setTitle(title, for: conv)
        let record = MessageRecord.from(ChatMessage(role: "user", content: content), order: 0, tokens: nil)
        conv.messages.append(record)
    }

    func testSearchEmptyQueryReturnsAllConversations() {
        seedConversation(store: store, title: "Alpha", model: "m1", content: "hello world")
        seedConversation(store: store, title: "Beta", model: "m2", content: "other topic")

        XCTAssertEqual(store.search(query: "").count, 2)
        XCTAssertEqual(store.search(query: "   ").count, 2)
    }

    func testSearchMatchesTitleCaseInsensitively() {
        seedConversation(store: store, title: "Weather Planning", model: "m1", content: "hello")
        seedConversation(store: store, title: "Cooking", model: "m2", content: "stew")

        let results = store.search(query: "weather")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.title, "Weather Planning")
    }

    func testSearchMatchesMessageContent() {
        seedConversation(store: store, title: "Alpha", model: "m1", content: "Discussing QUANTUM tunneling")
        seedConversation(store: store, title: "Beta", model: "m2", content: "nothing relevant")

        let results = store.search(query: "quantum")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.title, "Alpha")
    }

    func testSearchMatchesModelName() {
        seedConversation(store: store, title: "Alpha", model: "gpt-test", content: "hello")
        seedConversation(store: store, title: "Beta", model: "gemini-test", content: "hello")

        XCTAssertEqual(store.search(query: "gemini").count, 1)
        XCTAssertEqual(store.search(query: "gemini").first?.title, "Beta")
    }

    func testChatParametersNilByDefault() {
        let conv = store.createConversation(selectedModel: "gpt-4")

        XCTAssertNil(conv.systemPrompt)
        XCTAssertNil(conv.temperature)
        XCTAssertNil(conv.maxTokens)
        XCTAssertNil(conv.includeReasoning)
    }

    func testChatParametersRoundTripPersistsOnConversation() throws {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let params = ChatParameters(
            systemPrompt: "You are a pirate.",
            temperature: 0.3,
            maxTokens: 2048,
            includeReasoning: false
        )

        store.setChatParameters(params, for: conv)

        let fetched = try XCTUnwrap(store.conversations.first { $0.id == conv.id })
        XCTAssertEqual(fetched.systemPrompt, "You are a pirate.")
        XCTAssertEqual(fetched.temperature, 0.3)
        XCTAssertEqual(fetched.maxTokens, 2048)
        XCTAssertEqual(fetched.includeReasoning, false)
    }

    func testDisablingWorkspaceToolsAlsoDisablesMutatingTools() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        store.setWorkspaceMutatingToolsEnabled(true, for: conv)
        XCTAssertTrue(conv.workspaceToolsEnabled)
        XCTAssertTrue(conv.workspaceMutatingToolsEnabled)

        store.setWorkspaceToolsEnabled(false, for: conv)

        XCTAssertFalse(conv.workspaceToolsEnabled)
        XCTAssertFalse(conv.workspaceMutatingToolsEnabled)
    }

    func testSyncMessagesShrinksExcessMessages() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        store.syncMessages(
            [
                ChatMessage(role: "user", content: "One"),
                ChatMessage(role: "assistant", content: "Two"),
                ChatMessage(role: "user", content: "Three")
            ],
            tokenCount: nil,
            to: conv
        )
        XCTAssertEqual(conv.messages.count, 3)

        store.syncMessages([ChatMessage(role: "user", content: "Only one")], tokenCount: nil, to: conv)

        let restored = conv.messages.sorted { $0.order < $1.order }.map(\.asChatMessage)
        XCTAssertEqual(restored.map(\.content), ["Only one"])
    }

    func testSyncMessagesAppliesUsageByMessageIDAndLastAssistantFallback() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let firstAssistant = ChatMessage(role: "assistant", content: "First")
        let secondAssistant = ChatMessage(role: "assistant", content: "Second")
        let explicitTokens = TokenCount(prompt: 100, completion: 20, total: 120)
        let fallbackTokens = TokenCount(prompt: 50, completion: 10, total: 60)

        store.syncMessages(
            [firstAssistant, secondAssistant],
            tokenCount: fallbackTokens,
            to: conv,
            usageByMessageID: [firstAssistant.id: explicitTokens]
        )

        let ordered = conv.messages.sorted { $0.order < $1.order }
        XCTAssertEqual(ordered[0].totalTokens, 120)
        XCTAssertEqual(ordered[1].totalTokens, 60)
    }

    func testSearchMatchesReasoningContent() {
        let conv = store.createConversation(selectedModel: "m1")
        store.setTitle("Alpha", for: conv)
        store.syncMessages(
            [ChatMessage(role: "assistant", content: "Answer", reasoningContent: "chain-of-thought-clue")],
            tokenCount: nil,
            to: conv
        )

        let results = store.search(query: "thought-clue")
        XCTAssertEqual(results.map(\.id), [conv.id])
    }

    func testImportArchiveCreatesConversationWithOrderedMessages() {
        let archive = ConversationArchive(
            title: "Imported Chat",
            selectedModel: "claude-sonnet-4-5",
            systemPrompt: "Be concise",
            temperature: 0.4,
            maxTokens: 1024,
            includeReasoning: false,
            messages: [
                ChatMessage(role: "user", content: "Hello"),
                ChatMessage(role: "assistant", content: "World")
            ]
        )

        let conv = store.importArchive(archive)

        XCTAssertEqual(conv.title, "Imported Chat")
        XCTAssertEqual(conv.selectedModel, "claude-sonnet-4-5")
        XCTAssertEqual(conv.systemPrompt, "Be concise")
        XCTAssertEqual(conv.temperature, 0.4)
        XCTAssertEqual(conv.maxTokens, 1024)
        XCTAssertEqual(conv.includeReasoning, false)
        let ordered = conv.messages.sorted { $0.order < $1.order }
        XCTAssertEqual(ordered.map(\.content), ["Hello", "World"])
    }
}
