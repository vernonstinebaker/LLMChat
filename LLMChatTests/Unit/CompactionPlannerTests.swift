@testable import LLMChatKit
import XCTest

// MARK: - Compaction Planner Tests

final class CompactionPlannerTests: XCTestCase {
    private func user(_ text: String) -> ChatMessage {
        ChatMessage(role: "user", content: text)
    }

    private func assistant(_ text: String) -> ChatMessage {
        ChatMessage(role: "assistant", content: text)
    }

    private func assistantWithToolCall(_ name: String) -> ChatMessage {
        ChatMessage(
            role: "assistant",
            content: "",
            toolCalls: [ToolCall(id: "c-\(name)", name: name, argumentsJSON: "{}")]
        )
    }

    private func toolResult(_ name: String) -> ChatMessage {
        ChatMessage(role: "tool", content: "result", toolCallId: "c-\(name)", toolName: name)
    }

    func testRetainedTailStaysWithinTheBudget() {
        var messages: [ChatMessage] = [user("setup"), assistant("ok")]
        for index in 0 ..< 40 {
            messages.append(user("question \(index) " + String(repeating: "x", count: 400)))
            messages.append(assistant("answer \(index)"))
        }

        let budget = 1000
        let plan = CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 0.5,
            tokenBudget: budget
        )

        guard let plan else { return XCTFail("expected a plan") }
        let retainedTokens = TokenEstimator.estimate(
            plan.retained.map(\.content) + plan.retained.compactMap(\.reasoningContent)
        )
        XCTAssertLessThanOrEqual(
            retainedTokens,
            budget,
            "retained tail of \(retainedTokens) tokens exceeds the \(budget)-token budget"
        )
    }

    func testBelowThresholdReturnsNil() {
        let messages = [user("hi"), assistant("hello")]
        let plan = CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 0.5,
            tokenBudget: 100_000
        )
        XCTAssertNil(plan)
    }

    func testEmptyMessagesReturnsNil() {
        XCTAssertNil(CompactionPlanner.split(
            messages: [],
            systemPrompt: "",
            threshold: 0,
            tokenBudget: 1000
        ))
        XCTAssertNil(CompactionPlanner.split(
            messages: [],
            systemPrompt: "",
            threshold: 1,
            tokenBudget: 1000
        ))
    }

    func testThresholdBoundaryIsInclusive() {
        var messages: [ChatMessage] = [user("setup"), assistant("ok")]
        for index in 0 ..< 40 {
            messages.append(user("question \(index) " + String(repeating: "x", count: 400)))
            messages.append(assistant("answer \(index)"))
        }
        let used = TokenEstimator.estimate(
            messages.map(\.content) + messages.compactMap(\.reasoningContent)
        )

        XCTAssertNotNil(CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 1.0,
            tokenBudget: used
        ))
        XCTAssertNil(CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 1.0,
            tokenBudget: used + 1
        ))
    }

    func testSplitBeforeToolChainKeepsChainIntactInRetainedTail() throws {
        let messages: [ChatMessage] = [
            user("q0 " + String(repeating: "x", count: 2000)),
            assistant("a0"),
            user("use tools"),
            assistantWithToolCall("search"),
            toolResult("search"),
            assistant("final"),
            user("q1 " + String(repeating: "x", count: 400)),
            assistant("a1")
        ]

        let plan = try XCTUnwrap(CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 0.5,
            tokenBudget: 200
        ))

        XCTAssertEqual(plan.summarySource.map(\.role), ["user", "assistant"])
        XCTAssertEqual(Array(plan.retained.map(\.role).prefix(4)), ["user", "assistant", "tool", "assistant"])
        let retainedHasCall = plan.retained.contains { $0.toolCalls?.contains { $0.id == "c-search" } == true }
        let retainedHasResult = plan.retained.contains { $0.role == "tool" && $0.toolCallId == "c-search" }
        XCTAssertTrue(retainedHasCall)
        XCTAssertTrue(retainedHasResult)
    }

    func testSplitAfterCompletedToolChainEndsOnAssistantReply() throws {
        let messages: [ChatMessage] = [
            user("q0"),
            assistant("a0"),
            user("use tools " + String(repeating: "x", count: 400)),
            assistantWithToolCall("search"),
            ChatMessage(
                role: "tool",
                content: String(repeating: "y", count: 400),
                toolCallId: "c-search",
                toolName: "search"
            ),
            assistant("final"),
            user("q1 " + String(repeating: "x", count: 400)),
            assistant("a1")
        ]

        let plan = try XCTUnwrap(CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 0.5,
            tokenBudget: 200
        ))

        XCTAssertEqual(
            plan.summarySource.map(\.role),
            ["user", "assistant", "user", "assistant", "tool", "assistant"]
        )
        XCTAssertNil(plan.summarySource.last?.toolCalls)
        XCTAssertEqual(plan.retained.map(\.role), ["user", "assistant"])
    }

    func testAboveThresholdSplitsAtPairSafeBoundary() {
        var messages: [ChatMessage] = [user("setup"), assistant("ok")]
        for index in 0 ..< 40 {
            messages.append(user("question \(index) " + String(repeating: "x", count: 400)))
            messages.append(assistant("answer \(index)"))
        }

        let plan = CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 0.5,
            tokenBudget: 4000
        )

        let planValue = try? XCTUnwrap(plan)
        guard let planValue else { return }
        XCTAssertEqual(planValue.summarySource.first?.role, "user")
        XCTAssertEqual(planValue.retained.last?.role, "assistant")
        // Summary source ends on a completed turn
        XCTAssertNotEqual(planValue.summarySource.last?.role, "tool")
        if let lastToolCalls = planValue.summarySource.last?.toolCalls {
            XCTAssertTrue(lastToolCalls.isEmpty)
        }
        // Retained tail starts on a user turn
        XCTAssertEqual(planValue.retained.first?.role, "user")
    }

    func testSplitNeverSeparatesToolCallFromResult() {
        var messages: [ChatMessage] = [user("q0"), assistant("a0")]
        messages.append(user("use tools"))
        messages.append(assistantWithToolCall("search"))
        messages.append(toolResult("search"))
        messages.append(assistant("final"))

        // Aggressive threshold: compaction must keep the [user, assistant-call, tool, assistant-final]
        // chain intact in one side.
        let plan = CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 0.1,
            tokenBudget: 1_000_000
        )

        if let plan {
            let roles = plan.summarySource.map(\.role)
            let last = roles.last
            XCTAssertNotEqual(
                last,
                "assistant",
                "an assistant tool-call turn must not end the summary source without its results"
            )
            if let lastCalls = plan.summarySource.last?.toolCalls {
                XCTAssertTrue(lastCalls.isEmpty)
            }
            let tailRoles = plan.retained.map(\.role)
            XCTAssertFalse(tailRoles.contains("tool") && tailRoles.first == "tool")
        }
    }

    func testNoUserTurnMeansNoCompaction() {
        let messages = [assistant("only an answer")]
        let plan = CompactionPlanner.split(
            messages: messages,
            systemPrompt: "",
            threshold: 0.1,
            tokenBudget: 10
        )
        XCTAssertNil(plan)
    }

    func testSummaryRequestTextContainsTranscript() {
        let transcript = [user("hello"), assistant("world")]
        let text = CompactionPlanner.summaryRequestText(for: transcript)
        XCTAssertTrue(text.contains("hello"))
        XCTAssertTrue(text.contains("world"))
        XCTAssertTrue(text.lowercased().contains("summar"))
    }
}
