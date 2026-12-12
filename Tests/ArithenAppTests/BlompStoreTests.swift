import Foundation
import XCTest
import CalcCore
@testable import Arithen

final class BlompStoreTests: XCTestCase {
    private let request = URLRequest(url: URL(string: "https://download.invalid/file")!)

    func testLegacyRecoveryUsesScopedPagesAndRejectsWrites() async throws {
        let store = BlompStore(email: "recovery+test@example.invalid", password: "fixture", cellular: false,
                               protocolClasses: [BlompRecoveryProtocol.self])
        try await store.connect()
        let page = try await store.listPage(prefix: "c84/v1/", after: nil, limit: 1)
        XCTAssertEqual(page.paths, ["c84/v1/b.c84cloud"])
        XCTAssertEqual(page.next, page.paths.last)
        let end = try await store.listPage(prefix: "c84/v1/", after: page.next, limit: 1)
        XCTAssertTrue(end.paths.isEmpty)
        XCTAssertNil(end.next)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try await store.download(path: "c84/v1/b.c84cloud", to: file, maximum: 4)
        XCTAssertEqual(try Data(contentsOf: file), Data("test".utf8))
        do {
            try await store.upload(file: file, path: "c84/v1/b.c84cloud")
            XCTFail("Legacy connections must not write")
        } catch CloudError.permission {}
    }

    func testLegacyRecoveryRejectsStaleCursorAndPartialContent() async throws {
        let store = BlompStore(email: "recovery+test@example.invalid", password: "fixture", cellular: false,
                               protocolClasses: [BlompRecoveryProtocol.self])
        try await store.connect()
        do {
            _ = try await store.listPage(prefix: "c84/v1/", after: "c84/v1/a.enc", limit: 1)
            XCTFail("Repeated object names must not advance the cursor")
        } catch CloudError.service {}
        let missing = try await store.size(path: "c84/v1/missing.enc")
        XCTAssertNil(missing)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            try await store.download(path: "c84/v1/partial.enc", to: file, maximum: 4)
            XCTFail("206 is not a complete response even when the lengths agree")
        } catch CloudError.service {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testPreCancelledCloudDownloadRemovesDestination() async {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: destination) }
        let finished = expectation(description: "Cancelled download finished")
        let request = self.request
        let download = Task {
            defer { finished.fulfill() }
            withUnsafeCurrentTask { task in
                task?.cancel()
            }
            do {
                _ = try await CloudHTTP.run(request, destination: destination, limit: PartialDownloadProtocol.fullLength, cellular: false,
                                            protocolClasses: [PartialDownloadProtocol.self])
                XCTFail("The pre-cancelled transfer succeeded")
            } catch {
                XCTAssertTrue(error is CancellationError, "Unexpected transfer error: \(error)")
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        }
        defer { download.cancel() }
        await fulfillment(of: [finished], timeout: 5)
    }

    func testCancellingCloudDownloadRemovesWrittenPartialFile() async throws {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: destination) }
        let finished = expectation(description: "Cancelled download finished")
        let request = self.request
        let download = Task {
            defer { finished.fulfill() }
            do {
                _ = try await CloudHTTP.run(request, destination: destination, limit: PartialDownloadProtocol.fullLength, cellular: false,
                                            protocolClasses: [PartialDownloadProtocol.self])
                XCTFail("The interrupted transfer succeeded")
            } catch {
                XCTAssertTrue(error is CancellationError, "Unexpected transfer error: \(error)")
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        }
        defer { download.cancel() }
        var bytes: Data?
        for _ in 0..<500 {
            bytes = try? Data(contentsOf: destination)
            if let bytes, !bytes.isEmpty { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(bytes?.isEmpty ?? true, "Expected response bytes on disk before cancellation")
        if let bytes { XCTAssertTrue(PartialDownloadProtocol.bytes.starts(with: bytes)) }
        download.cancel()
        await fulfillment(of: [finished], timeout: 5)
    }
}

/// Intercept every request, including unexpected hosts. No credentials or live connection required.
private final class BlompRecoveryProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canInit(with task: URLSessionTask) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        func respond(_ status: Int, _ body: String = "", length: Int? = nil) {
            let data = Data(body.utf8)
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Length": String(length ?? data.count)])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !data.isEmpty { client?.urlProtocol(self, didLoad: data) }
            client?.urlProtocolDidFinishLoading(self)
        }
        XCTAssertEqual(url.scheme, "https")
        if url.host == "authenticate.blomp.com" {
            XCTAssertEqual(request.httpMethod, "POST")
            respond(200, """
            {"access":{"token":{"id":"fixture"},"serviceCatalog":[{"type":"object-store",
            "endpoints":[{"publicURL":"http://swiftproxy.acs.ai.net:8080/v1/AUTH_test/"}]}]}}
            """)
            return
        }
        XCTAssertEqual(url.host, "swiftproxy.acs.ai.net")
        XCTAssertNil(url.port)
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Auth-Token"), "fixture")
        let container = "/v1/AUTH_test/recovery+test@example.invalid"
        if url.path == container {
            XCTAssertEqual(request.httpMethod, "GET")
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            XCTAssertTrue(items.contains(URLQueryItem(name: "prefix", value: "c84/v1/")))
            if items.contains(URLQueryItem(name: "limit", value: "1")) ||
               items.contains(URLQueryItem(name: "marker", value: "c84/v1/b.c84cloud")) {
                respond(204)
            } else {
                respond(200, #"[{"name":"c84/v1/a.enc"},{"name":"c84/v1/b.c84cloud"}]"#)
            }
            return
        }
        XCTAssertTrue(url.path.hasPrefix(container + "/c84/v1/"))
        switch request.httpMethod {
        case "HEAD" where url.lastPathComponent == "missing.enc": respond(404)
        case "HEAD": respond(200, length: 4)
        case "GET": respond(url.lastPathComponent == "partial.enc" ? 206 : 200, "test")
        default: XCTFail("Unexpected storage write"); respond(403)
        }
    }
}

private final class PartialDownloadProtocol: URLProtocol {
    static let bytes = Data(repeating: 0xA5, count: 256 * 1024)
    static let fullLength = bytes.count * 2

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "download.invalid" }
    override class func canInit(with task: URLSessionTask) -> Bool {
        guard let request = task.currentRequest ?? task.originalRequest else { return false }
        return canInit(with: request)
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Length": String(Self.fullLength),
                                                      "Content-Type": "application/octet-stream",
                                                      "X-Content-Type-Options": "nosniff"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.bytes)
        // Keep the transfer open until the task is cancelled.
    }
    override func stopLoading() {}
}
