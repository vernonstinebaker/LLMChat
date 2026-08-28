import Foundation

/// How conversation lists are ordered (pinned conversations always float to
/// the top first).
enum ConversationSortOrder: String, CaseIterable, Identifiable {
    case recentlyUpdated
    case createdAt
    case title

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .recentlyUpdated: "Recently Updated"
        case .createdAt: "Date Created"
        case .title: "Title"
        }
    }
}
