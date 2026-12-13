import Foundation
import XCTest
import CalcCore
@testable import Arithen

/// Exercise the production connection check without a provider account.
private actor SampleTransport: CloudProbeTransport {
    enum Mode { case success, occupied, corruptRead, cleanupDenied, slowRead, delayedPublication }
    private let mode: Mode
    private let readStarted: XCTestExpectation?
    private(set) var uploads = [String: Data]()
    private(set) var cleaned = [String]()
    private(set) var reads = 0

    init(_ mode: Mode, readStarted: XCTestExpectation? = nil) {
        self.mode = mode
        self.readStarted = readStarted
    }

    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage {
        XCTFail("The connection test should not inspect account catalogs")
        throw CloudError.configuration
    }
    func size(path: String) async throws -> Int? {
        XCTAssertTrue(CloudObjectPath.isTransferProbe(path))
        return mode == .occupied ? 50 : nil
    }
    func upload(file: URL, path: String) async throws {
        XCTAssertTrue(CloudObjectPath.isTransferProbe(path))
        XCTAssertNil(uploads[path])
        uploads[path] = try Data(contentsOf: file)
    }
    func download(path: String, to: URL, maximum: Int) async throws {
        reads += 1
        guard var bytes = uploads[path], bytes.count == maximum else { throw CloudError.missing }
        if mode == .corruptRead { bytes[0] ^= 1 }
        if mode == .delayedPublication && reads == 1 { throw CloudError.missing }
        if mode == .slowRead {
            readStarted?.fulfill()
            try await Task.sleep(nanoseconds: 20_000_000_000)
        }
        try bytes.write(to: to, options: .withoutOverwriting)
    }
    func removeProbe(path: String) async throws {
        try Task.checkCancellation()
        guard mode != .cleanupDenied, uploads[path] != nil else { throw CloudError.permission }
        cleaned.append(path)
    }
}

final class CloudConnectionTests: XCTestCase {
    private func makeScratch() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock {
            let contents = try FileManager.default.contentsOfDirectory(atPath: root.path)
            XCTAssertTrue(contents.isEmpty, "Local connection-test files must be removed")
            try FileManager.default.removeItem(at: root)
        }
        return root
    }

    func testEncryptsFreshSamplesAndCleansOnlyTheUploadedFiles() async throws {
        let client = SampleTransport(.success)
        let root = try makeScratch()
        for _ in 0..<2 { try await CloudConnectionTest.run(store: client, scratch: root) }
        let uploads = await client.uploads, cleaned = await client.cleaned
        XCTAssertEqual(uploads.count, 2)
        XCTAssertEqual(cleaned.count, 2)
        XCTAssertEqual(Set(uploads.keys), Set(cleaned))
        XCTAssertEqual(Set(uploads.values).count, 2)
        for bytes in uploads.values {
            XCTAssertEqual(bytes.count, 4096 + 12 + 16)
            XCTAssertNil(bytes.range(of: Data(repeating: 0xa7, count: 64)))
        }
    }

    func testExistingObjectIsNeitherReplacedNorDeleted() async throws {
        let client = SampleTransport(.occupied)
        do {
            try await CloudConnectionTest.run(store: client, scratch: makeScratch())
            XCTFail("Accepted occupied path")
        } catch CloudConnectionTestError.collision {}
        let uploads = await client.uploads, cleaned = await client.cleaned
        XCTAssertTrue(uploads.isEmpty && cleaned.isEmpty)
    }

    func testCorruptionAndCleanupDenialCannotReportSuccess() async throws {
        let damaged = SampleTransport(.corruptRead)
        do {
            try await CloudConnectionTest.run(store: damaged, scratch: makeScratch())
            XCTFail("Accepted changed bytes")
        } catch CloudConnectionTestError.verification {}
        let cleaned = await damaged.cleaned
        XCTAssertEqual(cleaned.count, 1)
        do {
            try await CloudConnectionTest.run(store: SampleTransport(.cleanupDenied), scratch: makeScratch())
            XCTFail("Reported success without cleanup")
        } catch CloudConnectionTestError.cleanup {}
    }

    func testCancellationStillCleansUploadedFile() async throws {
        let started = expectation(description: "Readback started")
        let client = SampleTransport(.slowRead, readStarted: started)
        let root = try makeScratch()
        let test = Task { try await CloudConnectionTest.run(store: client, scratch: root) }
        await fulfillment(of: [started], timeout: 5)
        test.cancel()
        do {
            try await test.value
            XCTFail("A cancelled test cannot succeed")
        } catch is CancellationError {}
        let cleaned = await client.cleaned
        XCTAssertEqual(cleaned.count, 1)
    }

    func testDelayedPublicationRetriesOnlyTheRead() async throws {
        let client = SampleTransport(.delayedPublication)
        try await CloudConnectionTest.run(store: client, scratch: makeScratch())
        let uploads = await client.uploads, reads = await client.reads
        XCTAssertEqual(uploads.count, 1)
        XCTAssertEqual(reads, 2)
    }

    func testWebDAVCleanupRequiresOurBytesAnExactRevisionAndAFile() async throws {
        let source = try makeScratch().appendingPathComponent("fixture")
        defer { try? FileManager.default.removeItem(at: source) }
        try Data("fixture".utf8).write(to: source)
        let client = try KoofrStore(email: "test@example.invalid", password: "fixture",
                                    cellular: false, protocolClasses: [SampleDAVProtocol.self])
        for variant in SampleDAVProtocol.Variant.allCases {
            let path = SampleDAVProtocol.path(variant)
            if variant == .overwritten {
                do {
                    try await client.upload(file: source, path: path)
                    XCTFail("A replacement response must not grant ownership")
                } catch CloudError.service {}
                continue
            }
            try await client.upload(file: source, path: path)
            do {
                try await client.removeProbe(path: path)
                XCTAssertEqual(variant, .unchanged)
            } catch {
                XCTAssertNotEqual(variant, .unchanged)
            }
        }
    }
}

