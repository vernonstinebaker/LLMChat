import Foundation
import SwiftData

/// Persistent record of a single conversation.
///
/// SwiftData manages the schema from these `@Model` annotations; no `.xcdatamodel`
/// file is required.  The cascade delete rule ensures that deleting a conversation
/// automatically removes all of its child `MessageRecord` rows.
@Model
final class ConversationRecord {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var selectedModel: String
    /// JSON-encoded `[UUID]` for this conversation's active MCP server selections.
    var mcpServersJSON: String = "[]"
    var projectRootPath: String?
    var workspaceToolsEnabled: Bool
    var workspaceMutatingToolsEnabled: Bool
    /// Pinned conversations sort above all others in lists.
    var isPinned: Bool = false
    /// Provider profile this conversation's model was selected from — requests
    /// route to it so a model id always reaches the endpoint that serves it.
    var providerProfileID: UUID?
    /// "Always allow" for mutating workspace tools on this conversation.
    var mutatingToolApprovalGranted: Bool = false
    /// Per-conversation chat parameters; `nil` means "never customized" and the
    /// view model defaults apply.
    var systemPrompt: String?
    var temperature: Double?
    var maxTokens: Int?
    var includeReasoning: Bool?

    @Relationship(deleteRule: .cascade) var messages: [MessageRecord] = []

    init(
        id: UUID = UUID(),
        title: String,
        selectedModel: String,
        projectRootPath: String? = nil,
        workspaceToolsEnabled: Bool = false,
        workspaceMutatingToolsEnabled: Bool = false
    ) {
        self.id = id
        self.title = title
        createdAt = Date()
        updatedAt = Date()
        self.selectedModel = selectedModel
        self.projectRootPath = projectRootPath
        self.workspaceToolsEnabled = workspaceToolsEnabled
        self.workspaceMutatingToolsEnabled = workspaceMutatingToolsEnabled
    }
}
