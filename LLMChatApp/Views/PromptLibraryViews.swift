import LLMChatKit
import SwiftUI

// MARK: - Template Fill Sheet

/// Collects values for a template's `{{placeholder}}` slots and hands the
/// filled prompt back.
struct TemplateFillSheet: View {
    let template: PromptTemplateRecord
    let onInsert: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var values: [String: String] = [:]

    private var placeholders: [String] {
        PromptTemplateEngine.parsePlaceholders(template.body)
    }

    var body: some View {
        NavigationStack {
            Form {
                ForEach(placeholders, id: \.self) { placeholder in
                    TextField(placeholder, text: binding(for: placeholder))
                        .accessibilityIdentifier("template.fill.\(placeholder)")
                }
            }
            .navigationTitle(template.name)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Insert") {
                            dismiss()
                            onInsert(PromptTemplateEngine.substitute(template.body, values: values))
                        }
                        .accessibilityIdentifier("template.insert")
                    }
                }
        }
        .frame(minWidth: 320, minHeight: 180)
    }

    private func binding(for placeholder: String) -> Binding<String> {
        Binding(
            get: { values[placeholder] ?? "" },
            set: { values[placeholder] = $0 }
        )
    }
}

// MARK: - Prompt Library Manager

/// Settings surface for creating, editing, and deleting prompt templates.
struct PromptLibraryView: View {
    @Environment(AppState.self) private var appState
    @State private var newName = ""
    @State private var newBody = ""
    @State private var editingTemplate: PromptTemplateRecord?
    @State private var editName = ""
    @State private var editBody = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                newTemplateSection
                savedTemplatesSection
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(item: $editingTemplate) { template in
            NavigationStack {
                Form {
                    TextField("Name", text: $editName)
                    TextField("Body", text: $editBody, axis: .vertical)
                        .lineLimit(4 ... 10)
                }
                .navigationTitle("Edit Template")
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { editingTemplate = nil }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                let name = editName.trimmingCharacters(in: .whitespaces)
                                let body = editBody.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !name.isEmpty, !body.isEmpty else { return }
                                appState.promptTemplateStore.update(template, name: name, body: body)
                                editingTemplate = nil
                            }
                        }
                    }
            }
            .frame(minWidth: 340, minHeight: 220)
        }
    }

    // MARK: - Sections

    private var newTemplateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSectionLabel(title: "New Template")
            VStack(alignment: .leading, spacing: 10) {
                TextField("Name", text: $newName)
                    .accessibilityIdentifier("prompt.newName")
                TextField("Prompt body — use {{placeholders}} for fill-ins", text: $newBody, axis: .vertical)
                    .lineLimit(3 ... 8)
                    .accessibilityIdentifier("prompt.newBody")
                Button("Add Template") {
                    let name = newName.trimmingCharacters(in: .whitespaces)
                    let body = newBody.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty, !body.isEmpty else { return }
                    appState.promptTemplateStore.add(name: name, body: body)
                    newName = ""
                    newBody = ""
                }
                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty
                    || newBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("prompt.add")
            }
            .padding(12)
            .glassSurface()
        }
        .padding(.bottom, 8)
    }

    private var savedTemplatesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSectionLabel(title: "Saved Templates")
            if appState.promptTemplateStore.templates.isEmpty {
                Text("No templates yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(appState.promptTemplateStore.templates) { template in
                        Button {
                            editName = template.name
                            editBody = template.body
                            editingTemplate = template
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(template.name)
                                    .font(.subheadline)
                                Text(PromptTemplateEngine.parsePlaceholders(template.body).map { "{{\($0)}}" }
                                    .joined(separator: " "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if template.id != appState.promptTemplateStore.templates.last?.id {
                            Divider().padding(.leading, 12)
                        }
                    }
                }
                .glassSurface()
            }
        }
        .padding(.bottom, 8)
    }
}

// MARK: - Safe Subscript

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