/// A deterministic WebDAV stub. Even unexpected hosts are intercepted.
private final class SampleDAVProtocol: URLProtocol {
    enum Variant: Int, CaseIterable { case unchanged, changed, collection, weak, missing, list, raced, overwritten }

    static func path(_ variant: Variant) -> String {
        "c84/v1/transfer-probes/522b661d-2d70-4e14-835d-9fd00df3baf\(variant.rawValue).bin"
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canInit(with task: URLSessionTask) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        func respond(_ code: Int, _ body: String = "", tag: String? = nil) {
            let bytes = Data(body.utf8)
            var headers = ["Content-Length": String(bytes.count)]
            headers["ETag"] = tag
            let response = HTTPURLResponse(url: url, statusCode: code, httpVersion: "HTTP/1.1",
                                           headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !bytes.isEmpty { client?.urlProtocol(self, didLoad: bytes) }
            client?.urlProtocolDidFinishLoading(self)
        }
        XCTAssertTrue(url.absoluteString.hasPrefix(KoofrDAV.root.absoluteString))
        if request.httpMethod == "MKCOL" { respond(201); return }
        guard let variant = Variant.allCases.first(where: {
            url.absoluteString == KoofrDAV.root.absoluteString + Self.path($0)
        }) else { XCTFail("Unexpected file path"); respond(403); return }
        switch request.httpMethod {
        case "PUT":
            XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "*")
            respond(variant == .overwritten ? 204 : 201)
        case "PROPFIND":
            XCTAssertEqual(request.value(forHTTPHeaderField: "Depth"), "0")
            let resource = variant == .collection ? "<collection/>" : ""
            respond(207, """
            <multistatus xmlns="DAV:"><response><href>\(url.absoluteString)</href>
            <propstat><prop><resourcetype>\(resource)</resourcetype></prop>
            <status>HTTP/1.1 200 OK</status></propstat></response></multistatus>
            """)
        case "GET":
            let tag: String?
            switch variant {
            case .weak: tag = "W/\"rev\""
            case .missing: tag = nil
            case .list: tag = "\"rev\", \"other\""
            default: tag = "\"rev\""
            }
            respond(200, variant == .changed ? "changed" : "fixture", tag: tag)
        case "DELETE":
            XCTAssertTrue(variant == .unchanged || variant == .raced, "Unsafe cleanup attempted")
            XCTAssertEqual(request.value(forHTTPHeaderField: "If-Match"), "\"rev\"")
            respond(variant == .raced ? 412 : 204)
        case "HEAD":
            XCTAssertEqual(variant, .unchanged)
            respond(404)
        default: XCTFail("Unexpected WebDAV method"); respond(405)
        }
    }
}
