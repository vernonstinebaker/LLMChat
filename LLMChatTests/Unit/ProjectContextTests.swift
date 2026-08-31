@testable import LLMChat
import XCTest

final class ProjectContextTests: XCTestCase {
    func testBuildSystemPromptWithoutAttachedProjectReturnsBasePrompt() {
        let prompt = ProjectContext.buildSystemPrompt(
            base: "You are a helpful assistant.",
            projectRootPath: nil
        )

        XCTAssertEqual(prompt, "You are a helpful assistant.")
    }

    func testListFilesProducesBoundedDeterministicSummary() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LLMChatProjectContext_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try "print(1)".write(to: root.appendingPathComponent("b.swift"), atomically: true, encoding: .utf8)
        try "# Readme".write(to: root.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Sources"),
            withIntermediateDirectories: true
        )
        try "struct App {}".write(
            to: root.appendingPathComponent("Sources/App.swift"),
            atomically: true,
            encoding: .utf8
        )

        let summary = ProjectContext.listFiles(at: root.path, maxFiles: 2)
        let lines = summary.components(separatedBy: "\n")

        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines, lines.sorted())
        XCTAssertTrue(summary.contains("README.md") || summary.contains("Sources/App.swift") || summary
            .contains("b.swift"))
    }

    func testProjectAttachmentSelectionFolderNameUsesPromptWithoutAttachedPath() {
        XCTAssertEqual(ProjectAttachmentSelection.folderName(for: nil), "Attach Folder")
    }

    func testProjectAttachmentSelectionFolderNameUsesAttachedFolderName() {
        XCTAssertEqual(ProjectAttachmentSelection.folderName(for: "/tmp/Workspace/MyProject"), "MyProject")
    }

    func testProjectAttachmentSelectionSelectedPathUsesFirstPickedFolder() {
        let urls = [
            URL(fileURLWithPath: "/tmp/Workspace/FirstProject", isDirectory: true),
            URL(fileURLWithPath: "/tmp/Workspace/SecondProject", isDirectory: true)
        ]

        XCTAssertEqual(
            ProjectAttachmentSelection.selectedPath(from: .success(urls)),
            "/tmp/Workspace/FirstProject"
        )
    }

    func testProjectAttachmentSelectionSelectedPathReturnsNilForEmptyOrFailedSelection() {
        struct SelectionError: Error {}

        XCTAssertNil(ProjectAttachmentSelection.selectedPath(from: .success([])))
        XCTAssertNil(ProjectAttachmentSelection.selectedPath(from: .failure(SelectionError())))
    }
}
