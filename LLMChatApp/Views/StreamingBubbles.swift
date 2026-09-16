// MARK: - Streaming Bubbles

import LLMChatKit
import SwiftUI

struct StreamingBubble: View {
    let content: String

    var body: some View {
        Text(content.trimmingBlankLines)
            .font(.subheadline)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: .rect(cornerRadius: DesignTokens.CornerRadius.bubble))
            .foregroundStyle(.primary)
            .accessibilityIdentifier("chat.streamingBubble")
    }
}

struct LiveThinkingDoneRow: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "brain")
                .font(.caption)
            Text("Thinking")
                .font(.caption)
                .fontWeight(.medium)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.regularMaterial.opacity(0.5), in: Capsule())
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LiveStructuredBubble: View {
    let reasoning: String
    let content: String

    private var responseHasStarted: Bool {
        !reasoning.isEmpty && !content.isEmpty
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                if !reasoning.isEmpty {
                    if responseHasStarted {
                        LiveThinkingDoneRow()
                            .transition(.opacity)
                    } else {
                        LiveThinkingBubble(content: reasoning)
                            .transition(.opacity)
                    }
                }
                if !content.isEmpty {
                    CodeBlockView(content: content.trimmingBlankLines)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: .rect(cornerRadius: DesignTokens.CornerRadius.bubble))
                }
            }
            .animation(.easeOut(duration: 0.2), value: responseHasStarted)

            Spacer(minLength: 40)
        }
    }
}

struct LiveThinkingBubble: View {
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

            Text(content.trimmingBlankLines)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThinMaterial, in: .rect(cornerRadius: DesignTokens.CornerRadius.chip))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial.opacity(0.5), in: .rect(cornerRadius: DesignTokens.CornerRadius.bubble))
    }
}

struct LiveToolCallBubble: View {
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
        .background(.regularMaterial.opacity(0.5), in: .rect(cornerRadius: DesignTokens.CornerRadius.bubble))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Executing")
        .accessibilityIdentifier("chat.liveToolBubble")
    }
}

struct FinalMessageBubble: View {
    let message: ChatMessage
    var onRetry: (() -> Void)?
    var onEdit: (() -> Void)?
    var onDelete: (() -> Void)?
    var isSearchMatch = false
    var isCurrentSearchMatch = false
    @State private var messageToDelete: ChatMessage?

    private var assistantDisplay: (reasoning: String?, response: String) {
        let response = message.content.trimmingBlankLines
        if let reasoning = message.reasoningContent {
            let trimmed = reasoning.trimmingBlankLines
            return (trimmed.isEmpty ? nil : trimmed, response)
        }
        let extracted = ThinkingContentExtractor.extract(from: message.content)
        let thinking = extracted.thinking.trimmingBlankLines
        return (
            extracted.hasThinking && !thinking.isEmpty ? thinking : nil,
            extracted.hasThinking ? extracted.mainContent.trimmingBlankLines : response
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

                    if let toolCalls = message.toolCalls, !toolCalls.isEmpty {
                        ForEach(toolCalls, id: \.id) { call in
                            ToolCallTranscriptRow(call: call)
                        }
                    }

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
                                .offset(y: -8)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: .rect(cornerRadius: DesignTokens.CornerRadius.bubble))
                        .foregroundStyle(.primary)
                    }
                } else if message.role == "tool" {
                    ToolResultTranscriptBubble(
                        toolName: message.toolName,
                        content: message.content
                    )
                } else {
                    HStack(alignment: .top, spacing: 8) {
                        Text(message.content)
                            .font(.subheadline)
                            .textSelection(.enabled)
                        CopyButton(text: message.content, tint: .white.opacity(0.7))
                            .offset(y: -8)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: .rect(cornerRadius: DesignTokens.CornerRadius.bubble))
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
                    copyToClipboard(assistantDisplay.response)
                } label: {
                    Label("Copy Response", systemImage: "doc.on.doc")
                }
                if let reasoning = assistantDisplay.reasoning, !reasoning.isEmpty {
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
                if let edit = onEdit {
                    Button {
                        edit()
                    } label: {
                        Label("Edit", systemImage: "pencil")
                    }
                    .accessibilityIdentifier("chat.editMessage")
                }
            }
            if onDelete != nil {
                Button {
                    messageToDelete = message
                } label: {
                    Label("Delete", systemImage: "trash")
                }
                .accessibilityIdentifier("chat.deleteMessage")
            }
        }
        .confirmationDialog(
            "Delete this message?",
            item: $messageToDelete,
            titleVisibility: .visible
        ) { _ in
            Button("Delete", role: .destructive) {
                onDelete?()
            }
            Button("Cancel") {}
        } message: { message in
            if message.toolCalls != nil {
                Text("Its tool results will be removed too.")
            } else if message.role == "tool" {
                Text("The tool call that produced it will be removed too.")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(
            message.role == "assistant" ? "chat.assistantMessage" : "chat.userMessage"
        )
        .background {
            if isCurrentSearchMatch {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: 2)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            } else if isSearchMatch {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.accentColor.opacity(0.4), lineWidth: 1)
            }
        }
    }
}
