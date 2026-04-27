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

    func testPresentationShowsEmptyStateOnlyWithoutEntriesOrRunningTools() {
        XCTAssertTrue(AgentTracePresentation.showsEmptyState(entries: [], streamingToolCalls: []))

        let runningTool = ToolCall(id: "call_1", name: "search_files", argumentsJSON: "{}")
        XCTAssertFalse(AgentTracePresentation.showsEmptyState(entries: [], streamingToolCalls: [runningTool]))
        XCTAssertFalse(AgentTracePresentation.showsEmptyState(entries: [.user("Hello")], streamingToolCalls: []))
    }

    func testPresentationShowsWaitingStateOnlyWhileStreamingWithoutRunningTools() {
        XCTAssertTrue(AgentTracePresentation.showsWaitingState(
            entries: [.assistant("Working")],
            isStreaming: true,
            streamingToolCalls: []
        ))

        let runningTool = ToolCall(id: "call_1", name: "read_file", argumentsJSON: "{}")
        XCTAssertFalse(AgentTracePresentation.showsWaitingState(
            entries: [.assistant("Working")],
            isStreaming: true,
            streamingToolCalls: [runningTool]
        ))
        XCTAssertFalse(AgentTracePresentation.showsWaitingState(
            entries: [],
            isStreaming: true,
            streamingToolCalls: []
        ))
        XCTAssertFalse(AgentTracePresentation.showsWaitingState(
            entries: [.assistant("Working")],
            isStreaming: false,
            streamingToolCalls: []
        ))
    }

    func testPresentationSubtitleIncludesRunningToolCounts() {
        let toolCalls = [
            ToolCall(id: "call_1", name: "read_file", argumentsJSON: "{}"),
            ToolCall(id: "call_2", name: "search_files", argumentsJSON: "{}")
        ]

        let subtitle = AgentTracePresentation.subtitle(
            for: [.user("Summarize"), .toolCall(toolCalls[0])],
            isStreaming: true,
            streamingToolCalls: toolCalls
        )

        XCTAssertEqual(subtitle, "2 recorded steps, 2 running tools")
    }

    func testPresentationSubtitleUsesEmptyAndRecordedStates() {
        XCTAssertEqual(
            AgentTracePresentation.subtitle(for: [], isStreaming: false, streamingToolCalls: []),
            "Inspect assistant turns, tool calls, and tool results here."
        )
        XCTAssertEqual(
            AgentTracePresentation.subtitle(
                for: [.assistant("Done")],
                isStreaming: false,
                streamingToolCalls: []
            ),
            "1 recorded execution step"
        )
    }
}
