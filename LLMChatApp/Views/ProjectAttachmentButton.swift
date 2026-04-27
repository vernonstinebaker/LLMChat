import Foundation

#if os(macOS)
    import SwiftUI
    import UniformTypeIdentifiers
#endif

enum ProjectAttachmentSelection {
    static func folderName(for attachedPath: String?) -> String {
        guard let attachedPath else { return "Attach Folder" }
        return URL(fileURLWithPath: attachedPath).lastPathComponent
    }

    static func selectedPath(from result: Result<[URL], Error>) -> String? {
        guard case let .success(urls) = result, let url = urls.first else { return nil }
        return url.path
    }
}

#if os(macOS)
    struct ProjectAttachmentButton: View {
        @Environment(AppState.self) private var appState
        @State private var isPickingProject = false

        private var attachedPath: String? {
            appState.currentConversationProjectRootPath
        }

        private var folderName: String {
            ProjectAttachmentSelection.folderName(for: attachedPath)
        }

        var body: some View {
            HStack(spacing: 8) {
                Button {
                    isPickingProject = true
                } label: {
                    Label(folderName, systemImage: attachedPath == nil ? "folder.badge.plus" : "folder")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            attachedPath == nil
                                ? Color.secondary.opacity(0.08)
                                : Color.accentColor.opacity(0.14),
                            in: Capsule()
                        )
                        .foregroundStyle(attachedPath == nil ? .secondary : Color.accentColor)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .help(attachedPath ?? "Attach a project folder to this conversation")
                .accessibilityIdentifier("chat.projectAttachmentButton")
                .fileImporter(
                    isPresented: $isPickingProject,
                    allowedContentTypes: [.folder],
                    allowsMultipleSelection: false,
                    onCompletion: handleProjectSelection
                )

                if attachedPath != nil {
                    Button {
                        appState.updateProjectRootPath(nil)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear attached project")
                    .accessibilityIdentifier("chat.projectAttachmentClearButton")
                }
            }
        }

        private func handleProjectSelection(_ result: Result<[URL], Error>) {
            guard let selectedPath = ProjectAttachmentSelection.selectedPath(from: result) else { return }
            appState.updateProjectRootPath(selectedPath)
        }
    }
#endif
