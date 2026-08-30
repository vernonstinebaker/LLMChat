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
        providersContent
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
                .frame(maxWidth: .infinity, minHeight: 320)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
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
                        .reorderable()
                    }
                    .reorderContainer(for: ProviderProfile.self) { difference in
                        applyReorder(difference)
                    }
                }
                .swipeActionsContainer()
                .scrollContentBackground(.hidden)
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

    private func applyReorder(_ difference: ReorderDifference<UUID, ReorderableSingleCollectionIdentifier>) {
        var reordered = appState.providerProfiles
        let moving = Set(difference.sources)
        var dragged: [ProviderProfile] = []
        reordered.removeAll { profile in
            guard moving.contains(profile.id) else { return false }
            dragged.append(profile)
            return true
        }
        switch difference.destination.position {
        case let .before(id):
            let index = reordered.firstIndex { $0.id == id } ?? reordered.endIndex
            reordered.insert(contentsOf: dragged, at: index)
        case .end:
            reordered.append(contentsOf: dragged)
        }
        appState.providerProfiles = reordered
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
    let profile: ProviderProfile
    let health: Bool?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "line.3.horizontal")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Image(systemName: "cloud")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: .rect(cornerRadius: DesignTokens.CornerRadius.button))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(profile.name)
                        .font(.subheadline.weight(.semibold))
                    Text(profile.type.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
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

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .opacity(profile.isEnabled ? 1 : 0.6)
        .glassSurface()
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
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        providerSection
                        authSection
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
                    .buttonStyle(.borderedProminent)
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

    // MARK: - Sections

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionLabel(title: "Provider")

            field("Name") {
                TextField("My Provider", text: $name)
                    .textFieldStyle(.plain)
                    .accessibilityIdentifier("provider.form.name")
            }

            field("Type") {
                Picker("", selection: $type) {
                    ForEach(ProviderProfile.ProviderProfileType.allCases) { candidate in
                        Text(candidate.displayName).tag(candidate)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }

            field("Base URL") {
                TextField(
                    type == .openAICompatible ? "http://127.0.0.1:5801/v1" : type.defaultBaseURL,
                    text: $baseURL
                )
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .accessibilityIdentifier("provider.form.baseURL")
            }

            Toggle("Enabled", isOn: $isEnabled)
                .font(.subheadline)
        }
    }

    private var authSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionLabel(title: "Authentication")

            field("API key") {
                Group {
                    if revealKey {
                        TextField("API key", text: $apiKey)
                    } else {
                        SecureField("API key", text: $apiKey)
                    }
                }
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .accessibilityIdentifier("provider.form.apiKey")
            }
        }
    }

    private func field(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            content()
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.secondary.opacity(0.08), in: .rect(cornerRadius: DesignTokens.CornerRadius.button))
        }
    }
}
