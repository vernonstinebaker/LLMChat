@testable import LLMChat
import LLMChatKit
import SwiftData
import XCTest

// MARK: - Usage Summary Tests

@MainActor
final class UsageSummaryTests: XCTestCase {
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

    @discardableResult
    private func seedConversation(
        title: String,
        model: String,
        assistantTurns: [(prompt: Int, completion: Int, total: Int)]
    ) -> ConversationRecord {
        let conv = store.createConversation(selectedModel: model)
        store.setTitle(title, for: conv)
        for (index, turn) in assistantTurns.enumerated() {
            let tokens = TokenCount(prompt: turn.prompt, completion: turn.completion, total: turn.total)
            let record = MessageRecord.from(
                ChatMessage(role: "assistant", content: "reply \(index)"),
                order: index,
                tokens: tokens
            )
            conv.messages.append(record)
        }
        return conv
    }

    func testSummaryTotalsAcrossConversationsAndModels() {
        seedConversation(
            title: "A",
            model: "model-a",
            assistantTurns: [(100, 50, 150), (10, 5, 15)]
        )
        seedConversation(
            title: "B",
            model: "model-b",
            assistantTurns: [(200, 100, 300)]
        )
        seedConversation(
            title: "NoUsage",
            model: "model-a",
            assistantTurns: []
        )

        let summary = UsageSummary.summarize(conversations: store.conversations)

        XCTAssertEqual(summary.promptTokens, 310)
        XCTAssertEqual(summary.completionTokens, 155)
        XCTAssertEqual(summary.totalTokens, 465)
        XCTAssertEqual(summary.turns, 3)

        XCTAssertEqual(summary.byModel.count, 2)
        let modelA = summary.byModel.first { $0.key == "model-a" }
        XCTAssertEqual(modelA?.turns, 2)
        XCTAssertEqual(modelA?.totalTokens, 165)
        let modelB = summary.byModel.first { $0.key == "model-b" }
        XCTAssertEqual(modelB?.totalTokens, 300)

        XCTAssertEqual(summary.byDay.count, 1)
        XCTAssertEqual(summary.byDay.first?.totalTokens, 465)
    }

    func testCostUsesFirstMatchingPrice() {
        let summary = UsageSummary(
            promptTokens: 1_000_000,
            completionTokens: 1_000_000,
            totalTokens: 2_000_000,
            turns: 1,
            byModel: [
                UsageSummary.Bucket(
                    key: "vendor/model-x",
                    promptTokens: 1_000_000,
                    completionTokens: 1_000_000,
                    totalTokens: 2_000_000,
                    turns: 1
                )
            ],
            byDay: []
        )
        let prices = [
            ModelPricing(modelSubstring: "model-x", inputDollarsPerMillion: 3.0, outputDollarsPerMillion: 15.0)
        ]

        XCTAssertEqual(summary.cost(prices: prices), 18.0, accuracy: 0.0001)
    }

    func testCostIsZeroWithoutMatchingPrice() {
        let summary = UsageSummary(
            promptTokens: 100,
            completionTokens: 100,
            totalTokens: 200,
            turns: 1,
            byModel: [
                UsageSummary.Bucket(
                    key: "unknown-model",
                    promptTokens: 100,
                    completionTokens: 100,
                    totalTokens: 200,
                    turns: 1
                )
            ],
            byDay: []
        )

        XCTAssertEqual(summary.cost(prices: []), 0.0)
    }

    func testSyncMessagesPersistsPerMessageUsage() {
        let conv = store.createConversation(selectedModel: "gpt-4")
        let userMessage = ChatMessage(role: "user", content: "q")
        let firstAssistant = ChatMessage(role: "assistant", content: "a1")
        let secondAssistant = ChatMessage(role: "assistant", content: "a2")
        let messages = [userMessage, firstAssistant, secondAssistant]
        let usage: [UUID: TokenCount] = [
            firstAssistant.id: TokenCount(prompt: 10, completion: 5, total: 15),
            secondAssistant.id: TokenCount(prompt: 20, completion: 8, total: 28)
        ]

        store.syncMessages(messages, tokenCount: usage[secondAssistant.id], to: conv, usageByMessageID: usage)

        let records = conv.messages.sorted { $0.order < $1.order }
        XCTAssertEqual(records[1].totalTokens, 15)
        XCTAssertEqual(records[1].promptTokens, 10)
        XCTAssertEqual(records[2].totalTokens, 28)
        XCTAssertEqual(records[2].completionTokens, 8)
    }
}
