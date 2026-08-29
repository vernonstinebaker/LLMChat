import LLMChatKit
import SwiftUI

// MARK: - Chat Parameters Pane

/// Chat-scoped configuration shown in the macOS inspector: system prompt,
/// context compaction, and sampling.
struct ChatParametersPane: View {
    @Environment(AppState.self) private var appState
    @Bindable var viewModel: ChatViewModel

    @AppStorage("llmchat_compaction_enabled") private var compactionEnabled = false
    @AppStorage("llmchat_compaction_threshold") private var compactionThreshold = 0.8

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                MacInspectorCard(title: "System Prompt", subtitle: "Instructions pinned to this chat.") {
                    TextField(
                        "Optional system prompt…",
                        text: $viewModel.systemPrompt,
                        axis: .vertical
                    )
                    .textFieldStyle(.plain)
                    .lineLimit(4 ... 10)
                    .padding(10)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                MacInspectorCard(
                    title: "Context Compaction",
                    subtitle: "Fold old turns into a summary when the context fills up."
                ) {
                    Toggle("Compact long conversations", isOn: $compactionEnabled)
                    if compactionEnabled {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Threshold")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.0f%%", compactionThreshold * 100))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: $compactionThreshold, in: 0.5 ... 0.95, step: 0.05)
                        }
                    }
                }

                MacInspectorCard(title: "Sampling", subtitle: "Tune creativity and response budget.") {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Response creativity")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.1f", viewModel.temperature))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(value: $viewModel.temperature, in: 0 ... 2, step: 0.1)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Response budget")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(viewModel.maxTokens)")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(viewModel.maxTokens) },
                                    set: { viewModel.maxTokens = Int($0.rounded()) }
                                ),
                                in: 512 ... 32768,
                                step: 512
                            )
                        }
                    }
                }
            }
            .padding(DesignTokens.Spacing.lg)
        }
        .background(.bar)
        .persistsChatParameters(appState, viewModel)
    }
}

// MARK: - Inspector Card

struct MacInspectorCard<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: .rect(cornerRadius: DesignTokens.CornerRadius.card, style: .continuous))
    }
}
