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

struct WorkspaceToolCatalog: ToolCatalog {
    let projectRootPath: String

    static let definitions: [ToolDefinition] = [
        ToolDefinition(
            name: "list_files",
            description: "List files and directories inside the attached project.",
            inputSchema: [
                "type": "object",
                "properties": [
                    "path": [
                        "type": "string",
                        "description": "Optional relative path inside the attached project"
                    ],
                    "maxEntries": [
                        "type": "integer",
                        "description": "Maximum number of entries to return"
                    ]
                ]
            ]
        ),
        ToolDefinition(
            name: "read_file",
            description: "Read a text file inside the attached project.",
            inputSchema: [
                "type": "object",
                "properties": [
                    "filePath": [
                        "type": "string",
                        "description": "Relative path to the file inside the attached project"
                    ]
                ],
                "required": ["filePath"]
            ]
        ),
        ToolDefinition(
            name: "search_files",
            description: "Search text files inside the attached project.",
            inputSchema: [
                "type": "object",
                "properties": [
                    "query": [
                        "type": "string",
                        "description": "Case-insensitive text to search for"
                    ],
                    "path": [
                        "type": "string",
                        "description": "Optional relative path inside the attached project"
                    ],
                    "maxResults": [
                        "type": "integer",
                        "description": "Maximum number of matching lines to return"
                    ]
                ],
                "required": ["query"]
            ]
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
            inputSchema: [
                "type": "object",
                "properties": [
                    "filePath": [
                        "type": "string",
                        "description": "Relative path to the file inside the attached project"
                    ],
                    "content": [
                        "type": "string",
                        "description": "Text content to write"
                    ]
                ],
                "required": ["filePath", "content"]
            ]
        ),
        ToolDefinition(
            name: "edit_file",
            description: "Replace exact text in a file inside the attached project.",
            inputSchema: [
                "type": "object",
                "properties": [
                    "filePath": [
                        "type": "string",
                        "description": "Relative path to the file inside the attached project"
                    ],
                    "oldString": [
                        "type": "string",
                        "description": "Exact text to find"
                    ],
                    "newString": [
                        "type": "string",
                        "description": "Replacement text"
                    ],
                    "replaceAll": [
                        "type": "boolean",
                        "description": "Replace all matches instead of just the first"
                    ]
                ],
                "required": ["filePath", "oldString", "newString"]
            ]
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

        switch toolCall.name {
        case "list_files":
            return listFiles(arguments: arguments)
        case "read_file":
            return readFile(arguments: arguments)
        case "search_files":
            return searchFiles(arguments: arguments)
        case "write_file":
            return writeFile(arguments: arguments)
        case "edit_file":
            return editFile(arguments: arguments)
        default:
            return #"{"error":"Tool not found: \#(toolCall.name)"}"#
        }
    }

    private func listFiles(arguments: [String: Any]) -> String {
        do {
            let rootURL = try scopedURL(for: arguments["path"] as? String)
            let fileManager = FileManager.default
            guard
                let enumerator = fileManager.enumerator(
                    at: rootURL,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) else
            {
                return "No files found."
            }

            let maxEntries = max(1, arguments["maxEntries"] as? Int ?? 200)
            var entries: [String] = []

            for case let url as URL in enumerator {
                guard entries.count < maxEntries else { break }
                guard let isDirectory = try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory else {
                    continue
                }

                let relativePath = relativePath(from: projectRootURL, to: url)
                if relativePath.isEmpty {
                    continue
                }
                entries.append(isDirectory == true ? "\(relativePath)/" : relativePath)
            }

            let output = entries.sorted().joined(separator: "\n")
            return output.isEmpty ? "No files found." : output
        } catch WorkspaceToolError.outsideProject {
            return outsideProjectError
        } catch {
            return #"{"error":"Unable to list files"}"#
        }
    }

    private func readFile(arguments: [String: Any]) -> String {
        guard let filePath = arguments["filePath"] as? String, !filePath.isEmpty else {
            return #"{"error":"Missing required argument: filePath"}"#
        }

        do {
            let fileURL = try scopedURL(for: filePath)
            guard fileSize(at: fileURL) <= Self.maximumReadableFileBytes else {
                return #"{"error":"File exceeds the 1 MB workspace read limit"}"#
            }
            return try String(contentsOf: fileURL, encoding: .utf8)
        } catch WorkspaceToolError.outsideProject {
            return outsideProjectError
        } catch {
            return #"{"error":"Unable to read file"}"#
        }
    }

    private func searchFiles(arguments: [String: Any]) -> String {
        guard let query = arguments["query"] as? String, !query.isEmpty else {
            return #"{"error":"Missing required argument: query"}"#
        }

        do {
            let rootURL = try scopedURL(for: arguments["path"] as? String)
            let fileManager = FileManager.default
            guard
                let enumerator = fileManager.enumerator(
                    at: rootURL,
                    includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) else
            {
                return "No matches found."
            }

            let maxResults = max(1, arguments["maxResults"] as? Int ?? 20)
            let normalizedQuery = query.lowercased()
            var matches: [String] = []

            for case let url as URL in enumerator {
                guard matches.count < maxResults else { break }
                guard
                    let isDirectory = try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory,
                    isDirectory != true else
                {
                    continue
                }

                guard fileSize(at: url) <= Self.maximumSearchableFileBytes else {
                    continue
                }

                guard let content = try? String(contentsOf: url, encoding: .utf8) else {
                    continue
                }

                for (lineNumber, line) in content.components(separatedBy: .newlines).enumerated() {
                    guard line.lowercased().contains(normalizedQuery) else { continue }
                    matches.append(
                        "\(relativePath(from: projectRootURL, to: url)):\(lineNumber + 1): \(line)"
                    )
                    if matches.count >= maxResults {
                        break
                    }
                }
            }

            return matches.isEmpty ? "No matches found." : matches.joined(separator: "\n")
        } catch WorkspaceToolError.outsideProject {
            return outsideProjectError
        } catch {
            return #"{"error":"Unable to search files"}"#
        }
    }

    private func writeFile(arguments: [String: Any]) -> String {
        guard let filePath = arguments["filePath"] as? String, !filePath.isEmpty else {
            return #"{"error":"Missing required argument: filePath"}"#
        }
        guard let content = arguments["content"] as? String else {
            return #"{"error":"Missing required argument: content"}"#
        }

        do {
            let fileURL = try scopedURL(for: filePath)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try content.write(to: fileURL, atomically: true, encoding: .utf8)
            return "Wrote \(content.lengthOfBytes(using: .utf8)) bytes to \(relativePath(from: projectRootURL, to: fileURL))"
        } catch WorkspaceToolError.outsideProject {
            return outsideProjectError
        } catch {
            return #"{"error":"Unable to write file"}"#
        }
    }

    private func editFile(arguments: [String: Any]) -> String {
        guard let filePath = arguments["filePath"] as? String, !filePath.isEmpty else {
            return #"{"error":"Missing required argument: filePath"}"#
        }
        guard let oldString = arguments["oldString"] as? String else {
            return #"{"error":"Missing required argument: oldString"}"#
        }
        guard let newString = arguments["newString"] as? String else {
            return #"{"error":"Missing required argument: newString"}"#
        }

        do {
            let fileURL = try scopedURL(for: filePath)
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            let replaceAll = arguments["replaceAll"] as? Bool ?? false

            let updatedContent: String
            let replacementCount: Int

            if replaceAll {
                replacementCount = content.components(separatedBy: oldString).count - 1
                guard replacementCount > 0 else {
                    return #"{"error":"Target text not found in file"}"#
                }
                updatedContent = content.replacingOccurrences(of: oldString, with: newString)
            } else {
                guard let range = content.range(of: oldString) else {
                    return #"{"error":"Target text not found in file"}"#
                }
                updatedContent = content.replacingCharacters(in: range, with: newString)
                replacementCount = 1
            }

            try updatedContent.write(to: fileURL, atomically: true, encoding: .utf8)
            let relativeFilePath = relativePath(from: projectRootURL, to: fileURL)
            if replacementCount == 1 {
                return "Replaced 1 occurrence in \(relativeFilePath)"
            }
            return "Replaced \(replacementCount) occurrences in \(relativeFilePath)"
        } catch WorkspaceToolError.outsideProject {
            return outsideProjectError
        } catch {
            return #"{"error":"Unable to edit file"}"#
        }
    }

    private var projectRootURL: URL {
        URL(fileURLWithPath: projectRootPath, isDirectory: true)
            .standardizedFileURL
            .resolvingSymlinksInPath()
    }

    private var outsideProjectError: String {
        #"{"error":"Path is outside the attached project"}"#
    }

    private func scopedURL(for rawPath: String?) throws -> URL {
        let rootURL = projectRootURL
        guard let rawPath, !rawPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return rootURL
        }

        let trimmedPath = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !NSString(string: trimmedPath).isAbsolutePath else {
            throw WorkspaceToolError.outsideProject
        }

        let candidateURL = rootURL.appendingPathComponent(trimmedPath)
        let rootPath = rootURL.path.hasSuffix("/") ? rootURL.path : rootURL.path + "/"
        let scopedURL = candidateURL.standardizedFileURL

        guard scopedURL.path == rootURL.path || scopedURL.path.hasPrefix(rootPath) else {
            throw WorkspaceToolError.outsideProject
        }

        let relativeScopedPath = scopedURL.path == rootURL.path
            ? ""
            : String(scopedURL.path.dropFirst(rootPath.count))
        var resolvedURL = rootURL

        for component in relativeScopedPath.split(separator: "/") {
            resolvedURL = resolvedURL
                .appendingPathComponent(String(component))
                .resolvingSymlinksInPath()

            guard resolvedURL.path == rootURL.path || resolvedURL.path.hasPrefix(rootPath) else {
                throw WorkspaceToolError.outsideProject
            }
        }

        return resolvedURL
    }

    private func relativePath(from rootURL: URL, to url: URL) -> String {
        let resolvedRoot = rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let resolvedURL = url.standardizedFileURL.resolvingSymlinksInPath()
        let rootPath = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
        guard resolvedURL.path.hasPrefix(rootPath) else { return url.lastPathComponent }
        return String(resolvedURL.path.dropFirst(rootPath.count))
    }

    private func parseArguments(_ json: String) -> [String: Any] {
        guard let data = json.data(using: .utf8) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func fileSize(at url: URL) -> Int {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize ?? 0
    }
}

private enum WorkspaceToolError: Error {
    case outsideProject
}
