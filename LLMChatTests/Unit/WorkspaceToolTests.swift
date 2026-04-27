@testable import LLMChat
import LLMChatKit
import XCTest

final class WorkspaceToolTests: XCTestCase {
    func testCatalogListsReadOnlyWorkspaceTools() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let catalog = WorkspaceToolCatalog(projectRootPath: rootURL.path)
        let tools = try await catalog.listTools()

        XCTAssertEqual(tools.map(\.name), ["list_files", "read_file", "search_files"])
    }

    func testCatalogListsMutatingWorkspaceTools() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let catalog = WorkspaceMutatingToolCatalog(projectRootPath: rootURL.path)
        let tools = try await catalog.listTools()

        XCTAssertEqual(tools.map(\.name), ["write_file", "edit_file"])
    }

    func testReadFileReturnsContentsWithinWorkspace() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let fileURL = rootURL.appendingPathComponent("Sources/main.swift")
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "print(42)".write(to: fileURL, atomically: true, encoding: .utf8)

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "read_file", argumentsJSON: #"{"filePath":"Sources/main.swift"}"#)
        )

        XCTAssertEqual(result, "print(42)")
    }

    func testReadFileRejectsPathsOutsideWorkspace() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "read_file", argumentsJSON: #"{"filePath":"../Secrets.txt"}"#)
        )

        XCTAssertEqual(result, #"{"error":"Path is outside the attached project"}"#)
    }

    func testListFilesReturnsRelativeWorkspaceEntries() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try FileManager.default.createDirectory(
            at: rootURL.appendingPathComponent("Sources"),
            withIntermediateDirectories: true
        )
        try "print(42)".write(
            to: rootURL.appendingPathComponent("Sources/main.swift"),
            atomically: true,
            encoding: .utf8
        )

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "list_files", argumentsJSON: "{}")
        )

        XCTAssertTrue(result.contains("Sources/"))
        XCTAssertTrue(result.contains("Sources/main.swift"))
        XCTAssertFalse(result.contains(rootURL.path))
    }

    func testSearchFilesReturnsMatchingRelativeLines() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try FileManager.default.createDirectory(
            at: rootURL.appendingPathComponent("Sources"),
            withIntermediateDirectories: true
        )
        try "let value = 42\nprint(value)".write(
            to: rootURL.appendingPathComponent("Sources/main.swift"),
            atomically: true,
            encoding: .utf8
        )

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "search_files", argumentsJSON: #"{"query":"value"}"#)
        )

        XCTAssertTrue(result.contains("Sources/main.swift:1: let value = 42"))
        XCTAssertTrue(result.contains("Sources/main.swift:2: print(value)"))
    }

    func testWriteFileCreatesFileWithinWorkspace() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "write_file",
                argumentsJSON: #"{"filePath":"Notes/todo.txt","content":"ship it"}"#
            )
        )

        XCTAssertEqual(result, "Wrote 7 bytes to Notes/todo.txt")
        let written = try String(
            contentsOf: rootURL.appendingPathComponent("Notes/todo.txt"),
            encoding: .utf8
        )
        XCTAssertEqual(written, "ship it")
    }

    func testWriteFileRejectsPathsOutsideWorkspace() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "write_file",
                argumentsJSON: #"{"filePath":"../todo.txt","content":"ship it"}"#
            )
        )

        XCTAssertEqual(result, #"{"error":"Path is outside the attached project"}"#)
    }

    func testEditFileReplacesMatchingContent() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let fileURL = rootURL.appendingPathComponent("main.swift")
        try "print(41)".write(to: fileURL, atomically: true, encoding: .utf8)

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "edit_file",
                argumentsJSON: #"{"filePath":"main.swift","oldString":"41","newString":"42"}"#
            )
        )

        XCTAssertEqual(result, "Replaced 1 occurrence in main.swift")
        let edited = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertEqual(edited, "print(42)")
    }

    func testEditFileRejectsMissingTargetString() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let fileURL = rootURL.appendingPathComponent("main.swift")
        try "print(41)".write(to: fileURL, atomically: true, encoding: .utf8)

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "edit_file",
                argumentsJSON: #"{"filePath":"main.swift","oldString":"43","newString":"42"}"#
            )
        )

        XCTAssertEqual(result, #"{"error":"Target text not found in file"}"#)
    }

    private func makeWorkspace() throws -> URL {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("LLMChatWorkspaceTests_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        return rootURL
    }
}
