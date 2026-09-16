import Foundation

extension String {
    /// Drops whitespace-only lines from both ends so a model's leading or trailing
    /// newlines don't render as dead space inside a transcript bubble.
    var trimmingBlankLines: String {
        var lines = split(omittingEmptySubsequences: false) { $0.isNewline }.map(String.init)
        while let first = lines.first, first.isBlank {
            lines.removeFirst()
        }
        while let last = lines.last, last.isBlank {
            lines.removeLast()
        }
        return lines.joined(separator: "\n")
    }

    private var isBlank: Bool {
        allSatisfy { $0.isWhitespace || $0.isNewline }
    }
}
