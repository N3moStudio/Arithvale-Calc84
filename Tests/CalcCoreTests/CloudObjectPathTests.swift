import XCTest
import CalcCore

final class CloudObjectPathTests: XCTestCase {
    func testAllowsLiteralScopedNamesUpToTheByteLimit() throws {
        for path in ["c84/v1/a", "c84/v1/legacy/objects/file.enc", "c84/v1/A-B_2/abc.c84cloud",
                     "c84/v1/" + String(repeating: "a", count: 504)] {
            try CloudObjectPath.validateObjectPath(path)
        }
    }

    func testRejectsAmbiguousOrUnscopedNames() {
        for path in ["", "/c84/v1/a", "c84/v1/", "c84/v1/../outside", "c84/v1/./a", "c84/v1/a//b",
                     "c84/v1/a/", "c84/v1/%2e", "c84/v1/a%2fb", "c84/v1/a?b", "c84/v1/a#fragment",
                     "c84/v1/a\\b", "c84/v1/a\nb", "c84/v1/a\u{00E9}", "c84/v2/a",
                     "c84/v1/" + String(repeating: "a", count: 505)] {
            XCTAssertThrowsError(try CloudObjectPath.validateObjectPath(path))
        }
    }
}
