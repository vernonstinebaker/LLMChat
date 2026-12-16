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
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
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

    func testReadFileRejectsFilesAboveTheResponseLimit() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let oversized = String(repeating: "x", count: WorkspaceToolExecutor.maximumReadableFileBytes + 1)
        try oversized.write(to: rootURL.appendingPathComponent("large.txt"), atomically: true, encoding: .utf8)

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "read_file", argumentsJSON: #"{"filePath":"large.txt"}"#)
        )

        XCTAssertEqual(result, #"{"error":"File exceeds the 1 MB workspace read limit"}"#)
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

    func testListFilesRespectsScopedPathAndMaxEntries() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try FileManager.default.createDirectory(
            at: rootURL.appendingPathComponent("Sources/Utils"),
            withIntermediateDirectories: true
        )
        try "print(42)".write(
            to: rootURL.appendingPathComponent("Sources/main.swift"),
            atomically: true,
            encoding: .utf8
        )
        try "# Readme".write(
            to: rootURL.appendingPathComponent("README.md"),
            atomically: true,
            encoding: .utf8
        )

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "list_files",
                argumentsJSON: #"{"path":"Sources","maxEntries":1}"#
            )
        )

        let lines = result.components(separatedBy: "\n")
        XCTAssertEqual(lines.count, 1)
        XCTAssertTrue(lines[0].hasPrefix("Sources/"))
        XCTAssertFalse(result.contains("README.md"))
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

    func testSearchFilesReturnsNoMatchesWhenQueryIsAbsent() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try "print(42)".write(
            to: rootURL.appendingPathComponent("main.swift"),
            atomically: true,
            encoding: .utf8
        )

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "search_files", argumentsJSON: #"{"query":"missing"}"#)
        )

        XCTAssertEqual(result, "No matches found.")
    }

    func testSearchFilesRespectsMaxResultsLimit() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        try "value\nvalue\nvalue".write(
            to: rootURL.appendingPathComponent("main.swift"),
            atomically: true,
            encoding: .utf8
        )

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "search_files",
                argumentsJSON: #"{"query":"value","maxResults":1}"#
            )
        )

        XCTAssertEqual(result.components(separatedBy: "\n").count, 1)
        XCTAssertEqual(result, "main.swift:1: value")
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

    func testWriteFileRejectsAbsolutePaths() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let absolutePath = rootURL.appendingPathComponent("Notes/todo.txt").path
        let argumentsJSON = try XCTUnwrap(String(
            data: JSONSerialization.data(withJSONObject: [
                "filePath": absolutePath,
                "content": "ship it"
            ]),
            encoding: .utf8
        ))
        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "write_file",
                argumentsJSON: argumentsJSON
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

    func testEditFileReplaceAllReplacesEveryOccurrence() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let fileURL = rootURL.appendingPathComponent("main.swift")
        try "print(41)\nprint(41)\nprint(41)".write(to: fileURL, atomically: true, encoding: .utf8)

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "edit_file",
                argumentsJSON: #"{"filePath":"main.swift","oldString":"41","newString":"42","replaceAll":true}"#
            )
        )

        XCTAssertEqual(result, "Replaced 3 occurrences in main.swift")
        let edited = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertEqual(edited, "print(42)\nprint(42)\nprint(42)")
    }

    func testReadFileReportsMissingFilePathArgument() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "read_file", argumentsJSON: "{}")
        )

        XCTAssertEqual(result, #"{"error":"Missing required argument: filePath"}"#)
    }

    func testSearchFilesReportsMissingQueryArgument() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "search_files", argumentsJSON: "{}")
        )

        XCTAssertEqual(result, #"{"error":"Missing required argument: query"}"#)
    }

    func testWriteFileReportsMissingContentArgument() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "write_file", argumentsJSON: #"{"filePath":"todo.txt"}"#)
        )

        XCTAssertEqual(result, #"{"error":"Missing required argument: content"}"#)
    }

    func testEditFileReportsMissingOldStringArgument() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "edit_file",
                argumentsJSON: #"{"filePath":"main.swift","newString":"42"}"#
            )
        )

        XCTAssertEqual(result, #"{"error":"Missing required argument: oldString"}"#)
    }

    func testReadFileRejectsSymlinkEscapingWorkspace() async throws {
        let rootURL = try makeWorkspace()
        let outsideURL = try makeWorkspace(prefix: "LLMChatWorkspaceOutside_")
        defer {
            try? FileManager.default.removeItem(at: rootURL)
            try? FileManager.default.removeItem(at: outsideURL)
        }

        let secretURL = outsideURL.appendingPathComponent("Secrets.txt")
        try "top secret".write(to: secretURL, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: rootURL.appendingPathComponent("linked-secret.txt"),
            withDestinationURL: secretURL
        )

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "read_file", argumentsJSON: #"{"filePath":"linked-secret.txt"}"#)
        )

        XCTAssertEqual(result, #"{"error":"Path is outside the attached project"}"#)
    }

    func testWriteFileRejectsSymlinkDirectoryEscapingWorkspace() async throws {
        let rootURL = try makeWorkspace()
        let outsideURL = try makeWorkspace(prefix: "LLMChatWorkspaceOutside_")
        defer {
            try? FileManager.default.removeItem(at: rootURL)
            try? FileManager.default.removeItem(at: outsideURL)
        }

        let linkedDirectory = rootURL.appendingPathComponent("linked-dir", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: linkedDirectory, withDestinationURL: outsideURL)

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(
                id: "call_1",
                name: "write_file",
                argumentsJSON: #"{"filePath":"linked-dir/escape.txt","content":"ship it"}"#
            )
        )

        XCTAssertEqual(result, #"{"error":"Path is outside the attached project"}"#)
        XCTAssertFalse(FileManager.default.fileExists(atPath: outsideURL.appendingPathComponent("escape.txt").path))
    }

    // MARK: - Tool Name Enumeration & Unknown Tools

    func testWorkspaceToolNameEnumeratesAllFiveTools() {
        XCTAssertEqual(
            WorkspaceToolName.allCases.map(\.rawValue),
            ["list_files", "read_file", "search_files", "write_file", "edit_file"]
        )
    }

    func testUnknownToolReturnsToolNotFoundError() async throws {
        let rootURL = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: rootURL) }

        let executor = WorkspaceToolExecutor(projectRootPath: rootURL.path)
        let result = try await executor.executeToolCall(
            ToolCall(id: "call_1", name: "definitely_not_a_tool", argumentsJSON: "{}")
        )

        XCTAssertEqual(result, #"{"error":"Tool not found: definitely_not_a_tool"}"#)
    }

    private func makeWorkspace(prefix: String = "LLMChatWorkspaceTests_") throws -> URL {
        let rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        return rootURL
    }
}

