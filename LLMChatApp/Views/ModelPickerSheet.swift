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
                .accessibilityIdentifier("modelPicker.root")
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
                                .accessibilityIdentifier("modelPicker.cancel")
                        }
                    }
            }
            .accessibilityIdentifier("modelPicker.root")
        #endif
    }

    #if os(macOS)
        /// Plain VStack: NavigationStack + .searchable does not render in macOS popovers.
        private var macBody: some View {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Select Model")
                            .font(.headline)
                        Text("\(models.count) available")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    if let onRefresh {
                        Button {
                            onRefresh()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.plain)
                        .help("Refresh Models")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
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
                .background(Color.secondary.opacity(0.06))
                Divider()
                pickerList
                    .listStyle(.inset)
            }
        }
    #endif

    private var pickerList: some View {
        let sorted = modelPreferences.sorted(models)
        #if os(macOS)
            let favoriteModels = sorted.filter { modelPreferences.isFavorite($0.id) }
        #endif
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
                #if os(macOS)
                    if searchText.isEmpty, !favoriteModels.isEmpty {
                        Section("Favorites") {
                            ForEach(favoriteModels) { model in
                                pickerRow(for: model)
                            }
                        }
                    }

                    Section(searchText.isEmpty ? "All Models" : "Matches") {
                        ForEach(filtered) { model in
                            pickerRow(for: model)
                        }
                    }
                #else
                    ForEach(filtered) { model in
                        pickerRow(for: model)
                    }
                #endif
            }
        }
    }

    private func pickerRow(for model: ModelInfo) -> some View {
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

// MARK: - Model Picker Row

private struct ModelPickerRow: View {
    let model: ModelInfo
    let isSelected: Bool
    let isFavorite: Bool
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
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
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
