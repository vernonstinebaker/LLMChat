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
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: searchText)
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
            .searchable(text: $searchText, prompt: "Search models…")
            .task { await load() }
            .refreshable { await load() }
    }

    private var modelList: some View {
        List {
            Section("\(filtered.count) model\(filtered.count == 1 ? "" : "s")") {
                ForEach(filtered) { model in
                    HStack(spacing: 12) {
                        Image(systemName: "cpu")
                            .font(.caption)
                            .foregroundStyle(.tint)
                            .frame(width: 28, height: 28)
                            .background(Color.accentColor.opacity(0.1), in: .circle)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(model.displayName)
                                .font(.subheadline)
                            Text(model.id)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if appState.modelPreferences.isFavorite(model.id) {
                            Image(systemName: "star.fill")
                                .font(.caption)
                                .foregroundStyle(.yellow)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        #if os(macOS)
        .listStyle(.inset)
        #else
        .listStyle(.insetGrouped)
        #endif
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
