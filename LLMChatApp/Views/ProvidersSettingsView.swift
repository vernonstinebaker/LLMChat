import LLMChatKit
import SwiftUI

// MARK: - Providers Settings (LLMServerPlus providersContent conventions)

/// Manage unlimited named provider profiles: add, edit, delete, enable,
/// drag-to-reorder, and drill into each provider's models.
struct ProvidersSettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var editingProfile: ProviderProfile?
    @State private var isNewProfile = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                SettingsSubsection(label: "Configured") {
                    VStack(alignment: .leading, spacing: 0) {
                        if appState.providerProfiles.isEmpty {
                            SettingsEmptyState(
                                title: "No providers configured",
                                subtitle: "Add an OpenAI-compatible, Anthropic, or Gemini provider.",
                                systemImage: "cloud.slash"
                            )
                        } else {
                            List {
                                ForEach(appState.providerProfiles) { profile in
                                    NavigationLink {
                                        ProviderModelsView(profile: profile)
                                    } label: {
                                        ProviderProfileCard(
                                            profile: profile,
                                            health: appState.modelCatalogState.health[profile.id]
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button {
                                            editingProfile = profile
                                            isNewProfile = false
                                        } label: {
                                            Label("Edit", systemImage: "pencil")
                                        }
                                        .tint(.blue)

                                        Button(role: .destructive) {
                                            appState.providerProfiles.removeAll { $0.id == profile.id }
                                            Task { await appState.refreshCloudModelCatalogsAndAutoCorrect() }
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                }
                                .onMove { fromOffsets, toOffset in
                                    appState.providerProfiles.move(fromOffsets: fromOffsets, toOffset: toOffset)
                                }
                            }
                            .listStyle(.plain)
                            .scrollContentBackground(.hidden)
                        }
                        HStack {
                            Button {
                                isNewProfile = true
                                editingProfile = ProviderProfile(name: "", type: .openAICompatible)
                            } label: {
                                Label("Add Provider", systemImage: "plus")
                            }
                            .buttonStyle(SettingsButtonStyle(isPrimary: true))
                            .accessibilityIdentifier("providers.add")
                            Spacer()
                        }
                        .padding(.top, 10)
                    }
                }
            }
            .sheet(item: $editingProfile) { profile in
                ProviderProfileFormSheet(
                    initial: profile,
                    isNew: isNewProfile
                ) { result in
                    apply(profile: profile, result: result)
                }
            }
        }
    }

    private func apply(profile: ProviderProfile, result: ProviderProfileFormSheet.Result) {
        var updated = profile
        updated.name = result.name
        updated.type = result.type
        updated.baseURL = result.baseURL
        updated.apiKey = result.apiKey
        updated.isEnabled = result.isEnabled
        if isNewProfile {
            appState.providerProfiles.append(updated)
        } else if
            let index = appState.providerProfiles.firstIndex(where: { $0.id == updated.id })
        {
            appState.providerProfiles[index] = updated
        }
        if appState.activeProviderProfileID == nil {
            appState.activeProviderProfileID = updated.id
        }
        Task { await appState.refreshCloudModelCatalogsAndAutoCorrect() }
    }
}

// MARK: - Profile Card (LLMServerPlus ProviderCard conventions)

private struct ProviderProfileCard: View {
    @Environment(AppState.self) private var appState
    let profile: ProviderProfile
    let health: Bool?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "line.horizontal.3")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
                .frame(width: 20, alignment: .center)
            Image(systemName: "cloud.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20, alignment: .center)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(profile.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    TagBadge(text: profile.type.displayName)
                    if !profile.isEnabled {
                        TagBadge(text: "disabled")
                    }
                    if let health {
                        ServiceDot(state: health ? .healthy : .unhealthy)
                    }
                }
                if !profile.resolvedBaseURL.isEmpty {
                    Text(profile.resolvedBaseURL)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 9)
        .opacity(profile.isEnabled ? 1.0 : 0.65)
    }
}

// MARK: - Provider Form (LLMServerPlus ProviderFormSheet conventions)

struct ProviderProfileFormSheet: View {
    struct Result {
        let name: String
        let type: ProviderProfile.ProviderProfileType
        let baseURL: String
        let apiKey: String
        let isEnabled: Bool
    }

    let initial: ProviderProfile
    let isNew: Bool
    let onSave: (Result) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var type: ProviderProfile.ProviderProfileType = .openAICompatible
    @State private var baseURL = ""
    @State private var apiKey = ""
    @State private var isEnabled = true
    @State private var loaded = false

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        SettingsField(label: "Name") {
                            StyledSettingsTextField(text: $name, placeholder: "My Provider")
                                .accessibilityIdentifier("provider.form.name")
                        }

                        SettingsField(label: "Type") {
                            Picker("", selection: $type) {
                                ForEach(ProviderProfile.ProviderProfileType.allCases) { candidate in
                                    Text(candidate.displayName).tag(candidate)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }

                        Toggle("Enabled", isOn: $isEnabled)
                            .font(.system(size: 13))

                        SettingsField(
                            label: "Base URL",
                            hint: "Leave empty to use \(type.defaultBaseURL)."
                        ) {
                            StyledSettingsTextField(
                                text: $baseURL,
                                placeholder: type == .openAICompatible
                                    ? "http://127.0.0.1:5801/v1"
                                    : type.defaultBaseURL
                            )
                            .accessibilityIdentifier("provider.form.baseURL")
                        }

                        SettingsField(label: "Authentication") {
                            StyledSecureSettingsTextField(text: $apiKey, placeholder: "API key")
                                .accessibilityIdentifier("provider.form.apiKey")
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Divider()
                HStack {
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Save") {
                        dismiss()
                        onSave(Result(
                            name: name.trimmingCharacters(in: .whitespaces),
                            type: type,
                            baseURL: baseURL.trimmingCharacters(in: .whitespaces),
                            apiKey: apiKey,
                            isEnabled: isEnabled
                        ))
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(SettingsButtonStyle(isPrimary: true))
                    .disabled(!isValid)
                    .accessibilityIdentifier("provider.form.save")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
            .navigationTitle(isNew ? "Add Provider" : "Edit Provider")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .frame(minWidth: 480, minHeight: 420)
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    name = initial.name
                    type = initial.type
                    baseURL = initial.baseURL ?? ""
                    apiKey = initial.apiKey
                    isEnabled = initial.isEnabled
                }
        }
    }
}
