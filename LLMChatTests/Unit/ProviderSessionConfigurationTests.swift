@testable import LLMChatKit
import XCTest

// MARK: - Provider Session Configuration Tests

final class ProviderSessionConfigurationTests: XCTestCase {
    func testDefaultsAllowMinutesForTheFirstByte() {
        let config = ProviderSessionConfiguration.make()

        XCTAssertGreaterThan(config.timeoutIntervalForRequest, 60)
        XCTAssertGreaterThan(config.timeoutIntervalForResource, config.timeoutIntervalForRequest)
    }

    func testOverridesAreApplied() {
        let config = ProviderSessionConfiguration.make(firstByteTimeout: 45, totalTimeout: 600)

        XCTAssertEqual(config.timeoutIntervalForRequest, 45)
        XCTAssertEqual(config.timeoutIntervalForResource, 600)
    }

    func testTotalIsRaisedAboveFirstByte() {
        let config = ProviderSessionConfiguration.make(firstByteTimeout: 600, totalTimeout: 300)

        XCTAssertEqual(config.timeoutIntervalForRequest, 600)
        XCTAssertGreaterThan(config.timeoutIntervalForResource, 600)
    }

    func testOmittedValuesFallBackToDefaults() {
        let config = ProviderSessionConfiguration.make(totalTimeout: 900)

        XCTAssertEqual(config.timeoutIntervalForResource, 900)
        XCTAssertGreaterThan(config.timeoutIntervalForRequest, 60)
    }
}
