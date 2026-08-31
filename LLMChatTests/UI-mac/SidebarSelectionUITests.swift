import XCTest

/// End-to-end regression tests for sidebar row selection on macOS.
///
/// Reproduces the reported bug: clicking a sidebar row must select that row's
/// conversation on the FIRST click (never an adjacent row).
final class SidebarSelectionUITests: XCTestCase {
    @MainActor
    func testClickingEachSidebarRowSelectsThatConversation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--uitesting", "--seed-sidebar-demo"]
        app.launch()

        XCTAssertTrue(
            app.staticTexts["sidebar.conversation.row"].waitForExistence(timeout: 10),
            "seeded conversations did not appear"
        )

        // Row order depends on the active sort preference, so resolve rows by
        // vertical position and read each row's title from its label.
        func rowElements() -> [XCUIElement] {
            app.staticTexts
                .matching(NSPredicate(format: "identifier == 'sidebar.conversation.row'"))
                .allElementsBoundByIndex
                .sorted { $0.frame.minY < $1.frame.minY }
        }

        var rows = rowElements()
        let titles = rows.compactMap { $0.label }
        XCTAssertEqual(titles.count, 3, "expected three seeded rows, got \(titles)")

        // Click each row top-to-bottom; that row must report itself selected
        // on the first click. Coordinate taps synthesize real mouse clicks,
        // whereas element taps may resolve to an AXPress no-op on plain text.
        for (index, _) in rows.enumerated() {
            rows[index].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            // Re-resolve: row elements are re-created by SwiftUI on state change.
            rows = rowElements()
            let selectedRow = rows.first { $0.value as? String == "selected" }
            XCTAssertNotNil(selectedRow, "no row reported selected after clicking row \(index)")
            XCTAssertEqual(
                selectedRow?.label,
                titles[index],
                "clicking row \(index) ('\(titles[index])') selected '\(selectedRow?.label ?? "nil")' instead"
            )
        }

        // Re-click the middle row and then the first row to prove selection
        // is stable and not lagging one interaction behind.
        rows[1].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        rows = rowElements()
        XCTAssertEqual(
            rows.first { $0.value as? String == "selected" }?.label,
            titles[1],
            "re-click on middle row lagged"
        )
        rows[0].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        rows = rowElements()
        XCTAssertEqual(
            rows.first { $0.value as? String == "selected" }?.label,
            titles[0],
            "re-click on first row lagged"
        )
    }
}
