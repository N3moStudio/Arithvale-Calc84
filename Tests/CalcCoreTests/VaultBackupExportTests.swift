import XCTest
@testable import CalcCore

final class VaultBackupExportTests: XCTestCase {
    private var root: URL!
    private let password = "disposable detached export password"
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    private func source() throws -> VaultRepository {
        let source = VaultRepository(root: root.appendingPathComponent("source"))
        try source.create(password: password)
        _ = try source.add(data: Data(repeating: 17, count: VaultLimits.chunkBytes + 41), name: "private-name.bin", contentType: "public.data")
        return source
    }
    private func assertNoSnapshots(file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: root.path).contains { $0.hasPrefix("snapshot-") }, file: file, line: line)
    }

    func testCapturedExportFinishesAfterEngineLockAndRestoresExactBytes() async throws {
        let engine = VaultEngine(root: root.appendingPathComponent("engine"))
        _ = try await engine.create(password: password)
        let bytes = Data(repeating: 39, count: VaultLimits.chunkBytes + 19)
        let items = try await engine.add(data: bytes, name: "original.bin", contentType: "public.data")
        let item = try XCTUnwrap(items.first)
        let authority = try await engine.backupExport()
        await engine.lock()
        do { _ = try await engine.contents(id: item.id); XCTFail("Main engine must be locked") }
        catch { XCTAssertEqual(error as? VaultError, .locked) }
        let destination = root.appendingPathComponent("detached.arithenbackup")
        try await Task.detached { try authority.write(to: destination) }.value
        let restored = VaultRepository(root: root.appendingPathComponent("restored"))
        try restored.restore(from: destination, password: password)
        XCTAssertEqual(try restored.contents(of: item.id), bytes)
        XCTAssertNil(try Data(contentsOf: destination).range(of: Data(item.name.utf8)))
        _ = try await engine.unlock(password: password)
        let original = try await engine.contents(id: item.id)
        XCTAssertEqual(original, bytes)
        try assertNoSnapshots()
    }

    func testCancellationAtEveryExportStageCleansSnapshotAndPreservesOriginal() async throws {
        let repository = try source(), item = try XCTUnwrap(repository.items.first)
        let original = try repository.contents(of: item.id)
        let authority = try repository.backupExport()
        for stage in [BackupProgress.Stage.copyingSnapshot, .checkingItems, .preparingArchive, .writingArchive] {
            let destination = root.appendingPathComponent("cancel-\(stage.rawValue).arithenbackup")
            let cancelled = await Task.detached {
                do {
                    try authority.write(to: destination) { value in
                        if value.stage == stage { withUnsafeCurrentTask { $0?.cancel() } }
                    }
                    return false
                } catch { return error is CancellationError }
            }.value
            XCTAssertTrue(cancelled, "Stage \(stage)")
            XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
            XCTAssertEqual(try repository.contents(of: item.id), original)
            try assertNoSnapshots()
        }
    }

    func testDamagedResourceCannotProduceAReadyArchive() throws {
        let repository = try source(), item = try XCTUnwrap(repository.items.first)
        let authority = try repository.backupExport()
        let resource = repository.root.appendingPathComponent(item.id.uuidString + ".enc")
        var damaged = try Data(contentsOf: resource); damaged[damaged.count / 2] ^= 1
        try damaged.write(to: resource)
        let destination = root.appendingPathComponent("bad.arithenbackup")
        XCTAssertThrowsError(try authority.write(to: destination))
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        XCTAssertEqual(try Data(contentsOf: resource), damaged)
        try assertNoSnapshots()
    }

    func testExistingDestinationIsNeverOverwrittenOrDeleted() throws {
        let repository = try source()
        let destination = root.appendingPathComponent("existing.arithenbackup")
        let bytes = Data("keep an existing file".utf8)
        try bytes.write(to: destination)
        XCTAssertThrowsError(try repository.backupExport().write(to: destination))
        XCTAssertEqual(try Data(contentsOf: destination), bytes)
        try assertNoSnapshots()
    }

    func testLockedOrChangedCommittedIndexCannotIssueExportAuthority() throws {
        let repository = try source()
        let index = repository.root.appendingPathComponent("index.enc")
        try Data("damaged committed index".utf8).write(to: index)
        XCTAssertThrowsError(try repository.backupExport())
        repository.lock()
        XCTAssertThrowsError(try repository.backupExport()) { XCTAssertEqual($0 as? VaultError, .locked) }
    }
}
