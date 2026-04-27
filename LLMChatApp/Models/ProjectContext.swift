import Foundation

enum ProjectContext {
    static func buildSystemPrompt(base: String, projectRootPath: String?) -> String {
        guard let projectRootPath, !projectRootPath.isEmpty else { return base }

        let fileContext = listFiles(at: projectRootPath, maxFiles: 30)
        let header = """
        You are working in the project at \(projectRootPath).
        Current working directory: \(projectRootPath)
        """

        if fileContext.isEmpty {
            return [base, header]
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
        }

        return [
            base,
            header,
            "Available files:\n\(fileContext)"
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n\n")
    }

    static func listFiles(at path: String, maxFiles: Int = 30) -> String {
        let rootURL = URL(fileURLWithPath: path, isDirectory: true)
        let fileManager = FileManager.default

        guard
            let enumerator = fileManager.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else
        {
            return ""
        }

        var files: [String] = []
        for case let url as URL in enumerator {
            guard files.count < maxFiles else { break }
            guard let isDirectory = try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory else {
                continue
            }
            guard isDirectory != true else { continue }

            let relativePath = url.path.replacingOccurrences(of: rootURL.path + "/", with: "")
            files.append(relativePath)
        }

        return files.sorted().map { "- \($0)" }.joined(separator: "\n")
    }
}
