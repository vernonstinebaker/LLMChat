#if os(macOS)
    import LLMChatKit
    import SwiftUI

    struct AgentTraceView: View {
        let entries: [AgentTraceEntry]
        var isStreaming: Bool = false
        var streamingToolCalls: [ToolCall] = []

        var body: some View {
            if entries.isEmpty, streamingToolCalls.isEmpty {
                ContentUnavailableView(
                    "No Trace Yet",
                    systemImage: "list.bullet.rectangle",
                    description: Text("Send a message with tools or assistant output to inspect execution here.")
                )
                .accessibilityIdentifier("trace.empty")
            } else {
                List {
                    ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                        AgentTraceRow(entry: entry)
                    }

                    if !streamingToolCalls.isEmpty {
                        Section("In Progress") {
                            ForEach(streamingToolCalls, id: \.id) { toolCall in
                                AgentTraceToolCallRow(toolCall: toolCall, isLive: true)
                            }
                        }
                    } else if isStreaming {
                        Section("In Progress") {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .scaleEffect(0.7)
                                Text("Waiting for the next runtime event…")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .listStyle(.plain)
                .accessibilityIdentifier("trace.list")
            }
        }
    }

    private struct AgentTraceRow: View {
        let entry: AgentTraceEntry

        var body: some View {
            switch entry {
            case let .user(content):
                AgentTraceMessageRow(
                    title: "User",
                    systemImage: "person.crop.circle",
                    content: content,
                    accent: .secondary
                )

            case let .assistant(content, reasoning):
                AgentTraceAssistantRow(content: content, reasoning: reasoning)

            case let .toolCall(toolCall):
                AgentTraceToolCallRow(toolCall: toolCall)

            case let .toolResult(name, content, _):
                AgentTraceToolResultRow(toolName: name, content: content)
            }
        }
    }

    private struct AgentTraceMessageRow: View {
        let title: String
        let systemImage: String
        let content: String
        let accent: Color

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Label(title, systemImage: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)

                Text(content.isEmpty ? "(empty)" : content)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        }
    }

    private struct AgentTraceAssistantRow: View {
        let content: String
        let reasoning: String?
        @State private var isReasoningExpanded = false

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Label("Assistant", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)

                Text(content.isEmpty ? "(no final response content)" : content)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let reasoning, !reasoning.isEmpty {
                    Button {
                        withAnimation(.spring(response: 0.3)) { isReasoningExpanded.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "brain")
                                .font(.caption)
                            Text("Thinking")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption2.bold())
                                .rotationEffect(.degrees(isReasoningExpanded ? 0 : -90))
                        }
                        .foregroundStyle(.secondary)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)

                    if isReasoningExpanded {
                        Text(reasoning)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private struct AgentTraceToolCallRow: View {
        let toolCall: ToolCall
        var isLive = false
        @State private var isExpanded = false

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(.spring(response: 0.3)) { isExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "hammer")
                            .font(.caption)
                        Text(toolCall.name)
                            .font(.caption.weight(.medium))
                        if isLive {
                            ProgressView()
                                .scaleEffect(0.65)
                        }
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.caption2.bold())
                            .rotationEffect(.degrees(isExpanded ? 0 : -90))
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)

                if isExpanded {
                    Text(toolCall.argumentsJSON)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .padding(.vertical, 4)
        }
    }

    private struct AgentTraceToolResultRow: View {
        let toolName: String
        let content: String
        @State private var isExpanded = false

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(.spring(response: 0.3)) { isExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.merge")
                            .font(.caption)
                        Text(toolName)
                            .font(.caption.weight(.medium))
                        Text("result")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.caption2.bold())
                            .rotationEffect(.degrees(isExpanded ? 0 : -90))
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)

                if isExpanded {
                    Text(content)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .padding(.vertical, 4)
        }
    }
#endif
