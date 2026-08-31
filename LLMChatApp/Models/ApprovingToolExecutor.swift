import Foundation
import LLMChatKit

// MARK: - Approving Tool Executor

/// Wraps a `ToolExecutor` and requires user approval before mutating tool
/// calls run. Read-only tools pass through untouched.
final class ApprovingToolExecutor: ToolExecutor, @unchecked Sendable {
    private let wrapped: any ToolExecutor
    private let mutatingToolNames: Set<String>
    private let approvalHandler: @Sendable (ToolCall) async -> Bool

    init(
        wrapping: some ToolExecutor,
        mutatingToolNames: Set<String>,
        approvalHandler: @escaping @Sendable (ToolCall) async -> Bool
    ) {
        wrapped = wrapping
        self.mutatingToolNames = mutatingToolNames
        self.approvalHandler = approvalHandler
    }

    func executeToolCall(_ toolCall: ToolCall) async throws -> String {
        guard mutatingToolNames.contains(toolCall.name) else {
            return try await wrapped.executeToolCall(toolCall)
        }
        guard await approvalHandler(toolCall) else {
            return #"{"error":"Denied by user: \#(toolCall.name) was not executed"}"#
        }
        return try await wrapped.executeToolCall(toolCall)
    }
}

// MARK: - Pending Approval

/// A mutating tool call awaiting a user decision, with the continuation that
/// resumes the agent loop once the user answers.
struct PendingToolApproval: Identifiable {
    let id = UUID()
    let conversationID: UUID
    let toolCall: ToolCall
    let continuation: CheckedContinuation<Bool, Never>
}

extension AppState {
    static let mutatingToolNames: Set<String> = [
        "write_file", "edit_file"
    ]

    /// Present an approval prompt for `toolCall` and suspend until the user
    /// decides. Auto-approves in UI-test environments where no approval UI
    /// can be shown.
    func requestToolApproval(_ toolCall: ToolCall, for conversationID: UUID) async -> Bool {
        guard !Self.isTestEnvironment else { return true }
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let pending = PendingToolApproval(
                conversationID: conversationID,
                toolCall: toolCall,
                continuation: continuation
            )
            pendingToolApprovals[conversationID, default: []].append(pending)
        }
    }

    func resolveToolApproval(_ pending: PendingToolApproval, approved: Bool, alwaysAllow: Bool = false) {
        guard var queue = pendingToolApprovals[pending.conversationID] else { return }
        guard let index = queue.firstIndex(where: { $0.id == pending.id }) else { return }
        queue.remove(at: index)
        pendingToolApprovals[pending.conversationID] = queue.isEmpty ? nil : queue
        if
            alwaysAllow,
            let conversation = conversationStore.conversations.first(where: { $0.id == pending.conversationID })
        {
            conversation.mutatingToolApprovalGranted = true
        }
        pending.continuation.resume(returning: approved || alwaysAllow)
    }

    var mutatingApprovalGrantedForCurrentConversation: Bool {
        currentConversation?.mutatingToolApprovalGranted ?? false
    }
}
