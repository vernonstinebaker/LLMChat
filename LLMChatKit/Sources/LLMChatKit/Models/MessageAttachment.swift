import Foundation

/// An image attached to a user message, held as raw bytes with its media
/// type. Providers receive base64-encoded data in their own wire format.
public struct MessageAttachment: Codable, Equatable, Hashable, Sendable, Identifiable {
    public enum MediaType: String, Codable, Sendable, CaseIterable {
        case jpeg = "image/jpeg"
        case png = "image/png"
        case gif = "image/gif"
        case webp = "image/webp"
    }

    /// Attachments above this size are rejected before upload.
    public static let maxBytes = 4_000_000

    public let id: UUID
    public let data: Data
    public let mediaType: MediaType

    public init(id: UUID = UUID(), data: Data, mediaType: MediaType) {
        self.id = id
        self.data = data
        self.mediaType = mediaType
    }

    public var base64: String {
        data.base64EncodedString()
    }

    /// OpenAI-style data URL for inline image content parts.
    public var dataURL: String {
        "data:\(mediaType.rawValue);base64,\(base64)"
    }

    public var exceedsMaxBytes: Bool {
        data.count > Self.maxBytes
    }
}
