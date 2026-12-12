import Foundation
import XCTest
import CalcCore
@testable import Arithen

final class MegaStoreTests: XCTestCase {
    private func destination() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("download")
    }

    private func remainingFiles(_ target: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: target.deletingLastPathComponent().path)
    }

    func testSessionCachesAreWritableIsolatedAndCleanedOnRelease() throws {
        let first = try MegaSessionCache()
        var second: MegaSessionCache? = try MegaSessionCache()
        let secondDirectory = try XCTUnwrap(second?.directory)
        XCTAssertNotEqual(first.directory, secondDirectory)
        XCTAssertEqual(secondDirectory.deletingLastPathComponent().path, TemporaryFiles.directory.path)
        try Data([2]).write(to: secondDirectory.appendingPathComponent("temporary"))
        second = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: secondDirectory.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.directory.path))
    }

    func testPublishesOnlyTheCompleteFileAndRemovesSidecars() async throws {
        let target = try destination()
        let bytes = Data([1, 2, 3])
        try await MegaStore.receiveFile(size: bytes.count, maximum: bytes.count, to: target) { staged in
            try bytes.write(to: staged)
            try bytes.write(to: staged.appendingPathExtension("partial"))
            XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        }
        XCTAssertEqual(try remainingFiles(target), [target.lastPathComponent])
        XCTAssertEqual(try Data(contentsOf: target), bytes)
    }

    func testUploadSourceMustBeASingleRegularFile() throws {
        let file = try destination()
        try Data([1]).write(to: file)
        let link = file.appendingPathExtension("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        XCTAssertNoThrow(try MegaStore.validateUploadSource(file))
        XCTAssertThrowsError(try MegaStore.validateUploadSource(link))
        XCTAssertThrowsError(try MegaStore.validateUploadSource(file.deletingLastPathComponent()))
    }

    func testRejectsOversizedFileBeforeStartingAndRemovesShortDownload() async throws {
        let target = try destination()
        do {
            try await MegaStore.receiveFile(size: 5, maximum: 4, to: target) { _ in XCTFail("Started oversized download") }
            XCTFail("Accepted oversized download")
        } catch VaultError.limit {}
        do {
            try await MegaStore.receiveFile(size: 4, maximum: 4, to: target) { staged in
                try Data([1]).write(to: staged)
            }
            XCTFail("Published an incomplete file")
        } catch VaultError.invalidBackup {}
        XCTAssertEqual(try remainingFiles(target), [])
    }

    func testCancellationBeforePublicationCleansAllStagedBytes() async throws {
        let target = try destination()
        let download = Task {
            try await MegaStore.receiveFile(size: 2, maximum: 2, to: target) { staged in
                try Data([1, 2]).write(to: staged)
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        do {
            try await download.value
            XCTFail("Cancelled transfer published a file")
        } catch is CancellationError {}
        XCTAssertEqual(try remainingFiles(target), [])
    }

    func testNeverOverwritesOrRemovesAnotherWritersFile() async throws {
        let target = try destination()
        let original = Data([9, 8])
        do {
            try await MegaStore.receiveFile(size: 2, maximum: 2, to: target) { staged in
                try Data([1, 2]).write(to: staged)
                try original.write(to: target)
            }
            XCTFail("Replaced an existing file")
        } catch VaultError.exists {}
        do {
            try await MegaStore.receiveFile(size: 2, maximum: 2, to: target) { _ in XCTFail("Started over an existing file") }
            XCTFail("Replaced an existing file")
        } catch VaultError.exists {}
        XCTAssertEqual(try remainingFiles(target), [target.lastPathComponent])
        XCTAssertEqual(try Data(contentsOf: target), original)
    }
}
