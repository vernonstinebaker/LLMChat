import Foundation

/// Chat parameters that can be customized per conversation and persisted on
/// `ConversationRecord`.
struct ChatParameters: Equatable, Sendable {
    var systemPrompt: String
    var temperature: Double
    var maxTokens: Int
    var includeReasoning: Bool
}
