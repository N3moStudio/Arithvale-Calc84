import XCTest
@testable import CalcCore

final class KoofrDAVTests: XCTestCase {
    private let vault = "00000000-0000-0000-0000-000000000001"
    private let other = "00000000-0000-0000-0000-000000000002"
    private let parent = "/dav/Koofr/c84/v1/"
    private let folder = KoofrDAV.root.appendingPathComponent("c84/v1", isDirectory: true)

    private func row(_ href: String, directory: Bool = true, status: Int = 200) -> String {
        """
        <D:response><D:href>\(href)</D:href>
          <D:propstat>
            <D:prop><D:resourcetype>\(directory ? "<D:collection/>" : "")</D:resourcetype></D:prop>
            <D:status>HTTP/1.1 \(status) Status</D:status>
          </D:propstat>
        </D:response>
        """
    }

    private func xml(_ content: String) -> Data {
        Data("<D:multistatus xmlns:D=\"DAV:\">\(content)</D:multistatus>".utf8)
    }

    func testMultiStatusUsesDirectChildrenFromThisRootOnly() throws {
        let entries = [row(parent), row("https://app.koofr.net" + parent + vault + "/"),
                       row(parent + "test", directory: false), row("https://elsewhere.invalid" + parent + other),
                       row("http://app.koofr.net" + parent + other), row(parent + "%2E%2E%2Fbad"),
                       row(parent + "../bad"), row(parent + "nested/item"), row(parent + other + "?bad=1")]
        let result = try KoofrDAV.members(xml(entries.joined()), at: folder)
        XCTAssertEqual(result, [vault: true, "test": false])
    }

    func testDiscoveryFailsClosedOnInvalidOrDeniedResults() throws {
        let body = xml(row(parent))
        let samples = [xml(""), xml(row(parent, directory: false)), xml(row(parent, status: 403)),
                       xml(row(parent) + row(parent + vault, status: 401)), xml(row(parent) + row(parent)),
                       Data(body.dropLast()), Data("<!DOCTYPE D:multistatus>".utf8) + body,
                       Data(repeating: 65, count: KoofrDAV.responseLimit + 1)]
        for sample in samples { XCTAssertThrowsError(try KoofrDAV.members(sample, at: folder)) }
        XCTAssertThrowsError(try KoofrDAV.members(body, at: folder, collection: false))
        let file = folder.appendingPathComponent("file.bin")
        let resource = xml(row(parent + "file.bin", directory: false))
        XCTAssertEqual(try KoofrDAV.members(resource, at: file, collection: false), [:])
    }

    func testPagesResumeWithinAndBetweenVaultsWithoutListingEncryptedObjects() async throws {
        let first = "c84/v1/" + vault + "/snapshots/"
        let second = "c84/v1/" + other + "/snapshots/"
        let a = vault + ".c84cloud"
        let b = other + ".c84cloud"
        func list(_ path: String) async throws -> [String: Bool] {
            switch path {
            case "c84/v1/": return [other: true, vault: true, "unknown": true, "transfer-probes": true]
            case first: return [b: false, "wrong.c84cloud": false, a: false]
            case second: return [a: false, b: true]
            default: XCTFail("Unexpected WebDAV scope"); return [:]
            }
        }
        var cursor: String?
        var seen: [String] = []
        for _ in 0..<3 {
            let page = try await KoofrDAV.page(after: cursor, limit: 1, list: list)
            if let next = page.next { XCTAssertGreaterThan(next, cursor ?? "") }
            cursor = page.next
            seen += page.paths
        }
        XCTAssertEqual(seen, [first + a, first + b, second + a])
        XCTAssertNil(cursor)
    }

    func testEmptyVaultsYieldAPageCursorAtTheRequestLimit() async throws {
        let names = (1...25).map { String(format: "00000000-0000-0000-0000-%012d", $0) }
        var requests = 0
        func list(_ path: String) async throws -> [String: Bool] {
            requests += 1
            if path == "c84/v1/" { return Dictionary(uniqueKeysWithValues: names.map { ($0, true) }) }
            return path.contains(names[24]) ? [vault + ".c84cloud": false] : [:]
        }
        let first = try await KoofrDAV.page(after: nil, limit: 40, list: list)
        XCTAssertEqual(requests, 25)
        XCTAssertTrue(first.paths.isEmpty)
        let second = try await KoofrDAV.page(after: try XCTUnwrap(first.next), limit: 40, list: list)
        XCTAssertEqual(requests, 27)
        XCTAssertEqual(second.paths.count, 1)
        XCTAssertNil(second.next)
    }
}
