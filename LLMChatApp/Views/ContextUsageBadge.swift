import LLMChatKit
import SwiftUI

// MARK: - Context Usage Badge

/// Compact "used / window" token badge for the composer. Hidden when the
/// context window is unknown; turns orange above 80% and red above 95%.
struct ContextUsageBadge: View {
    let usedTokens: Int
    let windowTokens: Int?

    private var ratio: Double? {
        windowTokens.map { Double(usedTokens) / Double($0) }
    }

    private var tint: Color? {
        guard let ratio else { return nil }
        if ratio > 0.95 {
            return .red
        }
        if ratio > 0.80 {
            return .orange
        }
        return nil
    }

    var body: some View {
        if let windowTokens {
            HStack(spacing: 3) {
                Image(systemName: "gauge.with.needle")
                    .font(.caption2)
                Text(
                    "\(TokenEstimator.formattedCount(usedTokens)) / \(TokenEstimator.formattedCount(windowTokens)) tok"
                )
                .monospacedDigit()
            }
            .font(.caption2)
            .foregroundStyle(tint ?? Color.secondary)
            .help("Estimated context usage. \(usageDetail)")
            .accessibilityIdentifier("chat.contextUsageBadge")
        }
    }

    private var usageDetail: String {
        guard let windowTokens, let ratio else { return "" }
        let percent = Int((ratio * 100).rounded())
        return "About \(percent)% of the \(windowTokens)-token context window."
    }
}
