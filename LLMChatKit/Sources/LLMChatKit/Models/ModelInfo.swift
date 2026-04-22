import Foundation

/// Metadata about a single model available on a provider.
public struct ModelInfo: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let object: String
    public let created: Int
    public let ownedBy: String

    enum CodingKeys: String, CodingKey {
        case id, object, created
        case ownedBy = "owned_by"
    }

    public init(id: String, object: String = "model", created: Int = 0, ownedBy: String = "") {
        self.id = id
        self.object = object
        self.created = created
        self.ownedBy = ownedBy
    }

    /// The last path component of the model id, used as a display name.
    public var displayName: String {
        id.components(separatedBy: "/").last ?? id
    }

    /// Everything before the last `/`, or `nil` for flat ids.
    public var namespace: String? {
        let parts = id.components(separatedBy: "/")
        return parts.count > 1 ? parts.dropLast().joined(separator: "/") : nil
    }
}

/// Wire format of the `/models` list endpoint.
public struct ModelListResponse: Codable, Sendable {
    public let object: String
    public let data: [ModelInfo]
}
