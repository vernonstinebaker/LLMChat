import Foundation

// MARK: - Compaction Budget

/// The largest prompt LLMChat will send, independent of what a model advertises.
///
/// Model families report windows of 131k and up, but a local 27B cannot prefill
/// anywhere near that before the request becomes fatal — compaction that waits
/// for a fraction of an advertised window fires far too late.
public enum CompactionBudget {
    public static let absoluteCeiling = 32000
    public static let unknownWindowFallback = 128_000

    public static func tokenBudget(window: Int?) -> Int {
        let resolved = window ?? unknownWindowFallback
        return min(max(resolved, 1), absoluteCeiling)
    }
}

// MARK: - Token Estimator

/// Calibrated character-based token estimation. A pure heuristic — accurate
/// enough for context-usage badges without running a tokenizer.
public enum TokenEstimator {
    /// Estimate the token count of `text`. CJK characters consume roughly one
    /// token each; other characters average four per token.
    public static func estimate(_ text: String) -> Int {
        var cjkCount = 0.0
        var otherCount = 0.0
        for scalar in text.unicodeScalars {
            if isCJK(scalar) {
                cjkCount += 1
            } else {
                otherCount += 1
            }
        }
        let estimate = (cjkCount + otherCount / 4.0).rounded(.up)
        return Int(estimate)
    }

    /// Estimate the combined tokens of several texts.
    public static func estimate(_ texts: [String]) -> Int {
        texts.reduce(0) { $0 + estimate($1) }
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x2E80 ... 0x9FFF, // CJK radicals through unified ideographs
             0x3400 ... 0x4DBF, // CJK extension A
             0xF900 ... 0xFAFF, // CJK compatibility ideographs
             0x3040 ... 0x30FF, // Hiragana + Katakana
             0xAC00 ... 0xD7AF, // Hangul syllables
             0x20000 ... 0x2FA1F: // CJK extensions B-F
            true
        default:
            false
        }
    }
}

// MARK: - Context Window Resolver

/// Resolves the context window for a model from, in order of precedence:
/// server-learned windows (parsed from provider errors), user overrides, and
/// model-family heuristics.
public struct ContextWindowResolver: Codable, Sendable, Equatable {
    public var learnedWindows: [String: Int] = [:]
    public var userOverrides: [String: Int] = [:]

    public init() {}

    public func window(forModel model: String) -> Int? {
        if let learned = learnedWindows[model] {
            return learned
        }
        if let override = userOverrides[model] {
            return override
        }
        return Self.defaultWindow(forModel: model)
    }

    public mutating func learn(model: String, window: Int) {
        learnedWindows[model] = window
    }

    /// Best-effort window heuristics by model-name family. `nil` when the
    /// family is unknown.
    public static func defaultWindow(forModel model: String) -> Int? {
        let name = model.lowercased()
        if name.contains("gemini") {
            return 1_000_000
        }
        if name.contains("claude") {
            return 200_000
        }
        if name.contains("gpt-4o") || name.contains("gpt-4.1") || name.contains("gpt-5") {
            return 128_000
        }
        if name.contains("llama-3") || name.contains("llama3") {
            return 131_072
        }
        if name.contains("qwen") {
            return 131_072
        }
        if name.contains("deepseek") {
            return 131_072
        }
        if name.contains("glm") {
            return 131_072
        }
        if name.contains("kimi") || name.contains("moonshot") {
            return 262_144
        }
        if name.contains("minimax") {
            return 1_000_000
        }
        if name.contains("mistral") || name.contains("mixtral") {
            return 32768
        }
        if name.contains("phi") {
            return 131_072
        }
        if name.contains("gemma") {
            return 131_072
        }
        return nil
    }

    /// Extract a server-reported context window from a provider error message.
    /// Recognizes the common "maximum context length is N tokens" and
    /// "… tokens > N maximum" shapes; returns `nil` for anything else.
    public static func parseContextWindow(fromError message: String) -> Int? {
        let lowered = message.lowercased()
        guard lowered.contains("context length") || lowered.contains("too long") else { return nil }

        // "maximum context length is 8192 tokens"
        if let range = lowered.range(of: "maximum context length is ") {
            let tail = lowered[range.upperBound...]
            let number = tail.prefix { $0.isNumber }
            if let value = Int(number) {
                return value
            }
        }
        // "… 250000 tokens > 200000 maximum"
        if let range = lowered.range(of: "> ") {
            let tail = lowered[range.upperBound...]
            let number = tail.prefix { $0.isNumber }
            if let value = Int(number) {
                return value
            }
        }
        // "maximum of 200000 tokens"
        if let range = lowered.range(of: "maximum of ") {
            let tail = lowered[range.upperBound...]
            let number = tail.prefix { $0.isNumber }
            if let value = Int(number) {
                return value
            }
        }
        return nil
    }
}

// MARK: - Formatting

public extension TokenEstimator {
    /// Compact token count for badges: "1.2k", "128k", "1.0M".
    static func formattedCount(_ tokens: Int) -> String {
        switch tokens {
        case ..<1000: "\(tokens)"
        case ..<1_000_000: String(format: "%.1fk", Double(tokens) / 1000)
        default: String(format: "%.1fM", Double(tokens) / 1_000_000)
        }
    }
}
