import LLMChatKit
import SwiftUI

@MainActor
struct ChatView: View {
    @Environment(AppState.self) private var appState
    @Bindable var viewModel: ChatViewModel
    var onNewConversation: (() -> Void)?
    var onShowHistory: (() -> Void)?
    var onShowSettings: (() -> Void)?
    var onShowChatSettings: (() -> Void)?
    var onShowConfiguration: (() -> Void)?
    var onShowIntegrations: (() -> Void)?

    #if !os(macOS)
        @State var showModelPicker = false
    #endif

    var body: some View {
        #if os(macOS)
            macChatBody
        #else
            iosChatBody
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
                            onRetry: message.role == "assistant" ? { retryMessage(message) } : nil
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
        }
    }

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
        if let reasoning = message.reasoningContent, !reasoning.isEmpty { return true }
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
                composerStatusRow
            #else
                iosComposerActionRow
            #endif

            HStack(alignment: .bottom, spacing: 10) {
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
                composerFooterRow
            #endif
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 14)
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

    #if os(macOS)
        private var composerStatusRow: some View {
            HStack(spacing: 10) {
                Label(
                    viewModel.selectedModel.isEmpty
                        ? "No model selected"
                        : shortModelName(viewModel.selectedModel),
                    systemImage: "cpu"
                )
                .foregroundStyle(viewModel.selectedModel.isEmpty ? .secondary : .primary)

                if !appState.currentConversationMCPServers.isEmpty {
                    statusSeparator
                    Label(
                        "\(appState.currentConversationMCPServers.count) MCP tool\(appState.currentConversationMCPServers.count == 1 ? "" : "s")",
                        systemImage: "wrench.and.screwdriver"
                    )
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                Label(
                    viewModel.isStreaming ? "Generating" : "Cmd-Return sends",
                    systemImage: viewModel.isStreaming ? "ellipsis.message" : "command"
                )
                .foregroundStyle(.secondary)
            }
            .font(.caption)
        }

        private var composerFooterRow: some View {
            HStack(spacing: 12) {
                Menu {
                    if !appState.configuredMCPServers.isEmpty {
                        ForEach(appState.configuredMCPServers) { server in
                            Button {
                                toggleMCPServer(server)
                            } label: {
                                if appState.currentConversationMCPServerIDs.contains(server.id) {
                                    Label(serverTitle(server), systemImage: "checkmark")
                                } else {
                                    Text(serverTitle(server))
                                }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Tools")
                .disabled(appState.configuredMCPServers.isEmpty)

                Button {
                    viewModel.includeReasoning.toggle()
                } label: {
                    Label("Think", systemImage: "lightbulb")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            viewModel.includeReasoning
                                ? Color.accentColor.opacity(0.16)
                                : Color.secondary.opacity(0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(viewModel.includeReasoning ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)

                Spacer()

                if let tokens = viewModel.tokenCount {
                    Text("\(tokens.total) tok")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
        }

        private var statusSeparator: some View {
            Circle()
                .fill(.tertiary)
                .frame(width: 3, height: 3)
        }

        private func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }

        private func toggleMCPServer(_ server: MCPServerConfig) {
            var selected = appState.currentConversationMCPServerIDs
            if let index = selected.firstIndex(of: server.id) {
                selected.remove(at: index)
            } else {
                selected.append(server.id)
            }
            appState.updateMCPServerSelection(selected)
        }

        private func serverTitle(_ server: MCPServerConfig) -> String {
            server.label.isEmpty ? "Untitled" : server.label
        }
    #endif

    private func sendOrStop() {
        if viewModel.isStreaming {
            viewModel.stop()
        } else {
            guard canSend else { return }
            viewModel.send(runtime: appState.makeChatRuntime())
        }
    }

    private func retryMessage(_ message: ChatMessage) {
        guard let index = viewModel.messages.firstIndex(where: { $0.id == message.id }) else { return }
        // Remove the assistant message and all subsequent messages
        viewModel.messages.removeSubrange(index...)
        // Re-send using the last user message as input
        if let lastUser = viewModel.messages.last(where: { $0.role == "user" }) {
            viewModel.inputText = lastUser.content
            viewModel.send(runtime: appState.makeChatRuntime())
        }
    }

    private func refreshModels() {
        Task {
            await appState.loadModels()
            viewModel.loadModels(from: appState.availableModels)
        }
    }
}

private struct StreamingBubble: View {
    let content: String

    var body: some View {
        Text(content)
            .font(.subheadline)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .foregroundStyle(.primary)
            .accessibilityIdentifier("chat.streamingBubble")
    }
}

private struct LiveStructuredBubble: View {
    let reasoning: String
    let content: String

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                if !reasoning.isEmpty {
                    LiveThinkingBubble(content: reasoning)
                }
                if !content.isEmpty {
                    CodeBlockView(content: content)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: .rect(cornerRadius: 16))
                }
            }

            Spacer(minLength: 40)
        }
    }
}

private struct LiveThinkingBubble: View {
    let content: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "brain")
                    .font(.caption)
                Text("Thinking")
                    .font(.caption)
                    .fontWeight(.medium)
                Spacer()
            }
            .foregroundStyle(.secondary)

            Text(content)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: .rect(cornerRadius: 8))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial.opacity(0.5), in: .rect(cornerRadius: 16))
    }
}

