import LLMChatKit
import SwiftUI

// MARK: - Chat View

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
                        FinalMessageBubble(message: message)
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
                withAnimation {
                    if let last = viewModel.messages.last {
                        proxy.scrollTo(last.id, anchor: shouldAnchorToTop(last) ? .top : .bottom)
                    }
                }
            }
            .onChange(of: viewModel.streamingContent) { _, _ in
                withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
            }
        }
    }

    private var emptyChatView: some View {
        VStack(spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 48))
                .foregroundStyle(.tertiary)
            Text("Start a Conversation")
                .font(.headline)
                .accessibilityIdentifier("chat.emptyState")
            Text("Select a model and send a message")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private func shouldAnchorToTop(_ message: ChatMessage) -> Bool {
        guard message.role == "assistant" else { return false }
        if let reasoning = message.reasoningContent, !reasoning.isEmpty { return true }
        return ThinkingContentExtractor.extract(from: message.content).hasThinking
    }

    // MARK: - Input Area

    private var inputArea: some View {
        VStack(spacing: 8) {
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

            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message…", text: $viewModel.inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1 ... 5)
                    .padding(10)
                    .background(.regularMaterial, in: .rect(cornerRadius: 12))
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
                .accessibilityIdentifier("chat.sendButton")
            }
            .padding()
        }
        .background(.bar)
    }

    private var canSend: Bool {
        !viewModel.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !viewModel.selectedModel.isEmpty
            && !viewModel.isStreaming
    }

    private func sendOrStop() {
        if viewModel.isStreaming {
            viewModel.stop()
        } else {
            guard canSend else { return }
            viewModel.send(provider: appState.activeProvider)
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
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .foregroundStyle(.primary)
            .accessibilityIdentifier("chat.streamingBubble")
    }
}

// MARK: - Live Structured Bubble (reasoning + content streaming)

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
                    MarkdownText(content)
                        .font(.subheadline)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: .rect(cornerRadius: 16))
                        .foregroundStyle(.primary)
                }
            }
            Spacer(minLength: 40)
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
                .background(.ultraThinMaterial, in: .rect(cornerRadius: 8))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial.opacity(0.5), in: .rect(cornerRadius: 16))
    }
}

// MARK: - Final Message Bubble

private struct FinalMessageBubble: View {
    let message: ChatMessage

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
            if message.role == "user" { Spacer(minLength: 40) }

            VStack(
                alignment: message.role == "user" ? .trailing : .leading,
                spacing: 4
            ) {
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

            if message.role != "user" { Spacer(minLength: 40) }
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
        #if os(iOS)
            UIPasteboard.general.string = text
        #else
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        #endif
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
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

// MARK: - Model Picker Sheet

struct ModelPickerSheet: View {
    let models: [ModelInfo]
    @Binding var selectedModel: String
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        #if os(macOS)
            macBody
        #else
            NavigationStack {
                pickerList
                    .listStyle(.insetGrouped)
                    .navigationTitle("Select Model")
                    .navigationBarTitleDisplayMode(.inline)
                    .searchable(text: $searchText, placement: .automatic, prompt: "Search models…")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }
            }
        #endif
    }

    #if os(macOS)
        /// Plain VStack: NavigationStack + .searchable does not render in macOS popovers.
        private var macBody: some View {
            VStack(spacing: 0) {
                Text("Select Model")
                    .font(.headline)
                    .padding(.vertical, 12)
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                    TextField("Search models…", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                Divider()
                pickerList
                    .listStyle(.inset)
            }
        }
    #endif

    private var pickerList: some View {
        let filtered = models.filter {
            searchText.isEmpty
                || $0.id.localizedCaseInsensitiveContains(searchText)
                || $0.displayName.localizedCaseInsensitiveContains(searchText)
        }
        let grouped = Dictionary(grouping: filtered) { $0.id.components(separatedBy: "/").first ?? "Other" }
            .sorted { $0.key < $1.key }
            .map { (provider: $0.key, models: $0.value) }
        return List {
            if filtered.isEmpty {
                if models.isEmpty {
                    ContentUnavailableView(
                        "No Models",
                        systemImage: "cpu",
                        description: Text("Connect to a server in Settings to load models.")
                    )
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            } else {
                ForEach(grouped, id: \.provider) { group in
                    Section(group.provider) {
                        ForEach(group.models) { model in
                            ModelPickerRow(
                                model: model,
                                isSelected: model.id == selectedModel,
                                onSelect: {
                                    selectedModel = model.id
                                    dismiss()
                                }
                            )
                        }
                    }
                }
            }
        }
    }
}

private struct ModelPickerRow: View {
    let model: ModelInfo
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Text(model.id)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }
}

// MARK: - Chat Settings Sheet (iOS / iPadOS)

#if !os(macOS)
    struct ChatSettingsSheet: View {
        @Bindable var viewModel: ChatViewModel
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                Form {
                    Section("System Prompt") {
                        TextField("System prompt…", text: $viewModel.systemPrompt, axis: .vertical)
                            .lineLimit(3 ... 6)
                    }

                    Section("Parameters") {
                        VStack(alignment: .leading) {
                            HStack {
                                Text("Temperature")
                                Spacer()
                                Text(String(format: "%.1f", viewModel.temperature))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: $viewModel.temperature, in: 0 ... 2, step: 0.1)
                        }

                        VStack(alignment: .leading) {
                            HStack {
                                Text("Max Tokens")
                                Spacer()
                                Text("\(viewModel.maxTokens)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(viewModel.maxTokens) },
                                    set: { viewModel.maxTokens = Int($0) }
                                ),
                                in: 512 ... 32768,
                                step: 512
                            )
                        }

                        Toggle("Include Reasoning", isOn: $viewModel.includeReasoning)
                    }
                }
                .navigationTitle("Chat Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
    }
#endif
