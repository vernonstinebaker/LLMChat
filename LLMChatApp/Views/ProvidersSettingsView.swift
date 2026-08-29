import LLMChatKit
import SwiftUI

// MARK: - Providers Settings

/// Manage unlimited named provider profiles: add, edit, delete, enable, and
/// choose which one is active for new conversations.
struct ProvidersSettingsView: View {
    @Environment(AppState.self) private var appState

    @State private var editingProfile: ProviderProfile?
    @State private var isNewProfile = false

    var body: some View {
        NavigationStack {
            providersContent
        }
    }

    private var providersContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SettingsSectionLabel(title: "Configured")
                Spacer()
                Button {
                    isNewProfile = true
                    editingProfile = ProviderProfile(name: "", type: .openAICompatible)
                } label: {
                    Label("Add Provider", systemImage: "plus")
                }
                .accessibilityIdentifier("providers.add")
            }

            if appState.providerProfiles.isEmpty {
                ContentUnavailableView(
                    "No Providers",
                    systemImage: "cloud",
                    description: Text("Add a provider to start chatting.")
                )
            } else {
                ForEach(appState.providerProfiles) { profile in
                    ProviderProfileCard(
                        profile: profile,
                        isActive: profile.id == appState.activeProviderProfileID,
                        health: appState.modelCatalogState.health[profile.id]
                    )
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

// MARK: - Profile Card

private struct ProviderProfileCard: View {
    @Environment(AppState.self) private var appState
    let profile: ProviderProfile
    let isActive: Bool
    let health: Bool?

    @State private var editing = false
    @State private var confirmDelete = false
    @State private var showModels = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "cloud")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: DesignTokens.CornerRadius.button))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(profile.name)
                        .font(.subheadline.weight(.semibold))
                    if isActive {
                        Text("Active")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                    if !profile.isEnabled {
                        Text("Disabled")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                }

                Text(profile.resolvedBaseURL)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if let health {
                Circle()
                    .fill(health ? Color.green : Color.red)
                    .frame(width: 7, height: 7)
                    .help(health ? "Reachable" : "Unreachable")
            }

            if !isActive {
                Button("Use") {
                    appState.activeProviderProfileID = profile.id
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("providers.use.\(profile.name)")
            }

            Button {
                editing = true
            } label: {
                Image(systemName: "pencil.circle.fill")
                    .foregroundStyle(.tint)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("providers.edit.\(profile.name)")

            Button(role: .destructive) {
                confirmDelete = true
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(isActive)
            .accessibilityIdentifier("providers.delete.\(profile.name)")
        }
        .padding(12)
        .opacity(profile.isEnabled ? 1 : 0.6)
        .glassSurface()
        .contentShape(Rectangle())
        .onTapGesture {
            showModels = true
        }
        .sheet(isPresented: $showModels) {
            NavigationStack {
                ProviderModelsView(profile: profile)
            }
            .frame(minWidth: 520, minHeight: 480)
        }
        .confirmationDialog(
            "Delete \(profile.name)?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                appState.providerProfiles.removeAll { $0.id == profile.id }
            }
        }
        .sheet(isPresented: $editing) {
            ProviderProfileFormSheet(initial: profile, isNew: false) { result in
                if
                    let index = appState.providerProfiles.firstIndex(where: { $0.id == profile.id })
                {
                    var updated = profile
                    updated.name = result.name
                    updated.type = result.type
                    updated.baseURL = result.baseURL
                    updated.apiKey = result.apiKey
                    updated.isEnabled = result.isEnabled
                    appState.providerProfiles[index] = updated
                }
                Task { await appState.refreshCloudModelCatalogsAndAutoCorrect() }
            }
        }
    }
}

// MARK: - Profile Form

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
    @State private var revealKey = false
    @State private var loaded = false

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Provider") {
                    TextField("Name", text: $name)
                        .accessibilityIdentifier("provider.form.name")
                    Picker("Type", selection: $type) {
                        ForEach(ProviderProfile.ProviderProfileType.allCases) { candidate in
                            Text(candidate.displayName).tag(candidate)
                        }
                    }
                    Toggle("Enabled", isOn: $isEnabled)
                }

                Section {
                    TextField(
                        type == .openAICompatible ? "http://127.0.0.1:5801/v1" : type.defaultBaseURL,
                        text: $baseURL
                    )
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("provider.form.baseURL")
                } header: {
                    Text("Base URL")
                } footer: {
                    Text("Leave empty to use \(type.defaultBaseURL).")
                }

                Section("Authentication") {
                    Group {
                        if revealKey {
                            TextField("API key", text: $apiKey)
                        } else {
                            SecureField("API key", text: $apiKey)
                        }
                    }
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("provider.form.apiKey")

                    Button {
                        revealKey.toggle()
                    } label: {
                        Label(revealKey ? "Hide" : "Reveal", systemImage: revealKey ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle(isNew ? "Add Provider" : "Edit Provider")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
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
                        .disabled(!isValid)
                        .accessibilityIdentifier("provider.form.save")
                    }
                }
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
        .frame(minWidth: 420, minHeight: 320)
    }
}
