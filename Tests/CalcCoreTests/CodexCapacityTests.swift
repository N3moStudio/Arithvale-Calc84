import Foundation
import XCTest
@testable import CalcCore

final class CodexCapacityTests: XCTestCase {
    func testStreamedVaultCapacity() throws {
        let mode = ProcessInfo.processInfo.environment["ARITHEN_CAPACITY_QA"]
        guard mode == "1" || mode == "bounded" else { throw XCTSkip("Opt-in disk benchmark") }
        func report(_ line: String) { FileHandle.standardError.write(Data((line + "\n").utf8)) }
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        func sparseFile(bytes: Int, name: String) throws -> URL {
            let url = root.appendingPathComponent(name)
            XCTAssertTrue(fm.createFile(atPath: url.path, contents: nil))
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.truncate(atOffset: UInt64(bytes))
            try handle.seek(toOffset: UInt64(bytes - 8))
            var marker = UInt64(bytes).bigEndian
            try withUnsafeBytes(of: &marker) { try handle.write(contentsOf: Data($0)) }
            try handle.synchronize()
            return url
        }
        let gib = 1024 * 1024 * 1024
        let repo = VaultRepository(root: root.appendingPathComponent("vault"))
        let password = "disposable capacity benchmark"
        try repo.create(password: password)
        let oversized = try sparseFile(bytes: VaultLimits.fileBytes + 1, name: "oversized.bin")
        XCTAssertThrowsError(try repo.add(file: oversized, name: "oversized", contentType: "public.data")) { error in
            guard case VaultError.limit = error else { return XCTFail(String(describing: error)) }
        }
        XCTAssertTrue(repo.items.isEmpty)
        try fm.removeItem(at: oversized)
        var stored = 0
        let sizes = mode == "bounded" ? [gib / 2, gib] : [gib / 2, gib, 5 * gib, 16 * gib, 24 * gib, 20 * gib]
        for size in sizes {
            // Allow room for output/materialization plus six GiB for the runner.
            let available = try XCTUnwrap((fm.attributesOfFileSystem(forPath: root.path)[.systemFreeSize] as? NSNumber)?.int64Value)
            guard available >= Int64(2 * size + 6 * gib) else {
                report("MEDIA_QA storageStop freeBytes=\(available) nextBytes=\(size)")
                break
            }
            let source = try sparseFile(bytes: size, name: "stage-\(size).bin")
            defer { try? fm.removeItem(at: source) }
            report("MEDIA_QA startingBytes=\(size) freeBytes=\(available)")
            let start = ProcessInfo.processInfo.systemUptime
            let item = try repo.add(file: source, name: "stage-\(size)", contentType: "public.data")
            let added = ProcessInfo.processInfo.systemUptime - start
            let exported = root.appendingPathComponent("verified.bin")
            try repo.materialize(id: item.id, to: exported)
            XCTAssertEqual(try BackupCopy.digest(source), try BackupCopy.digest(exported))
            try fm.removeItem(at: exported)
            stored += size
            repo.lock()
            try repo.unlock(password: password)
            XCTAssertEqual(repo.items.reduce(0) { $0 + $1.byteCount }, stored)
            report("MEDIA_QA streamedBytes=\(size) vaultBytes=\(stored) committedSeconds=\(added) freeBefore=\(available) reopened=true comparedAllBytes=true")
        }
        XCTAssertGreaterThanOrEqual(stored, gib / 2)
    }
}
