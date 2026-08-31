import Foundation
import LLMChatKit

// MARK: - MCP Tool Grouper

/// Groups a proxied MCP server's tools by the source server implied by their
/// name prefix (e.g. `mempalace_get_drawer` → `mempalace`), so aggregated
/// tool lists read grouped by the MCP server being proxied.
public enum MCPToolGrouper {
    public struct Group: Equatable, Sendable, Identifiable {
        public let prefix: String
        public let tools: [ToolDefinition]

        public var id: String {
            prefix
        }
    }

    /// Groups tools by the segment before the first underscore, sorted
    /// alphabetically by prefix, with each group's tools sorted by name.
    public static func group(_ tools: [ToolDefinition]) -> [Group] {
        let grouped = Dictionary(grouping: tools) { tool in
            prefix(of: tool.name)
        }
        return grouped
            .map { prefix, tools in
                Group(
                    prefix: prefix,
                    tools: tools.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                )
            }
            .sorted { $0.prefix < $1.prefix }
    }

    /// Filters tools by their user-visible name or description. An empty
    /// query intentionally preserves the original order for stable displays.
    public static func filter(_ tools: [ToolDefinition], matching query: String) -> [ToolDefinition] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return tools }
        return tools.filter { tool in
            tool.name.localizedCaseInsensitiveContains(trimmed)
                || tool.description.localizedCaseInsensitiveContains(trimmed)
        }
    }

    static func prefix(of name: String) -> String {
        guard let underscore = name.firstIndex(of: "_") else {
            return name
        }
        return String(name[..<underscore])
    }
}
