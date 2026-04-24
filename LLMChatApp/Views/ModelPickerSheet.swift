import LLMChatKit
import SwiftUI

// MARK: - Model Picker Sheet

struct ModelPickerSheet: View {
    let models: [ModelInfo]
    var modelPreferences: ModelPreferences
    var isLoading: Bool = false
    var errorMessage: String?
    var onRefresh: (() -> Void)?
    @Binding var selectedModel: String
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        #if os(macOS)
            macBody
        #else
            NavigationStack {
                pickerList
                    .listStyle(.insetGrouped)
                    .navigationTitle("Select Model")
                    .navigationBarTitleDisplayMode(.inline)
                    .searchable(text: $searchText, placement: .automatic, prompt: "Search models…")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { dismiss() }
                        }
                    }
            }
        #endif
    }

    #if os(macOS)
        /// Plain VStack: NavigationStack + .searchable does not render in macOS popovers.
        private var macBody: some View {
            VStack(spacing: 0) {
                Text("Select Model")
                    .font(.headline)
                    .padding(.vertical, 12)
                Divider()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                    TextField("Search models…", text: $searchText)
                        .textFieldStyle(.plain)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                Divider()
                pickerList
                    .listStyle(.inset)
            }
        }
    #endif

    private var pickerList: some View {
        let sorted = modelPreferences.sorted(models)
        let filtered = sorted.filter {
            searchText.isEmpty
                || $0.id.localizedCaseInsensitiveContains(searchText)
                || $0.displayName.localizedCaseInsensitiveContains(searchText)
        }
        return List {
            if isLoading {
                ProgressView("Loading models…")
                    .frame(maxWidth: .infinity, minHeight: 180)
            } else if let errorMessage, !errorMessage.isEmpty {
                ContentUnavailableView(
                    "Couldn’t Load Models",
                    systemImage: "exclamationmark.triangle",
                    description: Text(errorMessage)
                )
                if let onRefresh {
                    Button("Retry", action: onRefresh)
                }
            } else if filtered.isEmpty {
                if models.isEmpty {
                    ContentUnavailableView(
                        "No Models",
                        systemImage: "cpu",
                        description: Text("Connect to a server in Settings to load models.")
                    )
                    if let onRefresh {
                        Button("Refresh Models", action: onRefresh)
                    }
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
            } else {
                ForEach(filtered) { model in
                    ModelPickerRow(
                        model: model,
                        isSelected: model.id == selectedModel,
                        isFavorite: modelPreferences.isFavorite(model.id),
                        onSelect: {
                            selectedModel = model.id
                            dismiss()
                        },
                        onToggleFavorite: {
                            modelPreferences.toggleFavorite(modelID: model.id)
                        }
                    )
                }
            }
        }
    }
}

// MARK: - Model Picker Row

private struct ModelPickerRow: View {
    let model: ModelInfo
    let isSelected: Bool
    let isFavorite: Bool
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Text(model.id)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                }
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        #if os(iOS)
        .swipeActions(edge: .leading) {
            Button {
                onToggleFavorite()
            } label: {
                Label(
                    isFavorite ? "Unfavorite" : "Favorite",
                    systemImage: isFavorite ? "star.slash" : "star"
                )
            }
            .tint(.yellow)
        }
        #else
        .contextMenu {
                    Button {
                        onToggleFavorite()
                    } label: {
                        Label(
                            isFavorite ? "Remove Favorite" : "Add Favorite",
                            systemImage: isFavorite ? "star.slash" : "star"
                        )
                    }
                }
        #endif
    }
}
