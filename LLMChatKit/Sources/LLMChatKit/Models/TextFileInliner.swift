import Foundation

// MARK: - Text File Inliner

/// Inlines a text file's contents into a message draft as a fenced code block,
/// with a size cap and truncation marker so oversized files can't blow up a
/// request.
public enum TextFileInliner {
    public static let defaultMaxContentCharacters = 20000

    private static let fenceLanguages: [String: String] = [
        "swift": "swift",
        "py": "python",
        "js": "javascript",
        "mjs": "javascript",
        "cjs": "javascript",
        "ts": "typescript",
        "tsx": "typescript",
        "rb": "ruby",
        "go": "go",
        "rs": "rust",
        "c": "c",
        "h": "c",
        "cpp": "cpp",
        "cc": "cpp",
        "hpp": "cpp",
        "m": "objectivec",
        "mm": "objectivec",
        "java": "java",
        "kt": "kotlin",
        "kts": "kotlin",
        "sh": "bash",
        "zsh": "bash",
        "bash": "bash",
        "json": "json",
        "yml": "yaml",
        "yaml": "yaml",
        "md": "markdown",
        "html": "html",
        "htm": "html",
        "css": "css",
        "sql": "sql"
    ]

    /// Append `filename` + `content` to a message draft as a fenced block.
    public static func inline(
        filename: String,
        content: String,
        into draft: String,
        maxContentCharacters: Int = defaultMaxContentCharacters
    ) -> String {
        var body = content
        if body.count > maxContentCharacters {
            body = String(body.prefix(maxContentCharacters)) + "\n… [truncated]"
        }
        let hint = languageHint(for: filename)
        let fence = "```\(hint)\n\(body)\n```"
        let trimmedDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedDraft.isEmpty {
            return "Attached `\(filename)`:\n\n\(fence)"
        }
        return "\(trimmedDraft)\n\n\(fence)"
    }

    /// Best-effort markdown language hint from a filename extension.
    public static func languageHint(for filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        return fenceLanguages[ext] ?? ""
    }
}
