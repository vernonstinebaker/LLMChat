import Foundation
import LLMChatKit

struct CompositeToolCatalog: ToolCatalog {
    let catalogs: [any ToolCatalog]

    func listTools() async throws -> [ToolDefinition] {
        var tools: [ToolDefinition] = []
        var names = Set<String>()

        for catalog in catalogs {
            for tool in try await catalog.listTools() where names.insert(tool.name).inserted {
                tools.append(tool)
            }
        }

        return tools
    }
}

struct CompositeToolExecutor: ToolExecutor {
    struct Route {
        let toolNames: Set<String>?
        let executor: any ToolExecutor

        init(toolNames: [String]? = nil, executor: any ToolExecutor) {
            self.toolNames = toolNames.map(Set.init)
            self.executor = executor
        }

        func handles(_ toolName: String) -> Bool {
            toolNames?.contains(toolName) ?? true
        }
    }

    let routes: [Route]

    func executeToolCall(_ toolCall: ToolCall) async throws -> String {
        for route in routes where route.handles(toolCall.name) {
            let result = try await route.executor.executeToolCall(toolCall)
            if route.toolNames != nil || !isToolNotFoundError(result, toolName: toolCall.name) {
                return result
            }
        }

        return #"{"error":"Tool not found: \#(toolCall.name)"}"#
    }

    private func isToolNotFoundError(_ result: String, toolName: String) -> Bool {
        result == #"{"error":"Tool not found: \#(toolName)"}"#
    }
}

enum WorkspaceToolName: String, CaseIterable {
    case list_files
    case read_file
    case search_files
    case write_file
    case edit_file
}

struct WorkspaceToolCatalog: ToolCatalog {
    let projectRootPath: String

    static let definitions: [ToolDefinition] = [
        ToolDefinition(
            name: "list_files",
            description: "List files and directories inside the attached project.",
            inputSchema: toolInputSchema([
                "path": ("string", "Optional relative path inside the attached project"),
                "maxEntries": ("integer", "Maximum number of entries to return")
            ])
        ),
        ToolDefinition(
            name: "read_file",
            description: "Read a text file inside the attached project.",
            inputSchema: toolInputSchema([
                "filePath": ("string", "Relative path to the file inside the attached project")
            ], required: ["filePath"])
        ),
        ToolDefinition(
            name: "search_files",
            description: "Search text files inside the attached project.",
            inputSchema: toolInputSchema([
                "query": ("string", "Case-insensitive text to search for"),
                "path": ("string", "Optional relative path inside the attached project"),
                "maxResults": ("integer", "Maximum number of matching lines to return")
            ], required: ["query"])
        )
    ]

    static let toolNames = definitions.map(\.name)

    func listTools() async throws -> [ToolDefinition] {
        _ = projectRootPath
        return Self.definitions
    }
}

struct WorkspaceMutatingToolCatalog: ToolCatalog {
    let projectRootPath: String

    static let definitions: [ToolDefinition] = [
        ToolDefinition(
            name: "write_file",
            description: "Write a text file inside the attached project.",
            inputSchema: toolInputSchema([
                "filePath": ("string", "Relative path to the file inside the attached project"),
                "content": ("string", "Text content to write")
            ], required: ["filePath", "content"])
        ),
        ToolDefinition(
            name: "edit_file",
            description: "Replace exact text in a file inside the attached project.",
            inputSchema: toolInputSchema([
                "filePath": ("string", "Relative path to the file inside the attached project"),
                "oldString": ("string", "Exact text to find"),
                "newString": ("string", "Replacement text"),
                "replaceAll": ("boolean", "Replace all matches instead of just the first")
            ], required: ["filePath", "oldString", "newString"])
        )
    ]

    static let toolNames = definitions.map(\.name)

    func listTools() async throws -> [ToolDefinition] {
        _ = projectRootPath
        return Self.definitions
    }
}

struct WorkspaceToolExecutor: ToolExecutor {
    static let maximumReadableFileBytes = 1_000_000
    private static let maximumSearchableFileBytes = 500_000

    let projectRootPath: String

