import Foundation
import LLMChatKit

// MARK: - Compaction Settings

/// User-facing compaction knobs, persisted in UserDefaults.
struct CompactionSettings: Sendable, Equatable {
    var enabled: Bool
    var threshold: Double
    var tokenBudget: Int

    static func load(defaults: UserDefaults = .standard) -> CompactionSettings {
        let enabled = defaults.bool(forKey: "llmchat_compaction_enabled")
        var threshold = defaults.double(forKey: "llmchat_compaction_threshold")
        if threshold == 0 {
            threshold = 0.8
        }
        let budget = defaults.integer(forKey: "llmchat_compaction_budget")
        return CompactionSettings(
            enabled: enabled,
            threshold: threshold,
            tokenBudget: budget > 0 ? budget : 128_000
        )
    }
}

// MARK: - Compacting Chat Runtime

/// Decorator that folds old conversation turns into an LLM-generated summary
/// before dispatching the request. The visible transcript is untouched — only
/// the outgoing request is compacted, and only when it exceeds the threshold.
final class CompactingChatRuntime: ChatRuntime, @unchecked Sendable {
    let base: any ChatRuntime
    private let summarizer: @Sendable ([ChatMessage]) async throws -> String
    private let settingsProvider: @Sendable () -> CompactionSettings

    init(
        base: some ChatRuntime,
        summarizer: @escaping @Sendable ([ChatMessage]) async throws -> String,
        settingsProvider: @escaping @Sendable () -> CompactionSettings
    ) {
        self.base = base
        self.summarizer = summarizer
        self.settingsProvider = settingsProvider
    }

    func stream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatRuntimeEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let settings = settingsProvider()
                    var effectiveRequest = request
                    if settings.enabled, settings.threshold > 0 {
                        let systemPrompt = request.messages.first(where: { $0.role == "system" })?.content ?? ""
                        // Summarization failures never block the user: the
                        // request proceeds uncompacted instead.
                        if
                            let plan = CompactionPlanner.split(
                                messages: request.messages,
                                systemPrompt: systemPrompt,
                                threshold: settings.threshold,
                                tokenBudget: settings.tokenBudget
                            )
                        {
                            let summary = try? await summarizer(plan.summarySource)
                            if let summary, !summary.isEmpty {
                                var messages: [ChatMessage] = []
                                for message in request.messages where message.role == "system" {
                                    messages.append(message)
                                }
                                messages.append(ChatMessage(
                                    role: "user",
                                    content: "[Earlier conversation summary]\n\(summary)"
                                ))
                                messages.append(contentsOf: plan.retained)
                                effectiveRequest = request
                                effectiveRequest.messages = messages
                            }
                        }
                    }
                    for try await event in base.stream(effectiveRequest) {
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}

enum CompactionSkipError: Error {
    case emptySummary
}
