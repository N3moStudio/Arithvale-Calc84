import XCTest

extension Calc84UITests {
    private var calculatorReadout: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "Calculator display").firstMatch
    }

    func testCalculatorRepeatedEqualsChainsFromTheResultAndDigitsStartFresh() {
        app.launch()
        enter("2"); tap("Add"); tap("3"); tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "5")
        tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "5")
        tap("Multiply"); tap("4"); tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "20")
        // Do not use enter() here. It clears the display before typing.
        tap("7")
        XCTAssertEqual(calculatorReadout.value as? String, "7")
    }

    func testCalculatorShortTapEvaluatesWhileHoldPreservesAnOrdinaryExpression() {
        app.launch()
        enter("7"); tap("Add"); tap("4")
        // Exercise both sides of the half-second threshold without a private input.
        holdEquals()
        XCTAssertEqual(calculatorReadout.value as? String, "7+4")
        XCTAssertTrue(app.buttons["Equals"].isHittable)
        tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "11")
    }

    func testCalculatorDecimalPointAndRoundingInCommaDecimalRegion() {
        app.launchArguments += ["-AppleLocale", "fr_FR"]
        app.launch()
        enter("0"); tap("."); tap("1"); tap("Add"); tap("0"); tap("."); tap("2"); tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "0.3")
        tap("Multiply"); tap("1"); tap("0"); tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "3")
    }

    func testCalculatorNestedDivideByZeroShowsErrorAndAllowsCorrection() {
        app.launch()
        tap("Calculator mode"); tap("Scientific Calculator")
        enter("1"); tap("Divide"); tap("("); tap("1"); tap("Divide"); tap("0"); tap(")"); tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "Result is undefined.")
        tap("Delete last character"); tap("Delete last character"); tap("4"); tap(")"); tap("Equals")
        XCTAssertEqual(calculatorReadout.value as? String, "4")
    }
}
