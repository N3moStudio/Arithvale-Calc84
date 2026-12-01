import UIKit
import XCTest

@MainActor
final class NativeSelectionAccessibilityTests: XCTestCase {
    func testSimulatorReduceMotionIsEnabled() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ARITHEN_MOTION_QA"] == "1",
                          "Runs in the dedicated Reduce Motion configuration.")
        XCTAssertTrue(UIAccessibility.isReduceMotionEnabled,
                      "Enable Reduce Motion on the simulator before running the native tab journey.")
    }
}