private struct LiveToolCallBubble: View {
    let toolCalls: [ToolCall]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "hammer")
                    .font(.caption)
                Text("Executing")
                    .font(.caption)
                    .fontWeight(.medium)
                Spacer()
                ProgressView()
                    .scaleEffect(0.7)
            }
            .foregroundStyle(.secondary)

            ForEach(toolCalls, id: \.id) { call in
                VStack(alignment: .leading, spacing: 2) {
                    Text(call.name)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(call.argumentsJSON)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(3)
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: .rect(cornerRadius: 6))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial.opacity(0.5), in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Executing")
        .accessibilityIdentifier("chat.liveToolBubble")
    }
}

private struct FinalMessageBubble: View {
    let message: ChatMessage
    var onRetry: (() -> Void)?

    private var assistantDisplay: (reasoning: String?, response: String) {
        if let reasoning = message.reasoningContent {
            return (reasoning.isEmpty ? nil : reasoning, message.content)
        }
        let extracted = ThinkingContentExtractor.extract(from: message.content)
        return (
            extracted.hasThinking && !extracted.thinking.isEmpty ? extracted.thinking : nil,
            extracted.hasThinking ? extracted.mainContent : message.content
        )
    }

    var body: some View {
        HStack(alignment: .top) {
            if message.role == "user" {
                Spacer(minLength: 40)
            }

            VStack(alignment: message.role == "user" ? .trailing : .leading, spacing: 4) {
                if message.role == "assistant" {
                    let display = assistantDisplay

                    if let reasoningText = display.reasoning {
                        ThinkingBubble(
                            content: reasoningText,
                            copyText: reasoningText,
                            collapsible: !display.response.isEmpty
                        )
                    }

                    if !display.response.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            CodeBlockView(content: display.response)
                                .font(.subheadline)
                            CopyButton(text: display.response)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: .rect(cornerRadius: 16))
                        .foregroundStyle(.primary)
                    }
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        Text(message.content)
                            .font(.subheadline)
                            .textSelection(.enabled)
                        CopyButton(text: message.content, tint: .white.opacity(0.7))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: .rect(cornerRadius: 16))
                    .foregroundStyle(.white)
                }
            }

            if message.role != "user" {
                Spacer(minLength: 40)
            }
        }
        .contextMenu {
            if message.role == "assistant" {
                Button {
                    copyToClipboard(message.content)
                } label: {
                    Label("Copy Response", systemImage: "doc.on.doc")
                }
                if let reasoning = message.reasoningContent, !reasoning.isEmpty {
                    Button {
                        copyToClipboard(reasoning)
                    } label: {
                        Label("Copy Reasoning", systemImage: "brain")
                    }
                }
                if let retry = onRetry {
                    Button {
                        retry()
                    } label: {
                        Label("Regenerate", systemImage: "arrow.clockwise")
                    }
                }
            } else {
                Button {
                    copyToClipboard(message.content)
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
            }
        }
        .accessibilityIdentifier(
            message.role == "assistant" ? "chat.assistantMessage" : "chat.userMessage"
        )
    }
}

private struct ThinkingBubble: View {
    let content: String
    var copyText: String = ""
    /// When `true` (default), the bubble is collapsed by default and the user taps to expand.
    /// When `false` (reasoning-only: no separate response exists), the content is always shown.
    var collapsible: Bool = true
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if collapsible {
                    Button {
                        withAnimation(.spring(response: 0.3)) { isExpanded.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "brain")
                                .font(.caption)
                            Text("Thinking")
                                .font(.caption)
                                .fontWeight(.medium)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption2.bold())
                                .rotationEffect(.degrees(isExpanded ? 0 : -90))
                        }
                        .foregroundStyle(.secondary)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("chat.thinkingToggle")
                } else {
                    Image(systemName: "brain")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Thinking")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                if !copyText.isEmpty {
                    CopyButton(text: copyText)
                }
            }

            if !collapsible || isExpanded {
                Text(content)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: .rect(cornerRadius: 8))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial.opacity(0.5), in: .rect(cornerRadius: 16))
        .accessibilityIdentifier("chat.thinkingBubble")
    }
}

struct TypingIndicatorView: View {
    @State private var animating = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0 ..< 3, id: \.self) { index in
                Circle()
                    .fill(.secondary)
                    .frame(width: 6, height: 6)
                    .scaleEffect(animating ? 1.0 : 0.5)
                    .opacity(animating ? 0.8 : 0.3)
                    .animation(
                        .easeInOut(duration: 0.6)
                            .repeatForever()
                            .delay(Double(index) * 0.15),
                        value: animating
                    )
            }
        }
        .onAppear { animating = true }
        .onDisappear { animating = false }
    }
}

private struct CopyButton: View {
    let text: String
    var tint: Color = .secondary
    @State private var copied = false

    var body: some View {
        Button(action: copy) {
            Image(systemName: copied ? "checkmark.circle.fill" : "doc.on.doc")
                .font(.caption2)
                .foregroundStyle(copied ? .green : tint)
                .frame(width: 24, height: 24)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(copied)
    }

    private func copy() {
        copyToClipboard(text)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

private func copyToClipboard(_ text: String) {
    #if os(iOS)
        UIPasteboard.general.string = text
    #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    #endif
}

struct MarkdownText: View {
    private let attributedString: AttributedString

    init(_ content: String) {
        if
            let parsed = try? AttributedString(
                markdown: content,
                options: AttributedString.MarkdownParsingOptions(
                    interpretedSyntax: .inlineOnlyPreservingWhitespace
                )
            )
        {
            attributedString = parsed
        } else {
            attributedString = AttributedString(content)
        }
    }

    var body: some View {
        Text(attributedString)
    }
}