    func executeToolCall(_ toolCall: ToolCall) async throws -> String {
        let arguments = parseArguments(toolCall.argumentsJSON)

        switch WorkspaceToolName(rawValue: toolCall.name) {
        case .list_files: return listFiles(arguments: arguments)
        case .read_file: return readFile(arguments: arguments)
        case .search_files: return searchFiles(arguments: arguments)
        case .write_file: return writeFile(arguments: arguments)
        case .edit_file: return editFile(arguments: arguments)
        case nil: return #"{"error":"Tool not found: \#(toolCall.name)"}"#
        }
    }
}

private extension WorkspaceToolExecutor {
    func listFiles(arguments: [String: Any]) -> String {
        runScoped(onError: "Unable to list files") {
            let rootURL = try scopedURL(for: arguments["path"] as? String)
            guard let enumerator = fileEnumerator(at: rootURL) else { return "No files found." }

            let maxEntries = max(1, arguments["maxEntries"] as? Int ?? 200)
            var entries: [String] = []
            for case let url as URL in enumerator {
                guard entries.count < maxEntries else { break }
                guard let isDirectory = try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory else {
                    continue
                }
                let path = relativePath(to: url)
                if path.isEmpty { continue }
                entries.append(isDirectory == true ? "\(path)/" : path)
            }

            let output = entries.sorted().joined(separator: "\n")
            return output.isEmpty ? "No files found." : output
        }
    }

    func readFile(arguments: [String: Any]) -> String {
        guard let filePath = arguments["filePath"] as? String, !filePath.isEmpty else {
            return missingArgument("filePath")
        }
        return runScoped(onError: "Unable to read file") {
            let fileURL = try scopedURL(for: filePath)
            guard fileSize(at: fileURL) <= Self.maximumReadableFileBytes else {
                return #"{"error":"File exceeds the 1 MB workspace read limit"}"#
            }
            return try String(contentsOf: fileURL, encoding: .utf8)
        }
    }

    func searchFiles(arguments: [String: Any]) -> String {
        guard let query = arguments["query"] as? String, !query.isEmpty else {
            return missingArgument("query")
        }
        return runScoped(onError: "Unable to search files") {
            let rootURL = try scopedURL(for: arguments["path"] as? String)
            guard let enumerator = fileEnumerator(at: rootURL) else { return "No matches found." }

            let maxResults = max(1, arguments["maxResults"] as? Int ?? 20)
            let normalizedQuery = query.lowercased()
            var matches: [String] = []
            for case let url as URL in enumerator {
                guard matches.count < maxResults else { break }
                guard
                    let isDirectory = try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory,
                    isDirectory != true,
                    fileSize(at: url) <= Self.maximumSearchableFileBytes,
                    let content = try? String(contentsOf: url, encoding: .utf8) else
                {
                    continue
                }
                for (lineNumber, line) in content.components(separatedBy: .newlines).enumerated() {
                    guard line.lowercased().contains(normalizedQuery) else { continue }
                    matches.append("\(relativePath(to: url)):\(lineNumber + 1): \(line)")
                    if matches.count >= maxResults { break }
                }
            }
            return matches.isEmpty ? "No matches found." : matches.joined(separator: "\n")
        }
    }

    func writeFile(arguments: [String: Any]) -> String {
        guard let filePath = arguments["filePath"] as? String, !filePath.isEmpty else {
            return missingArgument("filePath")
        }
        guard let content = arguments["content"] as? String else {
            return missingArgument("content")
        }
        return runScoped(onError: "Unable to write file") {
            let fileURL = try scopedURL(for: filePath)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            return "Wrote \(content.lengthOfBytes(using: .utf8)) bytes to \(relativePath(to: fileURL))"
        }
    }

