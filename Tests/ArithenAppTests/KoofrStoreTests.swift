import Foundation
import XCTest
import CalcCore
@testable import Arithen

final class KoofrStoreTests: XCTestCase {
    private func store() throws -> KoofrStore {
        try KoofrStore(email: "test@example.invalid", password: "fixture", cellular: false,
                       protocolClasses: [KoofrProtocol.self])
    }

    private func scratch() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }

    func testConnectAndListDoNotRequireWritingToAnEmptyAccount() async throws {
        let client = try store()
        try await client.connect()
        let page = try await client.listPage(prefix: "c84/v1/", after: nil, limit: 10)
        XCTAssertTrue(page.paths.isEmpty)
        XCTAssertNil(page.next)
    }

    func testUploadAndBoundedReadBack() async throws {
        let client = try store()
        let folder = try scratch()
        let input = folder.appendingPathComponent("input")
        let output = folder.appendingPathComponent("output")
        let path = "c84/v1/library/objects/item.enc"
        try Data("test".utf8).write(to: input)
        try await client.upload(file: input, path: path)
        try await client.download(path: path, to: output, maximum: 4)
        XCTAssertEqual(try Data(contentsOf: output), Data("test".utf8))
        do {
            try await client.download(path: path, to: output, maximum: 4)
            XCTFail("Replaced an existing file")
        } catch VaultError.exists {}
        XCTAssertEqual(try Data(contentsOf: output), Data("test".utf8))
    }

    func testPartialAndOversizeDownloadsAndInvalidRequestsFailClosed() async throws {
        XCTAssertThrowsError(try KoofrStore(email: "bad:name", password: "fixture", cellular: true))
        let client = try store()
        let dest = try scratch().appendingPathComponent("download")
        for (path, limit) in [("partial.enc", 4), ("item.enc", 3), ("../outside", 4)] {
            do {
                try await client.download(path: "c84/v1/" + path, to: dest, maximum: limit)
                XCTFail("Unexpected download")
            } catch {}
            XCTAssertFalse(FileManager.default.fileExists(atPath: dest.path))
        }
        let missing = try await client.size(path: "c84/v1/missing.enc")
        XCTAssertNil(missing)
        do {
            _ = try await client.size(path: "c84/v1/denied.enc")
            XCTFail("A forbidden request was treated as a missing file")
        } catch CloudError.permission {}
    }

    #if DEBUG && targetEnvironment(simulator)
    func testCleanupCannotDeleteAnotherRunsFileOrARealBackup() async throws {
        let client = try store()
        let unowned = "c84/v1/transfer-probes/" + UUID().uuidString.lowercased() + ".bin"
        do {
            try await client.removeProbe(path: unowned)
            XCTFail("Removed unowned file")
        } catch CloudError.permission {}
        do {
            try await client.removeProbe(path: "c84/v1/library/objects/item.enc")
            XCTFail("Removed backup")
        } catch CloudError.unsafeEndpoint {}
    }
    #endif
}

/// Intercept all requests with disposable credentials, including unexpected hosts.
private final class KoofrProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canInit(with task: URLSessionTask) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        func respond(_ status: Int, _ body: String = "", size: Int? = nil) {
            let bytes = Data(body.utf8)
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Length": String(size ?? bytes.count)])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !bytes.isEmpty { client?.urlProtocol(self, didLoad: bytes) }
            client?.urlProtocolDidFinishLoading(self)
        }
        XCTAssertTrue(url.absoluteString.hasPrefix("https://app.koofr.net/dav/Koofr/"))
        let auth = "Basic " + Data("test@example.invalid:fixture".utf8).base64EncodedString()
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), auth)
        switch request.httpMethod {
        case "PROPFIND" where url.lastPathComponent == "v1":
            XCTAssertEqual(request.value(forHTTPHeaderField: "Depth"), "1")
            respond(404)
        case "PROPFIND":
            XCTAssertEqual(request.value(forHTTPHeaderField: "Depth"), "0")
            respond(207, """
            <multistatus xmlns="DAV:"><response><href>\(url.absoluteString)</href>
            <propstat><prop><resourcetype><collection/></resourcetype></prop>
            <status>HTTP/1.1 200 OK</status></propstat></response></multistatus>
            """)
        case "MKCOL":
            XCTAssertTrue(url.absoluteString.hasSuffix("/"))
            respond(url.lastPathComponent == "c84" ? 405 : 201)
        case "PUT": XCTAssertEqual(url.lastPathComponent, "item.enc"); respond(201)
        case "HEAD" where url.lastPathComponent == "missing.enc": respond(404)
        case "HEAD" where url.lastPathComponent == "denied.enc": respond(403)
        case "HEAD": respond(200, size: 4)
        case "GET": respond(url.lastPathComponent == "partial.enc" ? 206 : 200, "test")
        default: XCTFail("Unexpected WebDAV method"); respond(405)
        }
    }
}
