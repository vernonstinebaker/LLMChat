import LLMChatKit
import SwiftUI

// MARK: - Context Usage Badge

/// Compact "used / window" token badge for the composer. Hidden when the
/// context window is unknown; turns orange above 80% of the window, and red
/// once the prompt reaches the outbound send ceiling.
struct ContextUsageBadge: View {
    let usedTokens: Int
    let windowTokens: Int?

    private var sendCeiling: Int {
        CompactionBudget.absoluteCeiling
    }

    private var overSendCeiling: Bool {
        usedTokens >= sendCeiling
    }

    private var ratio: Double? {
        windowTokens.map { Double(usedTokens) / Double($0) }
    }

    private var tint: Color? {
        if overSendCeiling {
            return .red
        }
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
                Image(systemName: overSendCeiling ? "exclamationmark.triangle.fill" : "gauge.with.needle")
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
        let used = TokenEstimator.formattedCount(usedTokens)
        if overSendCeiling {
            return "About \(used) tokens — at or over the "
                + "\(TokenEstimator.formattedCount(sendCeiling))-token send ceiling. Older turns are "
                + "folded into a summary before the request goes out."
        }
        guard let windowTokens, let ratio else { return "" }
        let percent = Int((ratio * 100).rounded())
        return "About \(percent)% of the \(windowTokens)-token context window. Compaction starts at "
            + "\(TokenEstimator.formattedCount(sendCeiling)) tokens."
    }
}