// MARK: - MCP Server Config Tests

final class MCPServerConfigTests: XCTestCase {
    func testTransportPropertyForHTTP() {
        let config = MCPServerConfig(transportType: .http, url: "https://example.com/mcp")
        XCTAssertEqual(config.transport, .http(url: "https://example.com/mcp"))
    }

    func testTransportPropertyForStdio() {
        let config = MCPServerConfig(
            transportType: .stdio,
            command: "/usr/bin/node",
            args: ["server.js", "--port", "8080"],
            environment: ["KEY": "VALUE"]
        )
        XCTAssertEqual(
            config.transport,
            .stdio(
                command: "/usr/bin/node",
                args: ["server.js", "--port", "8080"],
                environment: ["KEY": "VALUE"]
            )
        )
    }

    func testCodableRoundTripPreservesAllFields() throws {
        let config = MCPServerConfig(
            id: UUID(),
            label: "round-trip",
            transportType: .stdio,
            url: "",
            command: "/usr/bin/node",
            args: ["a", "b"],
            environment: ["K": "V"]
        )
        let data = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(MCPServerConfig.self, from: data)
        XCTAssertEqual(decoded, config)
    }

    func testDecodeWithoutTransportTypeDefaultsToHTTP() throws {
        let json = #"{"label":"legacy","url":"https://example.com"}"#
        let decoded = try JSONDecoder().decode(MCPServerConfig.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.transportType, .http)
        XCTAssertEqual(decoded.transport, .http(url: "https://example.com"))
    }

    func testMakeClientUsesHTTPTransport() {
        XCTAssertNotNil(MCPServerConfig(transportType: .http, url: "https://example.com/mcp").makeClient())
        XCTAssertNil(MCPServerConfig(transportType: .http, url: "").makeClient())
    }
}
