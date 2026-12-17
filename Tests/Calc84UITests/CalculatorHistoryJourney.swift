import XCTest

extension Calc84UITests {
    func testCalculatorHistoryCopyButtonLeavesTheEntryAndHistoryIntact() {
        app.launch()
        enter("9"); tap("Multiply"); tap("4"); tap("Equals")
        enter("81"); tap("History")
        let copy = app.buttons["history.copy"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 8))
        XCTAssertTrue(copy.isHittable)
        XCTAssertGreaterThanOrEqual(copy.frame.height, 43.9)
        XCTAssertGreaterThanOrEqual(copy.frame.width, 43.9)
        XCTAssertEqual(copy.value as? String, "36")
        copy.tap()
        XCTAssertTrue(app.navigationBars["History"].isHittable)
        XCTAssertTrue(copy.exists)
        tap("Done")
        let display = app.descendants(matching: .any).matching(identifier: "Calculator display").firstMatch
        XCTAssertEqual(display.value as? String, "81")
    }

    func testCalculatorHistoryClearRequiresConfirmationAndPreservesCurrentEntry() {
        app.launch()
        tap("7"); tap("Add"); tap("6"); tap("Equals")
        enter("42")
        tap("History")
        let record = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "7+6")).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        tap("Clear")
        let prompt = app.alerts.firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.buttons["Cancel"].tap()
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        tap("Clear")
        XCTAssertTrue(prompt.waitForExistence(timeout: 5))
        prompt.buttons["Clear History"].tap()
        XCTAssertTrue(record.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Clear"].isEnabled)
        tap("Done")
        let display = app.descendants(matching: .any).matching(identifier: "Calculator display").firstMatch
        XCTAssertTrue(display.waitForExistence(timeout: 5))
        XCTAssertEqual(display.value as? String, "42")
    }

    func testCalculatorDoubleTapKeepsNativeSelectionForKeypadReplacement() {
        app.launch()
        enter("123456")
        let display = app.descendants(matching: .any).matching(identifier: "Calculator display").firstMatch
        XCTAssertTrue(display.waitForExistence(timeout: 5))
        XCTAssertEqual(display.value as? String, "123456")
        display.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).doubleTap()
        XCTAssertTrue(app.buttons["Delete at caret"].waitForExistence(timeout: 5))
        tap("9")
        XCTAssertEqual(display.value as? String, "9", "A keypad digit should replace the natively selected number")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    func testCalculatorCopiesAHistoryResultWithoutInterruptingTheCurrentEntry() {
        app.launch()
        tap("7"); tap("Add"); tap("6"); tap("Equals")
        enter("42")

        tap("History")
        let history = app.navigationBars["History"]
        let record = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "7+6")).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.press(forDuration: 0.7)
        tap("Copy Result")
        XCTAssertTrue(history.isHittable)
        tap("Done")

        let display = app.descendants(matching: .any).matching(identifier: "Calculator display").firstMatch
        XCTAssertEqual(display.value as? String, "42")

        tap("History")
        record.tap()
        XCTAssertEqual(display.value as? String, "13")
        tap("Delete last character")
        tap("Delete last character")
        XCTAssertEqual(display.value as? String, "0")
    }

    func testCalculatorEditsHistoryInItsOriginalMode() {
        app.launch()
        tap("Calculator mode"); tap("Scientific Calculator")
        tap("sin"); tap("3"); tap("0"); tap(")")
        tap("Add"); tap("1"); tap("Equals")
        tap("DEG")
        tap("Calculator mode"); tap("Basic Calculator")

        tap("History")
        let originalExpression = "sin(30)+1"
        let record = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", originalExpression)).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.press(forDuration: 0.7)
        tap("Edit Expression")

        let display = app.descendants(matching: .any).matching(identifier: "Calculator display").firstMatch
        XCTAssertEqual(display.value as? String, originalExpression)
        XCTAssertTrue(app.buttons["DEG"].exists)
        tap("Delete at caret"); tap("2"); tap("Equals")
        XCTAssertEqual(display.value as? String, "2.5")

        tap("History")
        XCTAssertTrue(record.waitForExistence(timeout: 5))
    }
}
