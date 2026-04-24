import LLMChatKit
import SwiftUI

// MARK: - Chat View

@MainActor
struct ChatView: View {
    @Environment(AppState.self) private var appState
    @Bindable var viewModel: ChatViewModel

    #if !os(macOS)
        @State private var showModelPicker = false
        @State private var showMCPSettings = false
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
            VStack(spacing: 0) {
                messagesArea
                Divider()
                inputArea
            }
            .navigationTitle(conversationTitle)
        }

        private var conversationTitle: String {
            appState.conversationStore.conversations
                .first(where: { $0.id == appState.currentConversationID })?
                .title ?? "LLMChat"
        }
    #else
        private var iosChatBody: some View {
            VStack(spacing: 0) {
                modelSelectorBar
                Divider()
                messagesArea
                Divider()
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
            .sheet(isPresented: $showMCPSettings) {
                MCPSettingsView()
            }
        }

        private var hasMCPServers: Bool {
            !appState.currentConversationMCPServers.isEmpty
        }
    #endif

    // MARK: - Model Selector Bar

    #if !os(macOS)
        private var modelSelectorBar: some View {
            HStack(spacing: 0) {
                Button { showModelPicker = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "cpu")
                            .foregroundStyle(.secondary)
                            .font(.caption)

                        if viewModel.selectedModel.isEmpty {
                            Text("Select Model")
                                .foregroundStyle(.secondary)
                        } else {
                            Text(viewModel.selectedModel)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        if viewModel.isStreaming {
                            TypingIndicatorView()
                        }
                    }
                    .contentShape(Rectangle())
                    .padding(.leading)
                    .padding(.trailing, 4)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("chat.modelSelector")

                Divider().frame(height: 24)

                Button { showMCPSettings = true } label: {
                    Image(systemName: "wrench.and.screwdriver")
                        .font(.caption)
                        .foregroundStyle(hasMCPServers ? Color.accentColor : .secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("chat.mcpSettings")
            }
            .background(.bar)
        }
    #endif

    // MARK: - Messages Area

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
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
                        }
                    }
                }
                .padding()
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
        .padding(.vertical, 60)
        .accessibilityIdentifier("chat.emptyState")
    }

    private func shouldAnchorToTop(_ message: ChatMessage) -> Bool {
        guard message.role == "assistant" else { return false }
        if let reasoning = message.reasoningContent, !reasoning.isEmpty { return true }
        return ThinkingContentExtractor.extract(from: message.content).hasThinking
    }

    // MARK: - Auto-scroll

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

    // MARK: - Input Area

    private var inputArea: some View {
        VStack(spacing: 8) {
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
                .padding(.horizontal)
                .padding(.top, 4)
            }

            if let tokens = viewModel.tokenCount {
                HStack {
                    Text(
                        "Tokens: \(tokens.prompt) in / \(tokens.completion) out / \(tokens.total) total"
                    )
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
                    Spacer()
                }
                .padding(.horizontal)
            }

            #if os(macOS)
                composerStatusRow
            #endif

            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message…", text: $viewModel.inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1 ... 5)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                #if !os(macOS)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 12))
                #endif
                    .onSubmit { sendOrStop() }
                    .accessibilityIdentifier("chat.input")

                Button {
                    sendOrStop()
                } label: {
                    Image(systemName: viewModel.isStreaming ? "stop.fill" : "arrow.up")
                        .font(.body.bold())
                        .frame(width: 36, height: 36)
                        .background(
                            viewModel.isStreaming
                                ? Color.red.opacity(0.85)
                                : (canSend ? Color.accentColor : Color.secondary.opacity(0.2)),
                            in: Circle()
                        )
                        .foregroundStyle(viewModel.isStreaming || canSend ? .white : .secondary)
                }
                .disabled(!canSend && !viewModel.isStreaming)
                .keyboardShortcut(.return, modifiers: [.command])
                .accessibilityIdentifier("chat.sendButton")
            }
            #if os(macOS)
            .padding(8)
            .background(.regularMaterial, in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(.white.opacity(0.08))
            }
            .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            #else
            .padding()
            #endif
        }
        .background(.bar)
    }

    private var canSend: Bool {
        !viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !viewModel.selectedModel.isEmpty
            && !viewModel.isStreaming
    }

    #if os(macOS)
        private var composerStatusRow: some View {
            HStack(spacing: 8) {
                composerStatusBadge(
                    title: viewModel.selectedModel.isEmpty
                        ? "No model selected"
                        : shortModelName(viewModel.selectedModel),
                    systemImage: "cpu",
                    emphasized: !viewModel.selectedModel.isEmpty
                )

                if !appState.currentConversationMCPServers.isEmpty {
                    composerStatusBadge(
                        title: "\(appState.currentConversationMCPServers.count) MCP tool\(appState.currentConversationMCPServers.count == 1 ? "" : "s")",
                        systemImage: "wrench.and.screwdriver"
                    )
                }

                Spacer()

                composerStatusBadge(
                    title: viewModel.isStreaming ? "Streaming" : "Cmd-Return sends",
                    systemImage: viewModel.isStreaming ? "ellipsis.message" : "command"
                )
            }
            .font(.caption)
            .padding(.horizontal, 4)
        }

        private func composerStatusBadge(
            title: String,
            systemImage: String,
            emphasized: Bool = false
        ) -> some View {
            Label(title, systemImage: systemImage)
                .lineLimit(1)
                .foregroundStyle(emphasized ? .primary : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    emphasized ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08),
                    in: Capsule()
                )
        }

        private func shortModelName(_ id: String) -> String {
            id.components(separatedBy: "/").last ?? id
        }
    #endif

    private func sendOrStop() {
        if viewModel.isStreaming {
            viewModel.stop()
        } else {
            guard canSend else { return }
            viewModel.send(provider: appState.activeProvider)
        }
    }

    private func retryMessage(_ message: ChatMessage) {
        guard let index = viewModel.messages.firstIndex(where: { $0.id == message.id }) else { return }
        // Remove the assistant message and all subsequent messages
        viewModel.messages.removeSubrange(index...)
        // Re-send using the last user message as input
        if let lastUser = viewModel.messages.last(where: { $0.role == "user" }) {
            viewModel.inputText = lastUser.content
            viewModel.send(provider: appState.activeProvider)
        }
    }

    private func refreshModels() {
        Task {
            await appState.loadModels()
            viewModel.loadModels(from: appState.availableModels)
        }
    }
}

