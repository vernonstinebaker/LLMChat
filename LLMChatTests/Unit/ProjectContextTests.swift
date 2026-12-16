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

import LLMChatKit

// MARK: - Text File Inliner Fence Tests

final class TextFileInlinerFenceTests: XCTestCase {
    func testKnownExtensionsMapToFenceLanguages() {
        let expected: [String: String] = [
            "main.swift": "swift",
            "script.py": "python",
            "app.js": "javascript",
            "module.mjs": "javascript",
            "common.cjs": "javascript",
            "types.ts": "typescript",
            "view.tsx": "typescript",
            "lib.rb": "ruby",
            "main.go": "go",
            "lib.rs": "rust",
            "main.c": "c",
            "header.h": "c",
            "main.cpp": "cpp",
            "unit.cc": "cpp",
            "header.hpp": "cpp",
            "view.m": "objectivec",
            "view.mm": "objectivec",
            "Main.java": "java",
            "Main.kt": "kotlin",
            "build.kts": "kotlin",
            "run.sh": "bash",
            "env.zsh": "bash",
            "profile.bash": "bash",
            "data.json": "json",
            "config.yml": "yaml",
            "config.yaml": "yaml",
            "README.md": "markdown",
            "index.html": "html",
            "page.htm": "html",
            "style.css": "css",
            "schema.sql": "sql"
        ]

        for (filename, language) in expected {
            XCTAssertEqual(TextFileInliner.languageHint(for: filename), language, filename)
        }
    }

    func testUnknownAndMissingExtensionsReturnEmptyHint() {
        XCTAssertEqual(TextFileInliner.languageHint(for: "notes.txt"), "")
        XCTAssertEqual(TextFileInliner.languageHint(for: "data.bin"), "")
        XCTAssertEqual(TextFileInliner.languageHint(for: "noextension"), "")
        XCTAssertEqual(TextFileInliner.languageHint(for: ""), "")
    }

    func testLanguageHintIsCaseInsensitiveAndIgnoresDirectories() {
        XCTAssertEqual(TextFileInliner.languageHint(for: "Sources/MAIN.SWIFT"), "swift")
        XCTAssertEqual(TextFileInliner.languageHint(for: "docs/Notes.MD"), "markdown")
        XCTAssertEqual(TextFileInliner.languageHint(for: "archive.tar.gz"), "")
    }

    func testInlineUsesEmptyFenceForUnknownExtension() {
        let result = TextFileInliner.inline(filename: "notes.txt", content: "hello", into: "")
        XCTAssertEqual(result, "Attached `notes.txt`:\n\n```\nhello\n```")
    }

    func testInlineDoesNotTruncateContentAtExactLimit() {
        let content = String(repeating: "x", count: 10)
        let result = TextFileInliner.inline(
            filename: "notes.md",
            content: content,
            into: "",
            maxContentCharacters: 10
        )
        XCTAssertFalse(result.contains("… [truncated]"))
        XCTAssertTrue(result.contains(content))
    }

    func testInlineTruncatesContentAboveLimit() {
        let content = String(repeating: "x", count: 11)
        let result = TextFileInliner.inline(
            filename: "notes.md",
            content: content,
            into: "",
            maxContentCharacters: 10
        )
        XCTAssertTrue(result.contains("\(String(repeating: "x", count: 10))\n… [truncated]"))
    }
}
