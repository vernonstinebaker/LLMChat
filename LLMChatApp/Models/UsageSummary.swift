import Foundation
import LLMChatKit

// MARK: - Model Pricing

/// User-configured price per model-family substring, in dollars per million
/// tokens. Matching is case-insensitive "contains" on the model name.
struct ModelPricing: Codable, Equatable, Identifiable {
    var modelSubstring: String
    var inputDollarsPerMillion: Double
    var outputDollarsPerMillion: Double

    var id: String {
        modelSubstring
    }

    func matches(model: String) -> Bool {
        model.localizedCaseInsensitiveContains(modelSubstring)
    }

    func cost(promptTokens: Int, completionTokens: Int) -> Double {
        Double(promptTokens) / 1_000_000 * inputDollarsPerMillion
            + Double(completionTokens) / 1_000_000 * outputDollarsPerMillion
    }
}

// MARK: - Usage Summary

/// Aggregated token usage across conversations, bucketed by model and by day.
/// All values are estimates derived from provider-reported token counts.
struct UsageSummary {
    struct Bucket: Equatable, Identifiable {
        let key: String
        let promptTokens: Int
        let completionTokens: Int
        let totalTokens: Int
        let turns: Int

        var id: String {
            key
        }
    }

    let promptTokens: Int
    let completionTokens: Int
    let totalTokens: Int
    let turns: Int
    let byModel: [Bucket]
    let byDay: [Bucket]

    /// Dollar cost using the first matching price entry per model bucket;
    /// models without a matching price contribute nothing.
    func cost(prices: [ModelPricing]) -> Double {
        byModel.reduce(0) { total, bucket in
            if let price = prices.first(where: { $0.matches(model: bucket.key) }) {
                return total + price.cost(
                    promptTokens: bucket.promptTokens,
                    completionTokens: bucket.completionTokens
                )
            }
            return total
        }
    }

    private struct Accumulator {
        var prompt = 0
        var completion = 0
        var total = 0
        var turns = 0
    }

    static func summarize(
        conversations: [ConversationRecord],
        calendar: Calendar = .current
    ) -> UsageSummary {
        var prompt = 0
        var completion = 0
        var total = 0
        var turns = 0
        var byModel: [String: Accumulator] = [:]
        var byDay: [Date: Accumulator] = [:]

        for conversation in conversations {
            let model = conversation.selectedModel.isEmpty ? "unknown" : conversation.selectedModel
            for message in conversation.messages.sorted(by: { $0.order < $1.order }) where message.totalTokens > 0 {
                let p = message.promptTokens
                let c = message.completionTokens
                let t = message.totalTokens
                prompt += p
                completion += c
                total += t
                turns += 1

                var modelBucket = byModel[model] ?? Accumulator()
                modelBucket.prompt += p
                modelBucket.completion += c
                modelBucket.total += t
                modelBucket.turns += 1
                byModel[model] = modelBucket

                let day = calendar.startOfDay(for: message.createdAt)
                var dayBucket = byDay[day] ?? Accumulator()
                dayBucket.prompt += p
                dayBucket.completion += c
                dayBucket.total += t
                dayBucket.turns += 1
                byDay[day] = dayBucket
            }
        }

        let modelBuckets = byModel
            .map { key, value in
                Bucket(
                    key: key,
                    promptTokens: value.prompt,
                    completionTokens: value.completion,
                    totalTokens: value.total,
                    turns: value.turns
                )
            }
            .sorted { $0.totalTokens > $1.totalTokens }
        let dayBuckets = byDay
            .map { key, value in
                Bucket(
                    key: key.formatted(date: .abbreviated, time: .omitted),
                    promptTokens: value.prompt,
                    completionTokens: value.completion,
                    totalTokens: value.total,
                    turns: value.turns
                )
            }
            .sorted { $0.key < $1.key }

        return UsageSummary(
            promptTokens: prompt,
            completionTokens: completion,
            totalTokens: total,
            turns: turns,
            byModel: modelBuckets,
            byDay: dayBuckets
        )
    }
}
