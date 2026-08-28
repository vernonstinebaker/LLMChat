import SwiftUI
import UniformTypeIdentifiers

// MARK: - Export Documents

/// FileDocument wrapper for exporting conversation Markdown.
struct MarkdownExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.plainText]
    static let writableContentTypes: [UTType] = [.plainText]

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = String(data: configuration.file.regularFileContents ?? Data(), encoding: .utf8) ?? ""
    }

    func fileWrapper(configuration: FileDocumentWriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

/// FileDocument wrapper for exporting conversation JSON archives.
struct ArchiveExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    static let writableContentTypes: [UTType] = [.json]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: FileDocumentWriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Export / Import Menu

/// Context-menu entries for exporting one conversation and, optionally, the
/// archive-import entry. Attach `conversationTransferFileTargets` to the
/// containing view to present the exporter/importer.
struct ConversationTransferMenu: View {
    let conversation: ConversationRecord
    @Binding var exportTarget: ConversationRecord?
    @Binding var exportKind: ConversationTransferKind

    var body: some View {
        Button {
            exportKind = .markdown
            exportTarget = conversation
        } label: {
            Label("Export as Markdown…", systemImage: "doc.text")
        }
        Button {
            exportKind = .archive
            exportTarget = conversation
        } label: {
            Label("Export as Archive…", systemImage: "archivebox")
        }
    }
}

enum ConversationTransferKind: String, Identifiable {
    case markdown
    case archive

    var id: String {
        rawValue
    }
}
