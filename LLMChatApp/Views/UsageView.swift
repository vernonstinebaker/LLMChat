import LLMChatKit
import SwiftUI

// MARK: - Usage Dashboard

/// Token usage across all conversations: totals, per-model and per-day
/// breakdowns, plus an estimated cost from the user-configured price table.
/// Follows LLMServerPlus Insights conventions: stat cards + sectioned lists.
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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                statsGrid

                usageSection(label: "By Model") {
                    if summary.byModel.isEmpty {
                        emptyText
                    } else {
                        ForEach(summary.byModel) { bucket in
                            usageRow(title: bucket.key, turns: bucket.turns, totalTokens: bucket.totalTokens)
                        }
                    }
                }

                usageSection(label: "By Day") {
                    ForEach(summary.byDay, id: \.key) { bucket in
                        usageRow(title: bucket.key, turns: bucket.turns, totalTokens: bucket.totalTokens)
                    }
                }

                priceSection
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear(perform: loadPrices)
        .onChange(of: prices) { _, newValue in
            savePrices(newValue)
        }
    }

    private var emptyText: some View {
        Text("No usage recorded yet.")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }

    private var statsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            statCard(title: "Turns", value: "\(summary.turns)")
            statCard(title: "Prompt Tokens", value: TokenEstimator.formattedCount(summary.promptTokens))
            statCard(title: "Completion Tokens", value: TokenEstimator.formattedCount(summary.completionTokens))
            statCard(title: "Total Tokens", value: TokenEstimator.formattedCount(summary.totalTokens))
            if !prices.isEmpty {
                statCard(
                    title: "Estimated Cost",
                    value: summary.cost(prices: prices).formatted(.currency(code: "USD"))
                )
            }
        }
    }

    private func statCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .rounded).bold())
                .monospacedDigit()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
    }

    private func usageSection(
        label: String,
        @ViewBuilder rows: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSectionLabel(title: label)
            VStack(spacing: 0) {
                rows()
            }
            .glassSurface()
        }
    }

    private func usageRow(title: String, turns: Int, totalTokens: Int) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .lineLimit(1)
            Spacer()
            Text("\(turns) turn\(turns == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(TokenEstimator.formattedCount(totalTokens) + " tok")
                .font(.subheadline)
                .monospacedDigit()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Price Table

    private var priceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSectionLabel(title: "Price Table")

            VStack(spacing: 0) {
                ForEach(prices) { price in
                    HStack {
                        Text(price.modelSubstring)
                            .font(.subheadline)
                        Spacer()
                        Text(
                            "$\(String(format: "%.2f", price.inputDollarsPerMillion)) in / $\(String(format: "%.2f", price.outputDollarsPerMillion)) per 1M"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                if prices.isEmpty {
                    Text("No prices configured.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
            }
            .glassSurface()

            HStack {
                TextField("Model contains…", text: $newSubstring)
                    .autocorrectionDisabled()
                TextField("$/1M in", text: $newInputPrice)
                TextField("$/1M out", text: $newOutputPrice)
                Button("Add") { addPrice() }
                    .disabled(!canAddPrice)
            }
            .font(.caption)

            Text(
                "Costs are estimates from your own per-model prices (USD per 1M tokens). Unpriced models are excluded."
            )
            .font(.caption2)
            .foregroundStyle(.secondary)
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

    // MARK: - Persistence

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
