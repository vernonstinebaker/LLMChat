import SwiftUI

@MainActor
struct ConversationHistoryView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var renamingConversation: ConversationRecord?
    @State private var renameText = ""

    var body: some View {
        NavigationStack {
            Group {
                if appState.conversationStore.conversations.isEmpty {
                    ContentUnavailableView(
                        "No History",
                        systemImage: "clock",
                        description: Text("Your conversations will appear here.")
                    )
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
            ForEach(appState.conversationStore.conversations) { conv in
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

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(conversation.title)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    if !conversation.selectedModel.isEmpty {
                        Text(conversation.selectedModel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(conversation.updatedAt, style: .relative)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            if isCurrent {
                Image(systemName: "checkmark")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
            }
        }
    }
}
