import Foundation

public protocol ToolExecutor: Sendable {
    func executeToolCall(_ toolCall: ToolCall) async throws -> String
}
