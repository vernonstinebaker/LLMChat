import LLMChatKit
import SwiftUI

// MARK: - Usage Dashboard

/// Token usage across all conversations: totals, per-model and per-day
/// breakdowns, plus an estimated cost from the user-configured price table.
struct UsageView: View {
    @Environment(AppState.self) private var appState

    @State private var prices: [ModelPricing] = []
    @State private var newSubstring = ""
    @State private var newInputPrice = ""
    @State private var newOutputPrice = ""

    private static let pricesKey = "llmchat_model_prices"

    private var summary: UsageSummary {
        UsageSummary.summarize(conversations: appState.conversationStore.conversations)
    }

    var body: some View {
        Form {
            Section("Total") {
                LabeledContent("Turns", value: "\(summary.turns)")
                LabeledContent("Prompt tokens", value: TokenEstimator.formattedCount(summary.promptTokens))
                LabeledContent("Completion tokens", value: TokenEstimator.formattedCount(summary.completionTokens))
                LabeledContent("Total tokens", value: TokenEstimator.formattedCount(summary.totalTokens))
                if !prices.isEmpty {
                    let cost = summary.cost(prices: prices)
                    LabeledContent("Estimated cost") {
                        Text(cost, format: .currency(code: "USD"))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("By Model") {
                if summary.byModel.isEmpty {
                    Text("No usage recorded yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(summary.byModel) { bucket in
                    usageRow(title: bucket.key, bucket: bucket)
                }
            }

            Section("By Day") {
                ForEach(summary.byDay) { bucket in
                    usageRow(title: bucket.key, bucket: bucket)
                }
            }

            priceSection
        }
        .formStyle(.grouped)
        .onAppear(perform: loadPrices)
        .onChange(of: prices) { _, newValue in
            savePrices(newValue)
        }
    }

    private func usageRow(title: String, bucket: UsageSummary.Bucket) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .lineLimit(1)
                Spacer()
                Text(TokenEstimator.formattedCount(bucket.totalTokens) + " tok")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Text(
                "\(bucket.turns) turn\(bucket.turns == 1 ? "" : "s") · \(TokenEstimator.formattedCount(bucket.promptTokens)) in / \(TokenEstimator.formattedCount(bucket.completionTokens)) out"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var priceSection: some View {
        Section {
            ForEach(prices) { price in
                VStack(alignment: .leading, spacing: 2) {
                    Text(price.modelSubstring)
                        .font(.subheadline)
                    Text(
                        "$\(String(format: "%.2f", price.inputDollarsPerMillion)) in / $\(String(format: "%.2f", price.outputDollarsPerMillion)) per 1M"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in
                prices.remove(atOffsets: offsets)
            }

            HStack {
                TextField("Model contains…", text: $newSubstring)
                    .autocorrectionDisabled()
                TextField("$/1M in", text: $newInputPrice)
                TextField("$/1M out", text: $newOutputPrice)
                Button("Add") { addPrice() }
                    .disabled(!canAddPrice)
            }
        } header: {
            Text("Price Table")
        } footer: {
            Text(
                "Costs are estimates from your own per-model prices (USD per 1M tokens). Unpriced models are excluded."
            )
        }
    }

    private var canAddPrice: Bool {
        guard !newSubstring.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        return Double(newInputPrice) != nil && Double(newOutputPrice) != nil
    }

    private func addPrice() {
        guard
            let input = Double(newInputPrice),
            let output = Double(newOutputPrice) else { return }
        let substring = newSubstring.trimmingCharacters(in: .whitespaces)
        prices.removeAll { $0.modelSubstring.localizedCaseInsensitiveCompare(substring) == .orderedSame }
        prices.append(ModelPricing(
            modelSubstring: substring,
            inputDollarsPerMillion: input,
            outputDollarsPerMillion: output
        ))
        newSubstring = ""
        newInputPrice = ""
        newOutputPrice = ""
    }

    private func loadPrices() {
        guard
            let data = UserDefaults.standard.data(forKey: Self.pricesKey),
            let decoded = try? JSONDecoder().decode([ModelPricing].self, from: data) else { return }
        prices = decoded
    }

    private func savePrices(_ value: [ModelPricing]) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: Self.pricesKey)
        }
    }
}
