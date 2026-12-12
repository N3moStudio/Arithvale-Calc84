import Foundation
import XCTest
import CalcCore

final class BlompEndpointTests: XCTestCase {
    func testContainerAndObjectShareTheSameScopedHTTPSURL() throws {
        let base = try BlompEndpoint.storage("http://swiftproxy.acs.ai.net:8080/v1/AUTH_test/")
        XCTAssertEqual(base.absoluteString, "https://swiftproxy.acs.ai.net/v1/AUTH_test")
        let name = "example+folder@example.invalid"
        let container = try BlompEndpoint.container(base: base, name: name)
        XCTAssertEqual(container.path, "/v1/AUTH_test/" + name)
        let path = "c84/v1/legacy/objects/file.enc"
        let object = try BlompEndpoint.object(base: base, container: name, path: path)
        XCTAssertEqual(object.path, container.path + "/" + path)
        for invalid in ["", ".", "..", "a/b", "a\\b", "a\nb", String(repeating: "x", count: 321)] {
            XCTAssertThrowsError(try BlompEndpoint.container(base: base, name: invalid))
            XCTAssertThrowsError(try BlompEndpoint.object(base: base, container: invalid, path: path))
        }
    }

    func testRejectsUntrustedAccountsAndAmbiguousObjectNames() throws {
        let host = "https://swiftproxy.acs.ai.net"
        for path in ["/v1/AUTH_/", "/v1/AUTH_test//", "/v1/AUTH_test/other", "/v1/AUTH_test%2Fother"] {
            XCTAssertThrowsError(try BlompEndpoint.storage(host + path))
        }
        let unknown = try XCTUnwrap(URL(string: "https://unknown.example.invalid/v1/AUTH_test"))
        XCTAssertThrowsError(try BlompEndpoint.container(base: unknown, name: "account"))
        for path in ["c84/v1/", "c84/v1/../outside", "c84/v1/a//b", "c84/v1/%2e", "c84/v1/a?b", "c84/v2/a"] {
            XCTAssertThrowsError(try BlompEndpoint.validateObjectPath(path))
        }
    }
}
