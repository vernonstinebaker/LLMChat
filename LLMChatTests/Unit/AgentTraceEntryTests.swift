@testable import LLMChat
import LLMChatKit
import XCTest

final class AgentTraceEntryTests: XCTestCase {
    func testBuildPreservesExecutionOrderAcrossAssistantToolsAndResults() {
        let weatherCall = ToolCall(id: "call_weather", name: "get_weather", argumentsJSON: #"{"city":"SF"}"#)
        let searchCall = ToolCall(id: "call_search", name: "search", argumentsJSON: #"{"query":"weather"}"#)
        let messages = [
            ChatMessage(role: "user", content: "What is the weather?"),
            ChatMessage(role: "assistant", content: "", toolCalls: [weatherCall, searchCall]),
            ChatMessage(role: "tool", content: "Sunny", toolCallId: "call_weather", toolName: "get_weather"),
            ChatMessage(role: "assistant", content: "It is sunny.")
        ]

        let entries = AgentTraceEntry.build(from: messages)

        XCTAssertEqual(entries, [
            .user("What is the weather?"),
            .toolCall(weatherCall),
            .toolCall(searchCall),
            .toolResult(name: "get_weather", content: "Sunny", toolCallId: "call_weather"),
            .assistant("It is sunny.")
        ])
    }

    func testBuildSkipsEmptyAssistantTranscriptPlaceholdersWithoutToolCalls() {
        let messages = [
            ChatMessage(role: "assistant", content: ""),
            ChatMessage(role: "assistant", content: "Final answer")
        ]

        let entries = AgentTraceEntry.build(from: messages)

        XCTAssertEqual(entries, [.assistant("Final answer")])
    }

    func testBuildIncludesReasoningPreviewWhenPresent() {
        let messages = [
            ChatMessage(role: "assistant", content: "4", reasoningContent: "step 1 step 2")
        ]

        let entries = AgentTraceEntry.build(from: messages)

        XCTAssertEqual(entries, [
            .assistant("4", reasoning: "step 1 step 2")
        ])
    }
}
