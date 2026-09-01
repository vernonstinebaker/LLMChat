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
        .appSheetPresentation()
    }

    private func binding(for placeholder: String) -> Binding<String> {
        Binding(
            get: { values[placeholder] ?? "" },
            set: { values[placeholder] = $0 }
        )
    }
}

// MARK: - Prompt Library Manager (Providers/MCP conventions)

/// Settings surface for creating, editing, and deleting prompt templates:
/// Add button opens a form sheet; cards support edit and delete.
struct PromptLibraryView: View {
    @Environment(AppState.self) private var appState

    @State private var editingTemplate: PromptTemplateRecord?
    @State private var isNewTemplate = false
    @State private var confirmDeleteID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsSubsection(label: "Configured") {
                VStack(alignment: .leading, spacing: 0) {
                    if appState.promptTemplateStore.templates.isEmpty {
                        SettingsEmptyState(
                            title: "No templates configured",
                            subtitle: "Add reusable prompt templates with {{placeholder}} fill-ins.",
                            systemImage: "text.book.closed"
                        )
                    } else {
                        ForEach(appState.promptTemplateStore.templates) { template in
                            PromptTemplateSettingsCard(
                                template: template,
                                onEdit: {
                                    editingTemplate = template
                                    isNewTemplate = false
                                },
                                onDelete: { confirmDeleteID = template.id }
                            )
                        }
                    }
                    HStack {
                        Button {
                            isNewTemplate = true
                            editingTemplate = PromptTemplateRecord(name: "", body: "")
                        } label: {
                            Label("Add Template", systemImage: "plus")
                        }
                        .buttonStyle(SettingsButtonStyle(isPrimary: true))
                        .accessibilityIdentifier("prompt.add")
                        Spacer()
                    }
                    .padding(.top, 10)
                }
            }
        }
        .sheet(item: $editingTemplate) { template in
            PromptTemplateFormSheet(
                initial: template,
                isNew: isNewTemplate
            ) { name, body in
                if isNewTemplate {
                    appState.promptTemplateStore.add(name: name, body: body)
                } else if let existing = appState.promptTemplateStore.templates.first(where: { $0.id == template.id }) {
                    appState.promptTemplateStore.update(existing, name: name, body: body)
                }
            }
        }
        .confirmationDialog(
            "Delete template?",
            isPresented: Binding(
                get: { confirmDeleteID != nil },
                set: {
                    if !$0 {
                        confirmDeleteID = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if
                    let id = confirmDeleteID,
                    let template = appState.promptTemplateStore.templates.first(where: { $0.id == id })
                {
                    appState.promptTemplateStore.delete(template)
                }
                confirmDeleteID = nil
            }
            Button("Cancel", role: .cancel) { confirmDeleteID = nil }
        }
    }
}

// MARK: - Template Card

private struct PromptTemplateSettingsCard: View {
    let template: PromptTemplateRecord
    let onEdit: () -> Void
    let onDelete: () -> Void

    private var placeholderSummary: String? {
        let placeholders = PromptTemplateEngine.parsePlaceholders(template.body)
        guard !placeholders.isEmpty else { return nil }
        return placeholders.map { "{{\($0)}}" }.joined(separator: " ")
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 13))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(template.name)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                if let placeholderSummary {
                    Text(placeholderSummary)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 8)

            Button {
                onEdit()
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Edit")

            Button {
                onDelete()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove")
        }
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Template Form Sheet (LLMServerPlus form conventions)

struct PromptTemplateFormSheet: View {
    let initial: PromptTemplateRecord
    let isNew: Bool
    let onSave: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var body_ = ""
    @State private var loaded = false

    private var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !body_.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    SettingsSheetContent {
                        VStack(alignment: .leading, spacing: 18) {
                            SettingsField(label: "Name") {
                                StyledSettingsTextField(text: $name, placeholder: "My Template")
                                    .accessibilityIdentifier("prompt.form.name")
                            }

                            SettingsField(
                                label: "Body",
                                hint: "Use {{placeholder}} slots for fill-ins."
                            ) {
                                TextField("", text: $body_, axis: .vertical)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13))
                                    .lineLimit(6 ... 12)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 11)
                                    .background {
                                        InputSurface(cornerRadius: 12)
                                    }
                                    .accessibilityIdentifier("prompt.form.body")
                            }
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
                        onSave(
                            name.trimmingCharacters(in: .whitespaces),
                            body_.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                    }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(SettingsButtonStyle(isPrimary: true))
                    .disabled(!isValid)
                    .accessibilityIdentifier("prompt.form.save")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
            }
            .navigationTitle(isNew ? "Add Template" : "Edit Template")
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .frame(minWidth: 480, minHeight: 380)
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    name = initial.name
                    body_ = initial.body
                }
        }
        .appSheetPresentation()
    }
}