    func editFile(arguments: [String: Any]) -> String {
        guard let filePath = arguments["filePath"] as? String, !filePath.isEmpty else {
            return missingArgument("filePath")
        }
        guard let oldString = arguments["oldString"] as? String else {
            return missingArgument("oldString")
        }
        guard let newString = arguments["newString"] as? String else {
            return missingArgument("newString")
        }
        return runScoped(onError: "Unable to edit file") {
            let fileURL = try scopedURL(for: filePath)
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            let replaceAll = arguments["replaceAll"] as? Bool ?? false
            guard let (updated, count) = replaceTarget(oldString, in: content, with: newString, all: replaceAll) else {
                return #"{"error":"Target text not found in file"}"#
            }
            try updated.write(to: fileURL, atomically: true, encoding: .utf8)
            let path = relativePath(to: fileURL)
            return count == 1 ? "Replaced 1 occurrence in \(path)" : "Replaced \(count) occurrences in \(path)"
        }
    }

    var projectRootURL: URL {
        URL(fileURLWithPath: projectRootPath, isDirectory: true)
            .standardizedFileURL
            .resolvingSymlinksInPath()
    }

    var rootPathPrefix: String {
        let path = projectRootURL.path
        return path.hasSuffix("/") ? path : path + "/"
    }

    var outsideProjectError: String {
        #"{"error":"Path is outside the attached project"}"#
    }

    func scopedURL(for rawPath: String?) throws -> URL {
        guard let rawPath, !rawPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return projectRootURL
        }
        let trimmedPath = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !NSString(string: trimmedPath).isAbsolutePath else {
            throw WorkspaceToolError.outsideProject
        }

        let candidateURL = projectRootURL.appendingPathComponent(trimmedPath).standardizedFileURL
        try validateInsideRoot(candidateURL.path)

        let relativeScopedPath = candidateURL.path == projectRootURL.path
            ? ""
            : String(candidateURL.path.dropFirst(rootPathPrefix.count))
        var resolvedURL = projectRootURL
        for component in relativeScopedPath.split(separator: "/") {
            resolvedURL = resolvedURL
                .appendingPathComponent(String(component))
                .resolvingSymlinksInPath()
            try validateInsideRoot(resolvedURL.path)
        }
        return resolvedURL
    }

    func validateInsideRoot(_ path: String) throws {
        guard path == projectRootURL.path || path.hasPrefix(rootPathPrefix) else {
            throw WorkspaceToolError.outsideProject
        }
    }

    func relativePath(to url: URL) -> String {
        let resolvedURL = url.standardizedFileURL.resolvingSymlinksInPath()
        guard resolvedURL.path.hasPrefix(rootPathPrefix) else { return url.lastPathComponent }
        return String(resolvedURL.path.dropFirst(rootPathPrefix.count))
    }

    func parseArguments(_ json: String) -> [String: Any] {
        guard let data = json.data(using: .utf8) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    func fileSize(at url: URL) -> Int {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize ?? 0
    }

    func missingArgument(_ key: String) -> String {
        #"{"error":"Missing required argument: \#(key)"}"#
    }

    func runScoped(onError message: String, _ operation: () throws -> String) -> String {
        do {
            return try operation()
        } catch WorkspaceToolError.outsideProject {
            return outsideProjectError
        } catch {
            return #"{"error":"\#(message)"}"#
        }
    }

    func fileEnumerator(at rootURL: URL) -> FileManager.DirectoryEnumerator? {
        FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
    }

    func replaceTarget(_ oldString: String, in content: String, with newString: String, all: Bool) -> (String, Int)? {
        if all {
            let count = content.components(separatedBy: oldString).count - 1
            guard count > 0 else { return nil }
            return (content.replacingOccurrences(of: oldString, with: newString), count)
        }
        guard let range = content.range(of: oldString) else { return nil }
        return (content.replacingCharacters(in: range, with: newString), 1)
    }
}

private typealias SchemaProperty = (type: String, description: String)

private func toolInputSchema(
    _ properties: [String: SchemaProperty],
    required: [String] = []
) -> [String: JSONValue] {
    var propertySchemas: [String: JSONValue] = [:]
    for (name, property) in properties {
        propertySchemas[name] = [
            "type": .string(property.type),
            "description": .string(property.description)
        ]
    }
    var schema: [String: JSONValue] = [
        "type": .string("object"),
        "properties": .object(propertySchemas)
    ]
    if !required.isEmpty {
        schema["required"] = .array(required.map { .string($0) })
    }
    return schema
}

private enum WorkspaceToolError: Error {
    case outsideProject
}
