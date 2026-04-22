import LLMChatKit
import SwiftUI

struct MessageBubble: View {
    let message: ChatMessage

    private var isUser: Bool {
        message.role == "user"
    }

    var body: some View {
        if isUser {
            userBubble
        } else {
            assistantBubble
        }
    }

    // MARK: - User

    private var userBubble: some View {
        HStack {
            Spacer(minLength: 60)
            Text(message.content)
                .font(.body)
                .foregroundStyle(.white)
                .padding(12)
                .background(Color.blue)
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    // MARK: - Assistant

    private var assistantBubble: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                if let reasoning = message.reasoningContent, !reasoning.isEmpty {
                    ReasoningDisclosure(reasoning: reasoning)
                }
                if !message.content.isEmpty {
                    Text(message.content)
                        .font(.body)
                        .foregroundStyle(.primary)
                }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            Spacer(minLength: 60)
        }
    }
}

// MARK: - Reasoning Disclosure

private struct ReasoningDisclosure: View {
    let reasoning: String
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(
            isExpanded: $isExpanded,
            content: {
                Text(reasoning)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            },
            label: {
                Label("Thinking", systemImage: "brain")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        )
    }
}
