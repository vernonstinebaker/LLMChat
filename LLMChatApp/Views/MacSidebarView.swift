#if os(macOS)
    import LLMChatKit
    import SwiftUI

    // MARK: - Mac Sidebar View (history only)

    struct MacSidebarView: View {
        @Environment(AppState.self) private var appState
        @State private var selectedConversationID: UUID?
        @State private var searchText = ""

        private var filteredConversations: [ConversationRecord] {
            guard !searchText.isEmpty else { return appState.conversationStore.conversations }
            return appState.conversationStore.conversations.filter {
                $0.title.localizedCaseInsensitiveContains(searchText)
            }
        }

        var body: some View {
            List(selection: $selectedConversationID) {
                if filteredConversations.isEmpty {
                    Text(
                        appState.conversationStore.conversations.isEmpty
                            ? "No conversations yet"
                            : "No results"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 20)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(filteredConversations, id: \.id) { conv in
                        ConversationSidebarRow(conversation: conv)
                            .tag(conv.id)
                            .contextMenu {
                                Button(role: .destructive) {
                                    appState.deleteConversation(conv)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
            }
            .listStyle(.sidebar)
            .searchable(
                text: $searchText,
                placement: .sidebar,
                prompt: "Search conversations…"
            )
            .onAppear {
                selectedConversationID = appState.currentConversationID
            }
            .onChange(of: appState.currentConversationID) { _, newID in
                if newID != selectedConversationID {
                    selectedConversationID = newID
                }
            }
            .onChange(of: selectedConversationID) { _, newID in
                guard
                    let newID,
                    newID != appState.currentConversationID,
                    let conv = appState.conversationStore.conversations.first(where: { $0.id == newID }) else { return }
                appState.loadConversation(conv)
            }
        }
    }

    // MARK: - Sidebar Row

    private struct ConversationSidebarRow: View {
        let conversation: ConversationRecord

        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(.subheadline)
                    .lineLimit(1)
                Text(conversation.updatedAt, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 2)
        }
    }
#endif
