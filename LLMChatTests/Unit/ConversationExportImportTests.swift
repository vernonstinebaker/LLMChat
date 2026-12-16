@testable import LLMChat
import LLMChatKit
import SwiftData
import XCTest

// MARK: - Conversation Export/Import Tests

@MainActor
final class ConversationExportImportTests: XCTestCase {
    private func makeMessages() -> [ChatMessage] {
        [
            ChatMessage(role: "user", content: "What's the weather?"),
            ChatMessage(
                role: "assistant",
                content: "It is sunny.",
                reasoningContent: "Checking the forecast.",
                toolCalls: [ToolCall(id: "call_1", name: "get_weather", argumentsJSON: #"{"city":"SF"}"#)]
            ),
            ChatMessage(role: "tool", content: "Sunny, 21C", toolCallId: "call_1", toolName: "get_weather")
        ]
    }

    // MARK: - Markdown Exporter

    func testMarkdownExportIncludesTitleHeaderAndMetadata() {
        let markdown = ConversationMarkdownExporter.export(
            title: "Weather Chat",
            model: "test-model",
            date: Date(timeIntervalSince1970: 1_800_000_000),
            messages: makeMessages()
        )

        XCTAssertTrue(markdown.hasPrefix("# Weather Chat"))
        XCTAssertTrue(markdown.contains("test-model"))
    }

    func testMarkdownExportRendersRolesAndReasoning() {
        let markdown = ConversationMarkdownExporter.export(
            title: "T",
            model: "m",
            date: Date(),
            messages: makeMessages()
        )

        XCTAssertTrue(markdown.contains("## User"))
        XCTAssertTrue(markdown.contains("What's the weather?"))
        XCTAssertTrue(markdown.contains("## Assistant"))
        XCTAssertTrue(markdown.contains("It is sunny."))
        XCTAssertTrue(markdown.contains("> Checking the forecast."))
    }

    func testMarkdownExportRendersToolCallsAndResults() {
        let markdown = ConversationMarkdownExporter.export(
            title: "T",
            model: "m",
            date: Date(),
            messages: makeMessages()
        )

        XCTAssertTrue(markdown.contains("get_weather"))
        XCTAssertTrue(markdown.contains("city"))
        XCTAssertTrue(markdown.contains("SF"))
        XCTAssertTrue(markdown.contains("Sunny, 21C"))
    }

    func testMarkdownExportHandlesEmptyConversation() {
        let markdown = ConversationMarkdownExporter.export(
            title: "Empty",
            model: "m",
            date: Date(),
            messages: []
        )

        XCTAssertTrue(markdown.hasPrefix("# Empty"))
    }

    func testMarkdownExportRendersSystemAndUnknownRolesAsGenericHeaders() {
        let messages = [
            ChatMessage(role: "system", content: "You are a helpful assistant."),
            ChatMessage(role: "custom", content: "A custom role message.")
        ]
        let markdown = ConversationMarkdownExporter.export(
            title: "T",
            model: "m",
            date: Date(),
            messages: messages
        )

        XCTAssertTrue(markdown.contains("## System"))
        XCTAssertTrue(markdown.contains("You are a helpful assistant."))
        XCTAssertTrue(markdown.contains("## Custom"))
        XCTAssertTrue(markdown.contains("A custom role message."))
    }

    // MARK: - Archive Round Trip

    func testArchiveEncodeDecodeRoundTrip() throws {
        let archive = ConversationArchive(
            title: "Weather Chat",
            selectedModel: "test-model",
            systemPrompt: "Be brief.",
            temperature: 0.5,
            maxTokens: 1024,
            includeReasoning: false,
            messages: makeMessages()
        )
        let data = try archive.encodedData()
        let decoded = try ConversationArchive.decoded(from: data)

        XCTAssertEqual(decoded.version, ConversationArchive.currentVersion)
        XCTAssertEqual(decoded.title, "Weather Chat")
        XCTAssertEqual(decoded.selectedModel, "test-model")
        XCTAssertEqual(decoded.systemPrompt, "Be brief.")
        XCTAssertEqual(decoded.temperature, 0.5)
        XCTAssertEqual(decoded.maxTokens, 1024)
        XCTAssertEqual(decoded.includeReasoning, false)
        XCTAssertEqual(decoded.messages.count, 3)
        XCTAssertEqual(decoded.messages[1].reasoningContent, "Checking the forecast.")
        XCTAssertEqual(decoded.messages[1].toolCalls?.first?.name, "get_weather")
        XCTAssertEqual(decoded.messages[2].toolCallId, "call_1")
    }

    func testArchiveDecodeGarbageThrows() {
        XCTAssertThrowsError(try ConversationArchive.decoded(from: Data("{not json".utf8)))
    }

    func testArchiveDecodeWrongVersionThrows() throws {
        let json = #"{"version":999,"title":"T","messages":[]}"#
        XCTAssertThrowsError(try ConversationArchive.decoded(from: Data(json.utf8)))
    }

    // MARK: - Import Into Store

    func testImportArchiveCreatesConversationWithMessages() throws {
        let container = try ModelContainer(
            for: ConversationRecord.self, MessageRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let store = ConversationStore(modelContext: container.mainContext)
        let archive = ConversationArchive(
            title: "Imported",
            selectedModel: "test-model",
            systemPrompt: nil,
            temperature: nil,
            maxTokens: nil,
            includeReasoning: nil,
            messages: makeMessages()
        )

        let conversation = try store.importArchive(archive)

        XCTAssertEqual(store.conversations.count, 1)
        XCTAssertEqual(conversation.title, "Imported")
        XCTAssertEqual(conversation.selectedModel, "test-model")
        let messages = conversation.messages.sorted { $0.order < $1.order }
        XCTAssertEqual(messages.count, 3)
        XCTAssertEqual(messages[0].role, "user")
        XCTAssertEqual(messages[1].reasoningContent, "Checking the forecast.")
        XCTAssertEqual(messages[2].toolName, "get_weather")
    }
}
