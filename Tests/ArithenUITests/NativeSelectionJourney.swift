import XCTest

extension ArithenUITests {
    func testNativeTabsWithReduceMotion() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ARITHEN_MOTION_QA"] == "1",
                          "Runs in the dedicated Reduce Motion configuration.")
        app.launch()
        XCTAssertTrue(app.buttons["Equals"].waitForExistence(timeout: 15))
        // The preceding setup journey provisions this disposable vault through the app.
        enter("963852")
        holdEquals()

        let bar = app.tabBars.firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 15))
        XCTAssertEqual(app.tabBars.count, 1)
        let library = bar.buttons["Library"]
        let albums = bar.buttons["Albums"]
        let search = bar.buttons["Search"]
        XCTAssertTrue(library.isSelected)
        XCTAssertFalse(albums.isSelected)
        XCTAssertFalse(search.isSelected)

        albums.tap()
        XCTAssertTrue(albums.isSelected)
        XCTAssertFalse(library.isSelected)
        XCTAssertFalse(search.isSelected)
        let recentlyDeleted = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Recently Deleted")).firstMatch
        XCTAssertTrue(recentlyDeleted.waitForExistence(timeout: 5))

        search.tap()
        XCTAssertTrue(search.isSelected)
        XCTAssertFalse(library.isSelected)
        XCTAssertFalse(albums.isSelected)
        let searchField = app.textFields.matching(NSPredicate(
            format: "label BEGINSWITH %@ OR placeholderValue BEGINSWITH %@", "Search names, albums", "Search names, albums"
        )).firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        capture("reduce-motion-native-search-tab")

        library.tap()
        XCTAssertTrue(library.isSelected)
        XCTAssertFalse(albums.isSelected)
        XCTAssertFalse(search.isSelected)
        XCTAssertTrue(app.buttons["Add to Library"].isHittable)
    }
}
