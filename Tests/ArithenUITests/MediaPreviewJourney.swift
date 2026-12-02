import XCTest

extension ArithenUITests {
    func verifyPreviewReturnsToPhoto(_ photo: XCUIElement) throws {
        let originalLabel = photo.label
        photo.tap()
        let options = app.buttons["Snap Options"]
        XCTAssertTrue(options.waitForExistence(timeout: 10))

        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.63))
        let details = app.navigationBars["Details"]
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -22)),
                    withVelocity: .slow, thenHoldForDuration: 0.35)
        XCTAssertFalse(details.exists)
        XCTAssertTrue(options.isHittable)

        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -110)),
                    withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        capture("viewer-details")
        // Move the sheet a short distance, pause, and let the native detent settle.
        // This exercises a cancelled pull. A physical same-contact direction change
        // is a separate check from the one-segment drag exposed by XCUICoordinate.
        let handle = details.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        handle.press(forDuration: 0.05, thenDragTo: handle.withOffset(CGVector(dx: 0, dy: 24)),
                     withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["Done"].isHittable)
        tap("Done")
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        XCTAssertTrue(details.waitForNonExistence(timeout: 5))
        let close = app.buttons["media.viewer.close"]
        XCTAssertTrue(close.isHittable)
        XCTAssertGreaterThanOrEqual(close.frame.width, 43.9)
        XCTAssertGreaterThanOrEqual(close.frame.height, 43.9)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 5), "The viewer stayed open after Close")
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        XCTAssertTrue(photo.isHittable)
        XCTAssertEqual(photo.label, originalLabel)
    }
}
