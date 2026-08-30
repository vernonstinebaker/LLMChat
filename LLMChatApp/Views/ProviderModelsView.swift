import LLMChatKit
import SwiftUI

// MARK: - Provider Models Drill-Down

/// Live model list for one provider profile, navigated from the Providers
/// settings section.
struct ProviderModelsView: View {
    @Environment(AppState.self) private var appState
    let profile: ProviderProfile

    @State private var models: [ModelInfo] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var searchText = ""
    @Environment(\.dismiss) private var dismiss

    private var filtered: [ModelInfo] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return models }
        return models.filter {
            $0.id.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Loading models…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage {
                ContentUnavailableView {
                    Label("Couldn't Load Models", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Retry") {
                        Task { await load() }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("providerModels.retry")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                modelList
            }
        }
        .navigationTitle(profile.name.isEmpty ? "Models" : profile.name)
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
        #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        #if os(macOS)
            .onExitCommand { dismiss() }
        #endif
            .searchable(
                text: $searchText,
                placement: .toolbar,
                prompt: "Search models..."
            )
            .task { await load() }
            .refreshable { await load() }
    }

    @State private var groupExpanded = true

    /// LLMServerPlus Models-tab conventions: collapsible provider group with
    /// count, cube-icon rows, short name + monospaced id.
    private var modelList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SettingsSectionLabel(title: "Models (\(filtered.count))")

                Button {
                    withAnimation(.spring(duration: 0.3)) {
                        groupExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .rotationEffect(.degrees(groupExpanded ? 90 : 0))
                        Text(profile.name.isEmpty ? "Models" : profile.name)
                            .font(.subheadline.weight(.semibold))
                        Text("\(filtered.count)")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.thinMaterial, in: Capsule())
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("providerModels.groupHeader")

                if groupExpanded {
                    VStack(spacing: 0) {
                        ForEach(filtered) { model in
                            modelRow(model)
                            Divider()
                                .padding(.leading, 40)
                        }
                    }
                    .glassSurface()
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func modelRow(_ model: ModelInfo) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "cube")
                .font(.caption)
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
                .background(Color.accentColor.opacity(0.1), in: .circle)

            VStack(alignment: .leading, spacing: 2) {
                Text(ModelPickerAggregator.shortName(model.id))
                    .font(.subheadline)
                Text(model.id)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            models = try await appState.fetchModels(for: profile)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
