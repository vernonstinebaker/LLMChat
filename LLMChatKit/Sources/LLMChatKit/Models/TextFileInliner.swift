import Foundation

// MARK: - Text File Inliner

/// Inlines a text file's contents into a message draft as a fenced code block,
/// with a size cap and truncation marker so oversized files can't blow up a
/// request.
public enum TextFileInliner {
    public static let defaultMaxContentCharacters = 20_000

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
        switch ext {
        case "swift": return "swift"
        case "py": return "python"
        case "js", "mjs", "cjs": return "javascript"
        case "ts", "tsx": return "typescript"
        case "rb": return "ruby"
        case "go": return "go"
        case "rs": return "rust"
        case "c", "h": return "c"
        case "cpp", "cc", "hpp": return "cpp"
        case "m", "mm": return "objectivec"
        case "java": return "java"
        case "kt", "kts": return "kotlin"
        case "sh", "zsh", "bash": return "bash"
        case "json": return "json"
        case "yml", "yaml": return "yaml"
        case "md": return "markdown"
        case "html", "htm": return "html"
        case "css": return "css"
        case "sql": return "sql"
        default: return ""
        }
    }
}
