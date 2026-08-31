#if os(macOS)
    import LLMChatKit
    import OSLog
    import SwiftUI
    import UniformTypeIdentifiers

    // MARK: - Mac Sidebar View (history only)

    @MainActor
    struct MacSidebarView: View {
        @Environment(AppState.self) private var appState
        @State private var searchText = ""
        @State private var renamingConversation: ConversationRecord?
        @State private var renameText = ""
        let onNewConversation: () -> Void
        let onSettings: () -> Void

        private var filteredConversations: [ConversationRecord] {
            appState.conversationStore.search(query: searchText)
        }

        private var currentConversation: ConversationRecord? {
            guard let id = appState.currentConversationID else { return nil }
            return appState.conversationStore.conversations.first(where: { $0.id == id })
        }

        var body: some View {
            VStack(spacing: 0) {
                sidebarHeader

                List(selection: Binding(
                    get: { appState.currentConversationID },
                    set: { newID in
                        guard
                            let newID,
                            newID != appState.currentConversationID,
                            let conv = appState.conversationStore.conversations
                                .first(where: { $0.id == newID }) else { return }
                        appState.loadConversation(conv)
                    }
                )) {
                    if filteredConversations.isEmpty {
                        ContentUnavailableView(
                            appState.conversationStore.conversations.isEmpty
                                ? "No Conversations"
                                : "No Matches",
                            systemImage: appState.conversationStore.conversations
                                .isEmpty ? "bubble.left" : "magnifyingglass",
                            description: Text(
                                appState.conversationStore.conversations.isEmpty
                                    ? "Your conversations will appear here."
                                    : "Try a different title or model search."
                            )
                        )
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(filteredConversations, id: \.id) { conv in
                            SidebarConversationItem(
                                conversation: conv,
                                isSelected: appState.currentConversationID == conv.id,
                                isStreaming: appState.chatViewModelCache[conv.id]?.isStreaming ?? false,
                                onRename: { beginRename(conv) },
                                onTogglePin: { appState.togglePinned(for: conv) },
                                onDelete: { appState.deleteConversation(conv) },
                                exportTarget: $exportTarget,
                                exportKind: $exportKind
                            )
                            .tag(conv.id)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                        }
                    }
                }
                .listStyle(.plain)

                Divider()
                settingsGear
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            }
            .background(.bar)
            .searchable(
                text: $searchText,
                placement: .sidebar,
                prompt: "Search conversations…"
            )
            .sheet(item: $renamingConversation) { conv in
                RenameSheet(
                    title: conv.title,
                    onSave: { newTitle in
                        appState.renameConversation(conv, to: newTitle)
                    }
                )
                .frame(minWidth: 300)
            }
            .fileExporter(
                isPresented: Binding(
                    get: { exportTarget != nil && exportKind == .markdown },
                    set: {
                        if !$0 {
                            exportTarget = nil
                        }
                    }
                ),
                document: markdownDocument,
                contentType: .plainText,
                defaultFilename: sanitizedFilename(exportTarget?.title ?? "conversation") + ".md"
            ) { _ in
                exportTarget = nil
            }
            .fileExporter(
                isPresented: Binding(
                    get: { exportTarget != nil && exportKind == .archive },
                    set: {
                        if !$0 {
                            exportTarget = nil
                        }
                    }
                ),
                document: archiveDocument,
                contentType: .json,
                defaultFilename: sanitizedFilename(exportTarget?.title ?? "conversation") + ".llmchat.json"
            ) { _ in
                exportTarget = nil
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                if case let .success(urls) = result, let url = urls.first {
                    try? appState.importConversationArchive(from: url)
                }
            }
        }

        @State private var exportTarget: ConversationRecord?
        @State private var exportKind: ConversationTransferKind = .markdown
        @State private var showImporter = false

        private var markdownDocument: MarkdownExportDocument? {
            guard let target = exportTarget else { return nil }
            return MarkdownExportDocument(text: appState.markdownExport(for: target))
        }

        private var archiveDocument: ArchiveExportDocument? {
            guard let target = exportTarget else { return nil }
            return ArchiveExportDocument(data: (try? appState.archive(for: target).encodedData()) ?? Data())
        }

        private func sanitizedFilename(_ title: String) -> String {
            let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
            let cleaned = title.components(separatedBy: invalid).joined(separator: "-")
            return cleaned.isEmpty ? "conversation" : cleaned
        }

        private func beginRename(_ conv: ConversationRecord) {
            renameText = conv.title
            renamingConversation = conv
        }

        private var settingsGear: some View {
            HStack {
                Button {
                    onSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.06), in: .circle)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(",", modifiers: .command)
                .help("Settings (⌘,)")
                .accessibilityIdentifier("sidebar.settingsGear")

                Text("Settings")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(.top, 6)
        }

        private var sidebarHeader: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(currentConversation?.title ?? "Unnamed Chat")
                            .font(.headline)
                            .lineLimit(1)
                            .accessibilityIdentifier("sidebar.currentTitle")

                        if let currentConversation {
                            HStack(spacing: 6) {
                                if !currentConversation.selectedModel.isEmpty {
                                    Text(shortModelName(currentConversation.selectedModel))
                                        .lineLimit(1)
                                }

                                if !currentConversation.selectedModel.isEmpty {
                                    Circle()
                                        .fill(.tertiary)
                                        .frame(width: 3, height: 3)
                                }

                                Text(currentConversation.updatedAt, style: .relative)
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 12)

                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "archivebox")
                    }
                    .buttonStyle(.plain)
                    .help("Import conversation archive")

                    Menu {
                        Picker(
                            "Sort By",
                            selection: Binding(
                                get: { appState.conversationSortOrder },
                                set: { appState.conversationSortOrder = $0 }
                            )
                        ) {
                            ForEach(ConversationSortOrder.allCases) { order in
                                Text(order.displayName).tag(order)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Sort conversations")

                    Button {
                        onNewConversation()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("n", modifiers: .command)
                    .help("New Conversation")
                }

                Text("Recent Chats")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)
            .background(.bar)
        }

        private func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }
    }

    // MARK: - Sidebar Row

    private struct ConversationSidebarRow: View {
        let conversation: ConversationRecord
        let isSelected: Bool
        let isStreaming: Bool

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(conversation.title)
                        .font(.subheadline)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .lineLimit(1)
                        .accessibilityIdentifier("sidebar.conversation.row")
                        .accessibilityLabel(conversation.title)
                        .accessibilityValue(isSelected ? "selected" : "deselected")

                    if conversation.title == "New Conversation" {
                        Text("Draft")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.10), in: Capsule())
                    }

                    Spacer(minLength: 0)
                }

                HStack(spacing: 6) {
                    if isStreaming {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Generating…")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        if !conversation.selectedModel.isEmpty {
                            Text(shortModelName(conversation.selectedModel))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        if !conversation.selectedModel.isEmpty {
                            Circle()
                                .fill(.tertiary)
                                .frame(width: 3, height: 3)
                        }

                        Text(conversation.updatedAt, style: .relative)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }

        private func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }
    }

    // MARK: - Sidebar Item

    /// One conversation row in the sidebar. Selection is owned by the
    /// enclosing `List` (`.tag` + `List(selection:)`) so the row never
    /// competes with the list's native click handling.
    private struct SidebarConversationItem: View {
        let conversation: ConversationRecord
        let isSelected: Bool
        let isStreaming: Bool
        let onRename: () -> Void
        let onTogglePin: () -> Void
        let onDelete: () -> Void
        @Binding var exportTarget: ConversationRecord?
        @Binding var exportKind: ConversationTransferKind

        @State private var confirmDelete = false

        var body: some View {
            ConversationSidebarRow(
                conversation: conversation,
                isSelected: isSelected,
                isStreaming: isStreaming
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .contextMenu {
                Button {
                    onRename()
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                Button {
                    onTogglePin()
                } label: {
                    Label(
                        conversation.isPinned ? "Unpin" : "Pin",
                        systemImage: conversation.isPinned ? "pin.slash" : "pin"
                    )
                }
                ConversationTransferMenu(
                    conversation: conversation,
                    exportTarget: $exportTarget,
                    exportKind: $exportKind
                )
                Divider()
                Button(role: .destructive) {
                    onDelete()
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .confirmationDialog(
                "Delete \(conversation.title)?",
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) { onDelete() }
            }
        }
    }

    // MARK: - Rename Sheet

    private struct RenameSheet: View {
        let title: String
        let onSave: (String) -> Void
        @Environment(\.dismiss) private var dismiss
        @State private var text = ""

        var body: some View {
            VStack(spacing: 16) {
                Text("Rename Conversation")
                    .font(.headline)
                TextField("Title", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 260)
                HStack(spacing: 12) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Save") {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            onSave(trimmed)
                        }
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding()
            .onAppear { text = title }
        }
    }
#endif
