import SwiftUI

@MainActor
struct ConversationHistoryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var renamingConversation: ConversationRecord?
    @State private var renameText = ""
    @State private var searchText = ""

    private var filteredConversations: [ConversationRecord] {
        guard !searchText.isEmpty else { return appState.conversationStore.conversations }
        return appState.conversationStore.conversations.filter {
            $0.title.localizedCaseInsensitiveContains(searchText)
                || $0.selectedModel.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if appState.conversationStore.conversations.isEmpty {
                    ContentUnavailableView(
                        "No History",
                        systemImage: "clock",
                        description: Text("Your conversations will appear here.")
                    )
                } else if filteredConversations.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    conversationList
                }
            }
            .navigationTitle("History")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .searchable(text: $searchText, prompt: "Search conversations…")
        }
        .sheet(item: $renamingConversation) { conv in
            NavigationStack {
                Form {
                    TextField("Title", text: $renameText)
                    #if os(iOS)
                        .textInputAutocapitalization(.sentences)
                    #endif
                }
                .navigationTitle("Rename")
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") {
                                renamingConversation = nil
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                                if !trimmed.isEmpty {
                                    appState.renameConversation(conv, to: trimmed)
                                }
                                renamingConversation = nil
                            }
                            .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
            }
            .onAppear { renameText = conv.title }
        }
    }

    // MARK: - List

    private var conversationList: some View {
        List {
            Section {
                ForEach(filteredConversations) { conv in
                    Button {
                        appState.loadConversation(conv)
                        dismiss()
                    } label: {
                        ConversationRow(
                            conversation: conv,
                            isCurrent: conv.id == appState.currentConversationID
                        )
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            appState.deleteConversation(conv)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        Button {
                            renamingConversation = conv
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        .tint(.indigo)
                    }
                }
            } header: {
                Text("\(filteredConversations.count) Conversation\(filteredConversations.count == 1 ? "" : "s")")
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #else
        .listStyle(.inset)
        #endif
    }
}

// MARK: - Row

private struct ConversationRow: View {
    let conversation: ConversationRecord
    let isCurrent: Bool

    private var hasModelMetadata: Bool {
        !conversation.selectedModel.isEmpty
    }

    private var hasToolMetadata: Bool {
        mcpServerCount > 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(conversation.title)
                    .font(.subheadline)
                    .fontWeight(isCurrent ? .semibold : .regular)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if conversation.title == "New Conversation" {
                    rowBadge(title: "Draft")
                }

                Spacer(minLength: 0)

                if isCurrent {
                    rowBadge(title: "Current", emphasized: true)
                }
            }

            HStack(spacing: 6) {
                if hasModelMetadata {
                    Text(shortModelName(conversation.selectedModel))
                        .lineLimit(1)
                }

                if hasToolMetadata {
                    if hasModelMetadata {
                        metadataDivider
                    }
                    Text("\(mcpServerCount) tool\(mcpServerCount == 1 ? "" : "s")")
                }

                if hasModelMetadata || hasToolMetadata {
                    metadataDivider
                }

                Text(conversation.updatedAt, style: .relative)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 2)
    }

    private var mcpServerCount: Int {
        let data = Data(conversation.mcpServersJSON.utf8)
        return (try? JSONDecoder().decode([UUID].self, from: data))?.count ?? 0
    }

    private var metadataDivider: some View {
        Circle()
            .fill(.tertiary)
            .frame(width: 3, height: 3)
    }

    private func shortModelName(_ id: String) -> String {
        id.components(separatedBy: "/").last ?? id
    }

    private func rowBadge(title: String, emphasized: Bool = false) -> some View {
        Text(title)
            .font(.caption2)
            .foregroundStyle(emphasized ? Color.accentColor : .secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                emphasized ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.10),
                in: Capsule()
            )
    }
}
