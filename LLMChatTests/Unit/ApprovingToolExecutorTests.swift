@testable import LLMChat
import LLMChatKit
import XCTest

// MARK: - Approving Tool Executor Tests

final class ApprovingToolExecutorTests: XCTestCase {
    private final class RecordingExecutor: ToolExecutor, @unchecked Sendable {
        private let lock = NSLock()
        private var recordedCalls: [ToolCall] = []
        let result = "executed"

        var calls: [ToolCall] {
            lock.withLock { recordedCalls }
        }

        func executeToolCall(_ toolCall: ToolCall) async throws -> String {
            lock.withLock { recordedCalls.append(toolCall) }
            return result
        }
    }

    func testApproveExecutesWrappedTool() async throws {
        let wrapped = RecordingExecutor()
        let executor = ApprovingToolExecutor(
            wrapping: wrapped,
            mutatingToolNames: ["write_file"]
        ) { _ in
            true
        }

        let call = ToolCall(id: "c1", name: "write_file", argumentsJSON: "{}")
        let result = try await executor.executeToolCall(call)

        XCTAssertEqual(result, "executed")
        XCTAssertEqual(wrapped.calls.count, 1)
    }

    func testDenyReturnsErrorWithoutExecuting() async throws {
        let wrapped = RecordingExecutor()
        let executor = ApprovingToolExecutor(
            wrapping: wrapped,
            mutatingToolNames: ["write_file"]
        ) { _ in
            false
        }

        let call = ToolCall(id: "c1", name: "write_file", argumentsJSON: "{}")
        let result = try await executor.executeToolCall(call)

        XCTAssertTrue(result.localizedCaseInsensitiveContains("denied"))
        XCTAssertTrue(wrapped.calls.isEmpty)
    }

    func testReadOnlyToolsBypassApproval() async throws {
        let wrapped = RecordingExecutor()
        let executor = ApprovingToolExecutor(
            wrapping: wrapped,
            mutatingToolNames: ["write_file"]
        ) { _ in
            XCTFail("Read-only tools must not trigger approval")
            return false
        }

        let call = ToolCall(id: "c1", name: "read_file", argumentsJSON: "{}")
        let result = try await executor.executeToolCall(call)

        XCTAssertEqual(result, "executed")
        XCTAssertEqual(wrapped.calls.count, 1)
    }
}
