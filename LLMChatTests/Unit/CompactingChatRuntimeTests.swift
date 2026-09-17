@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - Compacting Chat Runtime Tests

final class CompactingChatRuntimeTests: XCTestCase {
    private func largeUserTurn(_ index: Int) -> ChatMessage {
        ChatMessage(role: "user", content: "question \(index) " + String(repeating: "x", count: 600))
    }

    private func makeMessages() -> [ChatMessage] {
        var messages = [ChatMessage(role: "system", content: "be helpful")]
        messages.append(ChatMessage(role: "user", content: "setup"))
        messages.append(ChatMessage(role: "assistant", content: "ready"))
        for index in 0 ..< 30 {
            messages.append(largeUserTurn(index))
            messages.append(ChatMessage(role: "assistant", content: "answer \(index)"))
        }
        return messages
    }

    private func makeRequest() -> ChatCompletionRequest {
        ChatCompletionRequest(model: "m", messages: makeMessages())
    }

    func testDisabledCompactionPassesRequestThrough() async throws {
        let recorder = RequestRecorder()
        let base = RecordingChatRuntime(onStream: recorder.record)
        let runtime = CompactingChatRuntime(
            base: base,
            summarizer: { _ in
                XCTFail("Summarizer must not run when compaction is disabled")
                return ""
            },
            settingsProvider: { CompactionSettings(enabled: false, threshold: 0.1, tokenBudget: 1000) }
        )

        _ = try await collect(from: runtime, request: makeRequest())

        let captured = try XCTUnwrap(recorder.lastRequest)
        XCTAssertEqual(captured.messages.count, makeMessages().count)
    }

    func testEnabledCompactionSendsSummaryAndRetainedTail() async throws {
        let recorder = RequestRecorder()
        let base = RecordingChatRuntime(onStream: recorder.record)
        let runtime = CompactingChatRuntime(
            base: base,
            summarizer: { source in
                "Summary of \(source.count) turns"
            },
            settingsProvider: { CompactionSettings(enabled: true, threshold: 0.1, tokenBudget: 1000) }
        )

        _ = try await collect(from: runtime, request: makeRequest())

        let captured = try XCTUnwrap(recorder.lastRequest)
        let roles = captured.messages.map(\.role)
        XCTAssertEqual(roles.first, "system")
        XCTAssertTrue(roles.contains("user"))

        let summaryMessage = captured.messages.first {
            $0.role == "user" && $0.content.contains("[Earlier conversation summary]")
        }
        XCTAssertNotNil(summaryMessage)
        XCTAssertTrue(summaryMessage?.content.contains("Summary of") == true)
        // The tail keeps the most recent exchange
        XCTAssertEqual(captured.messages.last?.content, "answer 29")
        // And the original oversized turns are gone
        XCTAssertFalse(captured.messages.contains { $0.content.contains("question 0 ") })
    }

    func testSummarizerFailureRefusesToSendUncompactedTranscript() async {
        let recorder = RequestRecorder()
        let base = RecordingChatRuntime(onStream: recorder.record)
        struct Boom: Error {}
        let runtime = CompactingChatRuntime(
            base: base,
            summarizer: { _ in throw Boom() },
            settingsProvider: { CompactionSettings(enabled: true, threshold: 0.1, tokenBudget: 1000) }
        )

        do {
            _ = try await collect(from: runtime, request: makeRequest())
            XCTFail("expected the runtime to refuse an uncompacted oversized request")
        } catch {
            XCTAssertNil(
                recorder.lastRequest,
                "a failed summarizer must not send the uncompacted transcript"
            )
        }
    }

    func testEmptySummaryRefusesToSendUncompactedTranscript() async {
        let recorder = RequestRecorder()
        let base = RecordingChatRuntime(onStream: recorder.record)
        let runtime = CompactingChatRuntime(
            base: base,
            summarizer: { _ in "" },
            settingsProvider: { CompactionSettings(enabled: true, threshold: 0.1, tokenBudget: 1000) }
        )

        do {
            _ = try await collect(from: runtime, request: makeRequest())
            XCTFail("expected the runtime to refuse an uncompacted oversized request")
        } catch {
            XCTAssertNil(
                recorder.lastRequest,
                "an empty summary must not send the uncompacted transcript"
            )
        }
    }

    private final class RequestRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [ChatCompletionRequest] = []

        var lastRequest: ChatCompletionRequest? {
            lock.withLock { requests.last }
        }

        func record(_ request: ChatCompletionRequest) {
            lock.withLock { requests.append(request) }
        }
    }

    private struct RecordingChatRuntime: ChatRuntime {
        var onStream: @Sendable (ChatCompletionRequest) -> Void

        func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
            onStream(request)
            return AsyncThrowingStream { continuation in
                continuation.yield(.contentDelta("ok"))
                continuation.finish()
            }
        }
    }

    // MARK: - Helpers

    private func collect(
        from runtime: any ChatRuntime,
        request: ChatCompletionRequest
    ) async throws -> [ChatRuntimeEvent] {
        var events: [ChatRuntimeEvent] = []
        for try await event in runtime.stream(request) {
            events.append(event)
        }
        return events
    }
}