// MARK: - Streaming Bubble

private struct StreamingBubble: View {
    let content: String

    var body: some View {
        Text(content)
            .font(.subheadline)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        #if os(macOS)
            .background(.quaternary, in: .rect(cornerRadius: 16))
        #else
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        #endif
            .foregroundStyle(.primary)
            .accessibilityIdentifier("chat.streamingBubble")
    }
}

// MARK: - Live Structured Bubble (reasoning + content streaming)

private struct LiveStructuredBubble: View {
    let reasoning: String
    let content: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !reasoning.isEmpty {
                LiveThinkingBubble(content: reasoning)
            }
            if !content.isEmpty {
                MarkdownText(content)
                    .font(.subheadline)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                #if os(macOS)
                    .background(.quaternary, in: .rect(cornerRadius: 16))
                #else
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
                #endif
                    .foregroundStyle(.primary)
            }
        }
    }
}

// MARK: - Live Thinking Bubble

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
            #if os(macOS)
                .background(.quaternary, in: .rect(cornerRadius: 8))
            #else
                .glassEffect(.regular, in: .rect(cornerRadius: 8))
            #endif
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        #if os(macOS)
            .background(.quaternary, in: .rect(cornerRadius: 16))
        #else
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        #endif
    }
}

// MARK: - Final Message Bubble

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
                        MarkdownText(display.response)
                            .font(.subheadline)
                            .textSelection(.enabled)
                        CopyButton(text: display.response)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    #if os(macOS)
                        .background(.quaternary, in: .rect(cornerRadius: 16))
                    #else
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
                    #endif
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
        .frame(maxWidth: .infinity, alignment: message.role == "user" ? .trailing : .leading)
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

// MARK: - Thinking Bubble

private struct ThinkingBubble: View {
    let content: String
    var copyText: String = ""
    /// When `true` the bubble is collapsed by default and the user taps to expand.
    /// When `false` (reasoning-only model), the content is always visible.
    var collapsible: Bool = true
    @State private var isExpanded = true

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
                #if os(macOS)
                    .background(.quaternary, in: .rect(cornerRadius: 8))
                #else
                    .glassEffect(.regular, in: .rect(cornerRadius: 8))
                #endif
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        #if os(macOS)
            .background(.quaternary, in: .rect(cornerRadius: 16))
        #else
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
        #endif
            .accessibilityIdentifier("chat.thinkingBubble")
    }
}

// MARK: - Typing Indicator

private struct TypingIndicatorView: View {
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

// MARK: - Copy Button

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

// MARK: - Cross-Platform Clipboard

private func copyToClipboard(_ text: String) {
    #if os(iOS)
        UIPasteboard.general.string = text
    #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    #endif
}

// MARK: - Markdown Text

private struct MarkdownText: View {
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
