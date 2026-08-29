import LLMChatKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ChatView: View {
    @Environment(AppState.self) var appState
    @Bindable var viewModel: ChatViewModel
    var onNewConversation: (() -> Void)?
    var onShowHistory: (() -> Void)?
    var onShowSettings: (() -> Void)?
    var onShowChatSettings: (() -> Void)?

    #if !os(macOS)
        @State var showModelPicker = false
    #endif
    @State private var editingMessage: ChatMessage?
    @State private var pendingDeleteMessage: ChatMessage?
    @State private var pendingPhotoItems: [PhotosPickerItem] = []
    @State private var showFilePicker = false
    @State private var templateBeingFilled: PromptTemplateRecord?
    @State private var transcriptSearchText = ""
    @State private var currentMatchIndex = 0

    private var searchMatches: [ChatMessage] {
        let query = transcriptSearchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return viewModel.messages.filter { message in
            message.content.localizedCaseInsensitiveContains(query)
                || (message.reasoningContent ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    private var searchMatchIDs: Set<UUID> {
        Set(searchMatches.map(\.id))
    }

    private var currentSearchMatch: ChatMessage? {
        let matches = searchMatches
        guard !matches.isEmpty else { return nil }
        return matches[min(currentMatchIndex, matches.count - 1)]
    }

    var body: some View {
        #if os(macOS)
            macChatBody
                .persistsChatParameters(appState, viewModel)
                .onChange(of: viewModel.lastError) { _, error in
                    if let error, !error.isEmpty {
                        appState.learnContextWindow(fromError: error, model: viewModel.selectedModel)
                    }
                }
                .searchable(
                    text: $transcriptSearchText,
                    placement: .toolbar,
                    prompt: "Search in conversation…"
                )
                .onChange(of: transcriptSearchText) { _, _ in
                    currentMatchIndex = 0
                }
                .onChange(of: pendingPhotoItems) { _, _ in
                    importPendingPhotos()
                }
                .fileImporter(
                    isPresented: $showFilePicker,
                    allowedContentTypes: [.text, .json, .yaml],
                    allowsMultipleSelection: true
                ) { result in
                    if case let .success(urls) = result {
                        importTextFiles(urls)
                    }
                }
                .sheet(item: Binding(
                    get: { appState.pendingToolApproval },
                    set: { _ in }
                )) { pending in
                    ToolApprovalSheet(toolCall: pending.toolCall) { approved, alwaysAllow in
                        appState.resolveToolApproval(approved, alwaysAllow: alwaysAllow)
                    }
                }
        #else
            iosChatBody
                .persistsChatParameters(appState, viewModel)
                .onChange(of: viewModel.lastError) { _, error in
                    if let error, !error.isEmpty {
                        appState.learnContextWindow(fromError: error, model: viewModel.selectedModel)
                    }
                }
                .searchable(
                    text: $transcriptSearchText,
                    placement: .navigationBarDrawer(displayMode: .automatic),
                    prompt: "Search in conversation…"
                )
                .onChange(of: transcriptSearchText) { _, _ in
                    currentMatchIndex = 0
                }
                .onChange(of: pendingPhotoItems) { _, _ in
                    importPendingPhotos()
                }
                .fileImporter(
                    isPresented: $showFilePicker,
                    allowedContentTypes: [.text, .json, .yaml],
                    allowsMultipleSelection: true
                ) { result in
                    if case let .success(urls) = result {
                        importTextFiles(urls)
                    }
                }
                .sheet(item: Binding(
                    get: { appState.pendingToolApproval },
                    set: { _ in }
                )) { pending in
                    ToolApprovalSheet(toolCall: pending.toolCall) { approved, alwaysAllow in
                        appState.resolveToolApproval(approved, alwaysAllow: alwaysAllow)
                    }
                }
        #endif
    }

    #if os(macOS)
        private var macChatBody: some View {
            messagesArea
                .safeAreaInset(edge: .bottom) {
                    inputArea
                }
                .background(macChatBackground)
                .navigationTitle(conversationTitle)
                .sheet(item: $templateBeingFilled) { template in
                    TemplateFillSheet(template: template) { filled in
                        insertTemplate(filled)
                    }
                }
                .sheet(item: $editingMessage) { message in
                    EditUserMessageSheet(message: message) { content in
                        viewModel.editUserMessage(
                            id: message.id,
                            content: content,
                            runtime: appState.makeChatRuntime()
                        )
                    }
                }
                .confirmationDialog(
                    "Delete this message?",
                    isPresented: Binding(
                        get: { pendingDeleteMessage != nil },
                        set: {
                            if !$0 {
                                pendingDeleteMessage = nil
                            }
                        }
                    ),
                    titleVisibility: .visible
                ) {
                    Button("Delete", role: .destructive) {
                        if let message = pendingDeleteMessage {
                            viewModel.deleteMessage(id: message.id)
                        }
                        pendingDeleteMessage = nil
                    }
                    Button("Cancel", role: .cancel) { pendingDeleteMessage = nil }
                } message: {
                    if pendingDeleteMessage?.toolCalls != nil {
                        Text("Its tool results will be removed too.")
                    } else if pendingDeleteMessage?.role == "tool" {
                        Text("The tool call that produced it will be removed too.")
                    }
                }
        }

        private var macChatBackground: some View {
            ZStack {
                Color(nsColor: .windowBackgroundColor)

                LinearGradient(
                    colors: [Color.white.opacity(0.03), Color.clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
        }

        private var conversationTitle: String {
            appState.conversationStore.conversations
                .first(where: { $0.id == appState.currentConversationID })?
                .title ?? "LLMChat"
        }
    #else
        private var iosChatBody: some View {
            VStack(spacing: 0) {
                messagesArea
                inputArea
            }
            .sheet(isPresented: $showModelPicker) {
                ModelPickerSheet(
                    models: appState.availableModels,
                    modelPreferences: appState.modelPreferences,
                    isLoading: appState.isLoadingModels,
                    errorMessage: appState.modelsError,
                    onRefresh: refreshModels,
                    selectedModel: $viewModel.selectedModel
                )
            }
            .sheet(item: $editingMessage) { message in
                EditUserMessageSheet(message: message) { content in
                    viewModel.editUserMessage(
                        id: message.id,
                        content: content,
                        runtime: appState.makeChatRuntime()
                    )
                }
            }
            .confirmationDialog(
                "Delete this message?",
                isPresented: Binding(
                    get: { pendingDeleteMessage != nil },
                    set: {
                        if !$0 {
                            pendingDeleteMessage = nil
                        }
                    }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let message = pendingDeleteMessage {
                        viewModel.deleteMessage(id: message.id)
                    }
                    pendingDeleteMessage = nil
                }
                Button("Cancel", role: .cancel) { pendingDeleteMessage = nil }
            } message: {
                if pendingDeleteMessage?.toolCalls != nil {
                    Text("Its tool results will be removed too.")
                } else if pendingDeleteMessage?.role == "tool" {
                    Text("The tool call that produced it will be removed too.")
                }
            }
        }
    #endif

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 18) {
                    if viewModel.messages.isEmpty, viewModel.streamingContent.isEmpty {
                        emptyChatView
                    }

                    ForEach(viewModel.messages) { message in
                        FinalMessageBubble(
                            message: message,
                            onRetry: message.role == "assistant" && !viewModel.isStreaming
                                ? { retryMessage(message) } : nil,
                            onEdit: message.role == "user" && !viewModel.isStreaming
                                ? { editingMessage = message } : nil,
                            onDelete: viewModel.isStreaming ? nil : { pendingDeleteMessage = message },
                            isSearchMatch: searchMatchIDs.contains(message.id),
                            isCurrentSearchMatch: currentSearchMatch?.id == message.id
                        )
                        .id(message.id)
                        .transition(.identity)
                    }

                    if viewModel.isStreaming {
                        if
                            viewModel.streamState.isUsingStructuredReasoning,
                            viewModel.streamState.hasReasoning || !viewModel.streamState.content.isEmpty
                        {
                            // Inverted case (e.g. Qwen3.5): content chunks arrive first as
                            // thinking; single reasoning_content chunk = actual answer.
                            let isInverted = viewModel.streamState.content.isEmpty
                                && !viewModel.streamState.rawMergedContent.isEmpty
                            LiveStructuredBubble(
                                reasoning: isInverted
                                    ? viewModel.streamState.rawMergedContent
                                    : viewModel.streamState.reasoning,
                                content: isInverted
                                    ? viewModel.streamState.reasoning
                                    : viewModel.streamState.content
                            )
                            .id("streaming")
                            .transition(.identity)
                        } else if !viewModel.streamingContent.isEmpty {
                            StreamingBubble(content: viewModel.streamingContent)
                                .id("streaming")
                                .transition(.identity)
                        } else if !viewModel.streamingToolCalls.isEmpty {
                            LiveToolCallBubble(toolCalls: viewModel.streamingToolCalls)
                                .id("streaming")
                                .transition(.identity)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 24)
                .frame(maxWidth: 1080)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                scrollToLastMessage(proxy: proxy)
            }
            .onChange(of: viewModel.streamingContent) { _, _ in
                scrollToStreaming(proxy: proxy)
            }
            .onChange(of: viewModel.lastError) { _, _ in
                scrollToLastMessage(proxy: proxy)
            }
            .onChange(of: currentSearchMatch?.id) { _, newID in
                guard let newID else { return }
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
            .overlay(alignment: .top) {
                if !transcriptSearchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    transcriptSearchStatus
                }
            }
        }
    }

    private var inputArea: some View {
        VStack(spacing: 10) {
            if let error = viewModel.lastError, !error.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer()
                    Button {
                        viewModel.lastError = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
            }

            #if os(macOS)
                MacComposerStatusRow(appState: appState, viewModel: viewModel)
            #else
                iosComposerActionRow
            #endif

            if !viewModel.pendingAttachments.isEmpty {
                PendingAttachmentStrip(attachments: $viewModel.pendingAttachments)
            }

            HStack(alignment: .bottom, spacing: 10) {
                PhotosPicker(selection: $pendingPhotoItems, matching: .images) {
                    Image(systemName: "photo")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Attach images")
                .accessibilityIdentifier("chat.attachPhoto")

                Button {
                    showFilePicker = true
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Attach a text file")
                .accessibilityIdentifier("chat.attachFile")

                templateMenu

                TextField("Send a message to the model…", text: $viewModel.inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1 ... 6)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .onSubmit { sendOrStop() }
                    .accessibilityIdentifier("chat.input")

                Button {
                    sendOrStop()
                } label: {
                    Image(systemName: viewModel.isStreaming ? "stop.fill" : "arrow.up")
                        .font(.body.bold())
                        .frame(width: 38, height: 38)
                        .background(
                            viewModel.isStreaming
                                ? Color.white
                                : (canSend ? Color.accentColor : Color.secondary.opacity(0.18)),
                            in: Circle()
                        )
                        .foregroundStyle(viewModel.isStreaming ? .black : (canSend ? .white : .secondary))
                }
                .disabled(!canSend && !viewModel.isStreaming)
                .keyboardShortcut(.return, modifiers: [.command])
                .accessibilityIdentifier("chat.sendButton")
                .accessibilityLabel(viewModel.isStreaming ? "Stop generating" : "Send message")
            }

            #if os(macOS)
                MacComposerFooterRow(appState: appState, viewModel: viewModel)
            #endif
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.top, 10)
        .padding(.bottom, DesignTokens.Spacing.md)
        .frame(maxWidth: 1080)
        .frame(maxWidth: .infinity)
        .background {
            Rectangle()
                .fill(.bar)
                .overlay(alignment: .top) {
                    Divider()
                }
        }
    }

    private var canSend: Bool {
        !viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !viewModel.selectedModel.isEmpty
            && !viewModel.isStreaming
    }
}

// MARK: - Empty State & Scrolling

extension ChatView {
    private var emptyChatView: some View {
        ContentUnavailableView(
            "Start a Conversation",
            systemImage: "bubble.left.and.bubble.right",
            description: Text("Select a model and send a message")
        )
        .padding(.vertical, 90)
        .accessibilityIdentifier("chat.emptyState")
    }

    private func shouldAnchorToTop(_ message: ChatMessage) -> Bool {
        guard message.role == "assistant" else { return false }
        if let reasoning = message.reasoningContent, !reasoning.isEmpty {
            return true
        }
        return ThinkingContentExtractor.extract(from: message.content).hasThinking
    }

    private func scrollToLastMessage(proxy: ScrollViewProxy) {
        withAnimation {
            if let last = viewModel.messages.last {
                proxy.scrollTo(
                    last.id,
                    anchor: shouldAnchorToTop(last) ? .top : .bottom
                )
            }
        }
    }

    private func scrollToStreaming(proxy: ScrollViewProxy) {
        withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
    }
}

// MARK: - Edit User Message Sheet

private struct EditUserMessageSheet: View {
    let message: ChatMessage
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    @State private var isLoaded = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                Text("Edit your message. Everything after it will be removed and the message resent.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $text)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(.regularMaterial, in: .rect(cornerRadius: 12))
                    .accessibilityIdentifier("chat.editMessageEditor")
                Spacer(minLength: 0)
            }
            .padding(16)
            .navigationTitle("Edit Message")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { save() }
                            .disabled(trimmedText.isEmpty)
                            .accessibilityIdentifier("chat.editMessageSave")
                    }
                }
            #else
                .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                                .keyboardShortcut(.cancelAction)
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") { save() }
                                .disabled(trimmedText.isEmpty)
                                .keyboardShortcut(.defaultAction)
                                .accessibilityIdentifier("chat.editMessageSave")
                        }
                    }
            #endif
        }
        .onAppear {
            guard !isLoaded else { return }
            isLoaded = true
            text = message.content
        }
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        let content = trimmedText
        guard !content.isEmpty else { return }
        dismiss()
        onSave(content)
    }
}

