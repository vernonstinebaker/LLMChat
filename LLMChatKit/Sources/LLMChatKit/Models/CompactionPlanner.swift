import Foundation
import LLMChatKit

// MARK: - Compaction Planner

/// Pure planner for folding old conversation turns into an LLM summary.
/// The split is pair-safe: an assistant tool-call turn never ends up separated
/// from its tool results, and the retained tail always starts at a user turn.
public enum CompactionPlanner {
    public struct CompactionPlan: Equatable, Sendable {
        /// The oldest turns to be summarized (a complete, pair-safe block).
        public let summarySource: [ChatMessage]
        /// The recent turns kept verbatim in the request.
        public let retained: [ChatMessage]
    }

    /// Split `messages` into `summarySource` + `retained` when the estimated
    /// token cost exceeds `threshold` × `tokenBudget`. Returns `nil` when the
    /// conversation is under budget or no pair-safe split point exists.
    public static func split(
        messages: [ChatMessage],
        systemPrompt: String,
        threshold: Double,
        tokenBudget: Int,
        maxTokens: Int = 8192
    ) -> CompactionPlan? {
        let budget = tokenBudget > 0 ? tokenBudget : maxTokens
        let systemTokens = TokenEstimator.estimate(systemPrompt)
        let transcriptTokens = TokenEstimator
            .estimate(messages.map(\.content) + messages.compactMap(\.reasoningContent))
        let used = systemTokens + transcriptTokens
        guard Double(used) >= Double(budget) * threshold else { return nil }

        // Candidate split points: right AFTER a completed user turn (i.e. the
        // next message is a user turn again or the head ends with a final
        // assistant turn) and never inside an assistant-tool-call chain.
        var candidates: [Int] = []
        var index = 0
        while index < messages.count {
            let message = messages[index]
            if message.role == "assistant" {
                var end = index
                // Tool results following this assistant call belong to it.
                var cursor = index + 1
                while cursor < messages.count, messages[cursor].role == "tool" {
                    end = cursor
                    cursor += 1
                }
                if message.toolCalls == nil || cursor > index + 1 {
                    // Completed assistant turn (with or without consumed results)
                    let next = cursor
                    if next < messages.count, messages[next].role == "user" {
                        candidates.append(next - 1)
                    } else if next >= messages.count {
                        candidates.append(messages.count - 1)
                    }
                }
                index = cursor
            } else {
                index += 1
            }
        }

        // Pick the largest candidate whose head stays under (1 - margin) of
        // the used tokens, guaranteeing the tail keeps recent context — and
        // keep growing the head until the retained tail fits the budget, so a
        // successful compaction cannot still leave an oversized prompt.
        let target = Int(Double(used) * 0.6)
        var best: Int?
        var headTokens = 0
        var cursor = 0
        for candidate in candidates.sorted() {
            while cursor <= candidate {
                headTokens += TokenEstimator.estimate(messages[cursor].content)
                cursor += 1
            }
            best = candidate
            if headTokens >= target, used - headTokens <= budget {
                break
            }
        }
        guard let splitIndex = best else { return nil }

        // Pair-safety: the head must not end with an unanswered tool chain.
        var headEnd = splitIndex
        while headEnd > 0 {
            let message = messages[headEnd]
            if message.role == "tool" {
                headEnd -= 1
                continue
            }
            if message.role == "assistant", let calls = message.toolCalls, !calls.isEmpty {
                let nextIndex = headEnd + 1
                if nextIndex < messages.count, messages[nextIndex].role == "tool" {
                    headEnd -= 1
                    continue
                }
            }
            break
        }
        guard headEnd > 0, messages[headEnd].role == "assistant" else { return nil }
        let tailStart = messages.index(after: headEnd)
        guard tailStart < messages.endIndex, messages[tailStart].role == "user" else { return nil }

        return CompactionPlan(
            summarySource: Array(messages[...headEnd]),
            retained: Array(messages[tailStart...])
        )
    }

    /// The user-turn text sent to the model to produce a summary of `transcript`.
    public static func summaryRequestText(for transcript: [ChatMessage]) -> String {
        var lines: [String] = [
            "Summarize the following conversation segment. Capture the user's goals, key facts, "
                + "decisions, and any unresolved questions in a compact briefing. "
                + "Keep tool results' essential outcomes.",
            ""
        ]
        for message in transcript {
            let role = message
                .role == "assistant" ? "Assistant" :
                (message.role == "tool" ? "Tool(\(message.toolName ?? "unknown"))" : "User")
            lines.append("[\(role)] \(message.content)")
            if let reasoning = message.reasoningContent, !reasoning.isEmpty {
                lines.append("[Thinking] \(reasoning)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
