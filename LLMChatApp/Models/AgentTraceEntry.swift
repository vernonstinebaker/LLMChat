import LLMChatKit

enum AgentTraceEntry: Equatable {
    case user(String)
    case assistant(String, reasoning: String? = nil)
    case toolCall(ToolCall)
    case toolResult(name: String, content: String, toolCallId: String?)

    static func build(from messages: [ChatMessage]) -> [AgentTraceEntry] {
        messages.flatMap(entries(for:))
    }

    private static func entries(for message: ChatMessage) -> [AgentTraceEntry] {
        switch message.role {
        case "user":
            guard !message.content.isEmpty else { return [] }
            return [.user(message.content)]

        case "assistant":
            var entries: [AgentTraceEntry] = []

            if let toolCalls = message.toolCalls, !toolCalls.isEmpty {
                entries.append(contentsOf: toolCalls.map(AgentTraceEntry.toolCall))
            }

            if !message.content.isEmpty || !(message.reasoningContent?.isEmpty ?? true) {
                entries.append(.assistant(message.content, reasoning: message.reasoningContent))
            }

            return entries

        case "tool":
            return [.toolResult(
                name: message.toolName?.isEmpty == false ? message.toolName ?? "tool" : "tool",
                content: message.content,
                toolCallId: message.toolCallId
            )]

        default:
            return []
        }
    }
}

enum AgentTracePresentation {
    static func showsEmptyState(entries: [AgentTraceEntry], streamingToolCalls: [ToolCall]) -> Bool {
        entries.isEmpty && streamingToolCalls.isEmpty
    }

    static func showsWaitingState(
        entries: [AgentTraceEntry],
        isStreaming: Bool,
        streamingToolCalls: [ToolCall]
    ) -> Bool {
        isStreaming && streamingToolCalls.isEmpty && !showsEmptyState(
            entries: entries,
            streamingToolCalls: streamingToolCalls
        )
    }

    static func subtitle(
        for entries: [AgentTraceEntry],
        isStreaming: Bool,
        streamingToolCalls: [ToolCall]
    ) -> String {
        let entryCount = entries.count
        if isStreaming, !streamingToolCalls.isEmpty {
            return "\(entryCount) recorded step\(entryCount == 1 ? "" : "s"), " +
                "\(streamingToolCalls.count) running tool\(streamingToolCalls.count == 1 ? "" : "s")"
        }

        if entryCount == 0 {
            return "Inspect assistant turns, tool calls, and tool results here."
        }

        return "\(entryCount) recorded execution step\(entryCount == 1 ? "" : "s")"
    }
}
