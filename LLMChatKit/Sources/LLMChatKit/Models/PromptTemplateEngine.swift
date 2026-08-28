import Foundation

// MARK: - Prompt Template Engine

/// Parses and fills `{{placeholder}}` slots in prompt template bodies.
public enum PromptTemplateEngine {
    /// Returns the placeholder names in `body` in first-appearance order,
    /// deduplicated. Malformed slots (unclosed, empty, or containing spaces)
    /// are ignored.
    public static func parsePlaceholders(_ body: String) -> [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        var index = body.startIndex
        while let open = body[index...].firstIndex(of: "{") {
            defer { index = body.index(after: open) }
            guard body.index(after: open) < body.endIndex, body[body.index(after: open)] == "{" else { continue }
            guard let close = body[open...].firstIndex(of: "}") else { break }
            let inner = String(body[body.index(open, offsetBy: 2) ..< close])
            let trimmed = inner.trimmingCharacters(in: .whitespaces)
            if !inner.isEmpty, inner == trimmed, !trimmed.contains(" "), seen.insert(trimmed).inserted {
                ordered.append(trimmed)
            }
            index = close
        }
        return ordered
    }

    /// Replaces `{{slot}}` occurrences with `values[slot]`; slots without a
    /// value are left visible so the user can spot them.
    public static func substitute(_ body: String, values: [String: String]) -> String {
        guard !values.isEmpty else { return body }
        var result = body
        for (slot, value) in values {
            result = result.replacingOccurrences(of: "{{\(slot)}}", with: value)
        }
        return result
    }
}
