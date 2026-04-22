import LLMChatKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var serverURL: String = ""
    @State private var authToken: String = ""
    @State private var selectedModel: String = ""

    var body: some View {
        NavigationStack {
            Form {
                serverSection
                modelSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        applyAndDismiss()
                    }
                }
            }
            .onAppear {
                serverURL = appState.config.serverURL
                authToken = appState.config.authToken ?? ""
                selectedModel = ""
            }
        }
    }

    // MARK: - Sections

    private var serverSection: some View {
        Section("Server") {
            LabeledContent("URL") {
                TextField("http://127.0.0.1:5801", text: $serverURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.URL)
            }
            LabeledContent("Auth Token") {
                SecureField("Optional", text: $authToken)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private var modelSection: some View {
        Section("Models") {
            if appState.isLoadingModels {
                HStack {
                    ProgressView()
                    Text("Loading…")
                        .foregroundStyle(.secondary)
                }
            } else if appState.availableModels.isEmpty {
                Text(appState.modelsError ?? "No models available")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(appState.availableModels) { model in
                    Text(model.displayName)
                        .font(.footnote)
                }
            }

            Button("Refresh") {
                Task {
                    await appState.loadModels()
                }
            }
        }
    }

    // MARK: - Apply

    private func applyAndDismiss() {
        appState.config = ServerConnectionConfig(
            serverURL: serverURL,
            authToken: authToken.isEmpty ? nil : authToken
        )
        appState.rebuildProvider()
        dismiss()
    }
}
