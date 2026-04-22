import Foundation

/// A single chat message with optional reasoning content.
///
/// Used both as an in-memory model (with `id` for `Identifiable`) and
/// as the wire format for the `/chat/completions` API.  The `id` field
/// is excluded from encoding/decoding via custom `CodingKeys`.
public struct ChatMessage: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var role: String
    public var content: String
    public var reasoningContent: String?

    enum CodingKeys: String, CodingKey {
        case role, content
        case reasoningContent = "reasoning_content"
    }

    public init(id: UUID = UUID(), role: String, content: String, reasoningContent: String? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.reasoningContent = reasoningContent
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = UUID()
        role = try container.decode(String.self, forKey: .role)
        content = try container.decode(String.self, forKey: .content)
        reasoningContent = try container.decodeIfPresent(String.self, forKey: .reasoningContent)
    }
}