// MARK: - Transcript Search

extension ChatView {
    private var transcriptSearchStatus: some View {
        HStack(spacing: 10) {
            Text(searchMatches.isEmpty ? "No matches" : "\(currentMatchIndex + 1) of \(searchMatches.count)")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Button {
                stepSearchMatch(-1)
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.plain)
            .disabled(searchMatches.isEmpty)
            .accessibilityIdentifier("chat.searchPrevious")
            Button {
                stepSearchMatch(1)
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.plain)
            .disabled(searchMatches.isEmpty)
            .accessibilityIdentifier("chat.searchNext")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.separator, lineWidth: 0.5))
        .padding(.top, 8)
        .accessibilityIdentifier("chat.searchStatus")
    }

    private func insertTemplate(_ text: String) {
        viewModel.inputText += viewModel.inputText.isEmpty ? text : "\n\n" + text
    }

    private func importTextFiles(_ urls: [URL]) {
        for url in urls {
            let secured = url.startAccessingSecurityScopedResource()
            defer {
                if secured {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { continue }
            viewModel.inputText = TextFileInliner.inline(
                filename: url.lastPathComponent,
                content: content,
                into: viewModel.inputText
            )
        }
    }

    private func importPendingPhotos() {
        guard !pendingPhotoItems.isEmpty else { return }
        let items = pendingPhotoItems
        pendingPhotoItems = []
        Task { @MainActor in
            for item in items {
                guard viewModel.pendingAttachments.count < 4 else { break }
                guard let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty else { continue }
                let type = item.supportedContentTypes.first
                let mediaType: MessageAttachment.MediaType = if type == UTType.png {
                    .png
                } else if type == UTType.gif {
                    .gif
                } else if type?.identifier == "public.webp" {
                    .webp
                } else {
                    .jpeg
                }
                viewModel.pendingAttachments.append(MessageAttachment(data: data, mediaType: mediaType))
            }
        }
    }

    private func stepSearchMatch(_ direction: Int) {
        guard !searchMatches.isEmpty else { return }
        let count = searchMatches.count
        currentMatchIndex = (currentMatchIndex + direction + count) % count
    }
}

// MARK: - Prompt Templates

extension ChatView {
    private var templateMenu: some View {
        Menu {
            let templates = appState.promptTemplateStore.templates
            if templates.isEmpty {
                Text("No templates — add some in Settings")
            }
            ForEach(templates) { template in
                Button {
                    let placeholders = PromptTemplateEngine.parsePlaceholders(template.body)
                    if placeholders.isEmpty {
                        insertTemplate(template.body)
                    } else {
                        templateBeingFilled = template
                    }
                } label: {
                    Text(template.name)
                }
                .accessibilityIdentifier("prompt.use.\(template.name)")
            }
        } label: {
            Image(systemName: "text.book.closed")
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Insert a prompt template")
        .accessibilityIdentifier("chat.templateMenu")
    }
}

// MARK: - Send Actions

extension ChatView {
    private func sendOrStop() {
        if viewModel.isStreaming {
            viewModel.stop()
        } else {
            guard canSend else { return }
            viewModel.send(runtime: appState.makeChatRuntime())
        }
    }

    private func retryMessage(_ message: ChatMessage) {
        viewModel.regenerateAssistantMessage(id: message.id, runtime: appState.makeChatRuntime())
    }

    private func refreshModels() {
        Task {
            await appState.loadModels()
            viewModel.loadModels(from: appState.availableModels)
        }
    }
}
