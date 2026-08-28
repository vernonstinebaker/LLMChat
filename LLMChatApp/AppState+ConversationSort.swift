import Foundation

// MARK: - AppState Conversation Sort

extension AppState {
    func loadConversationSortOrder() {
        let raw = UserDefaults.standard.string(forKey: Self.conversationSortDefaultsKey)
        conversationSortOrder = ConversationSortOrder(rawValue: raw ?? "") ?? .recentlyUpdated
        conversationStore.resort(conversationSortOrder)
    }

    func togglePinned(for conversation: ConversationRecord) {
        conversationStore.setPinned(!conversation.isPinned, for: conversation)
    }
}
