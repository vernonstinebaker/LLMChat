import Foundation

/// URLSession timeouts shared by the chat providers.
///
/// A local 27B model spends minutes queueing, loading, and prefilling before it
/// emits a single byte, so the first-byte budget is minutes, not seconds.
public enum ProviderSessionConfiguration {
    public static let defaultFirstByteTimeout: TimeInterval = 180
    public static let defaultTotalTimeout: TimeInterval = 1800

    public static func make(
        firstByteTimeout: TimeInterval? = nil,
        totalTimeout: TimeInterval? = nil
    ) -> URLSessionConfiguration {
        let firstByte = firstByteTimeout ?? defaultFirstByteTimeout
        // A total budget at or below the first-byte budget expires first and turns
        // every slow model into a generic timeout, so keep it strictly larger.
        let total = max(totalTimeout ?? defaultTotalTimeout, firstByte + 60)
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = firstByte
        config.timeoutIntervalForResource = total
        return config
    }
}
