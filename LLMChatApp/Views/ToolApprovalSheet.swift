import LLMChatKit
import SwiftUI

// MARK: - Tool Approval Sheet

/// Human-in-the-loop approval for a mutating workspace tool call, showing the
/// pretty-printed arguments before the agent is allowed to proceed.
struct ToolApprovalSheet: View {
    let toolCall: ToolCall
    let onDecision: (Bool, Bool) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Label {
                    Text("The assistant wants to run **\(toolCall.name)**.")
                } icon: {
                    Image(systemName: "exclamationmark.shield")
                        .foregroundStyle(.orange)
                }
                .font(.body)

                Text("This modifies files in the attached project.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                GroupBox {
                    ScrollView {
                        Text(prettyArguments)
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(minHeight: 80, maxHeight: 220)
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .navigationTitle("Approve Tool")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Deny", role: .destructive) {
                            onDecision(false, false)
                        }
                        .accessibilityIdentifier("approval.deny")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Always Allow") {
                            onDecision(true, true)
                        }
                        .accessibilityIdentifier("approval.always")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Approve") {
                            onDecision(true, false)
                        }
                        .accessibilityIdentifier("approval.approve")
                    }
                }
        }
        .frame(minWidth: 380, minHeight: 260)
        .appSheetPresentation()
    }

    private var prettyArguments: String {
        guard
            let data = toolCall.argumentsJSON.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
            let text = String(data: pretty, encoding: .utf8) else
        {
            return toolCall.argumentsJSON
        }
        return text
    }
}
