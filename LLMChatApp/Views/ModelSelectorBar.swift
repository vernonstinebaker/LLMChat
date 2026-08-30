import LLMChatKit
import SwiftUI

// MARK: - Model Selector Bar (PiChat style)

/// Full-width plain button on `.bar`: cpu icon, two-line provider + model
/// stack, typing indicator while streaming, and an up/down chevron. Opens the
/// PiChat-style selection sheet.
struct ModelSelectorBar: View {
    @Environment(AppState.self) private var appState
    @Bindable var viewModel: ChatViewModel

    @State private var showPicker = false

    private var selectedEntry: ModelPickerAggregator.Entry? {
        ModelPickerAggregator.entry(
            for: viewModel.selectedModel,
            profiles: appState.providerProfiles,
            catalogs: appState.modelCatalogState.catalogs,
            activeProfileID: appState.activeProviderProfileID
        )
    }

    var body: some View {
        Button {
            showPicker = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "cpu")
                    .foregroundStyle(.secondary)
                    .font(.caption)

                if viewModel.selectedModel.isEmpty {
                    Text("Select Model")
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(selectedEntry?.profileName ?? "")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(viewModel.selectedModel.components(separatedBy: "/").last ?? viewModel.selectedModel)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if viewModel.isStreaming {
                    TypingIndicatorView()
                }

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .disabled(viewModel.isStreaming)
        .accessibilityIdentifier("chat.modelSelector")
        .sheet(isPresented: $showPicker) {
            ModelSelectorSheet(selectedModel: viewModel.selectedModel) { modelID, profileID in
                viewModel.selectedModel = modelID
                appState.activeProviderProfileID = profileID
                appState.currentConversation?.selectedModel = modelID
                appState.currentConversation?.providerProfileID = profileID
                appState.persistChatParameters()
            }
        }
    }
}

// MARK: - Selection Sheet (PiChat style, 340×440)

struct ModelSelectorSheet: View {
    @Environment(AppState.self) private var appState
    let selectedModel: String
    let onModelSelected: (String, UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var isLoading = false

    private var groups: [ModelPickerAggregator.Group] {
        ModelPickerAggregator.groups(
            profiles: appState.providerProfiles,
            catalogs: appState.modelCatalogState.catalogs
        )
    }

    private var filteredGroups: [ModelPickerAggregator.Group] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return groups }
        return groups.compactMap { group in
            let models = group.models.filter { $0.id.localizedCaseInsensitiveContains(query) }
            return models.isEmpty ? nil : ModelPickerAggregator.Group(
                profileID: group.profileID,
                profileName: group.profileName,
                models: models
            )
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                    favoritesSection
                }
                ForEach(filteredGroups) { group in
                    Section(group.profileName) {
                        ForEach(group.models) { model in
                            modelRow(modelID: model.id, profileID: group.profileID, profileName: group.profileName)
                        }
                    }
                }
                if filteredGroups.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }

                Section("Custom") {
                    customModelField
                }
            }
            .listStyle(.inset)
            .searchable(text: $searchText, prompt: "Search models...")
            .navigationTitle("Select Model")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            Task { await appState.loadModels() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .disabled(isLoading)
                        .accessibilityIdentifier("modelPicker.refresh")
                    }
                }
        }
        .frame(width: 340, height: 440)
        .onAppear {
            if appState.availableModels.isEmpty {
                Task { await appState.loadModels() }
            }
        }
    }

    private var favoritesSection: some View {
        Section {
            ForEach(favoriteModels, id: \.modelID) { entry in
                modelRow(modelID: entry.modelID, profileID: entry.profileID, profileName: entry.profileName)
            }
        } header: {
            Label("Favorites", systemImage: "star.fill")
                .foregroundStyle(.yellow)
        }
    }

    private var favoriteModels: [ModelPickerAggregator.Entry] {
        appState.modelPreferences.favoriteModelIDs.sorted().compactMap { id in
            ModelPickerAggregator.entry(
                for: id,
                profiles: appState.providerProfiles,
                catalogs: appState.modelCatalogState.catalogs,
                activeProfileID: appState.activeProviderProfileID
            )
        }
    }

    @State private var customModelID = ""

    private var customModelField: some View {
        HStack {
            TextField("Enter model id…", text: $customModelID)
                .autocorrectionDisabled()
            Button("Use") {
                select(customModelID.trimmingCharacters(in: .whitespaces))
            }
            .disabled(customModelID.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityIdentifier("modelPicker.useCustom")
        }
    }

    private func modelRow(modelID: String, profileID: UUID, profileName: String) -> some View {
        Button {
            select(modelID, profileID: profileID)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ModelPickerAggregator.shortName(modelID))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                    Text(modelID)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if appState.modelPreferences.isFavorite(modelID) {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(.yellow)
                }
                if modelID == selectedModel {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                appState.modelPreferences.toggleFavorite(modelID: modelID)
            } label: {
                Label(
                    appState.modelPreferences.isFavorite(modelID) ? "Unfavorite" : "Favorite",
                    systemImage: appState.modelPreferences.isFavorite(modelID) ? "star.slash" : "star.fill"
                )
            }
        }
    }

    private func select(_ modelID: String, profileID: UUID? = nil) {
        let resolved = ModelPickerAggregator.entry(
            for: modelID,
            profiles: appState.providerProfiles,
            catalogs: appState.modelCatalogState.catalogs,
            activeProfileID: profileID ?? appState.activeProviderProfileID
        )
        guard let resolved else { return }
        dismiss()
        onModelSelected(resolved.modelID, resolved.profileID)
    }
}
