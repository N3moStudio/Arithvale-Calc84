import XCTest
import Security
import CalcCore
@testable import Arithen

@MainActor
final class FilesImportModelTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func settle(_ working: () -> Bool) async throws {
        for _ in 0..<400 {
            if !working() { return }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTFail("Files import did not finish")
    }

    func testMixedReceiptReportsFirstFailureAndKeepsSuccessfulFiles() async throws {
        let service = "studio.n3mo.calc84.receipt-test.\(UUID().uuidString)"
        defer {
            let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service, kSecAttrAccount as String: "inbox"]
            SecItemDelete(query as CFDictionary)
        }
        let inbox = root.appendingPathComponent("inbox")
        let model = SharedFilesModel(inboxRoot: inbox, keychainService: service)
        let earlier = root.appendingPathComponent("Earlier.txt")
        let missing = root.appendingPathComponent("Missing.txt")
        let accepted = root.appendingPathComponent("Accepted.txt")
        let earlierBytes = Data("Already waiting in the inbox".utf8)
        let acceptedBytes = Data("Successful selection after the missing file".utf8)
        try earlierBytes.write(to: earlier)
        try acceptedBytes.write(to: accepted)

        model.receive(earlier)
        try await settle { model.working }
        XCTAssertEqual(model.entries.map(\.name), [earlier.lastPathComponent])
        XCTAssertNil(model.error)

        model.receive([BackupSelection(missing), BackupSelection(accepted)])
        try await settle { model.working }
        XCTAssertEqual(Set(model.entries.map(\.name)), [earlier.lastPathComponent, accepted.lastPathComponent])
        XCTAssertTrue(try XCTUnwrap(model.error).contains(missing.lastPathComponent))
        XCTAssertEqual(try Data(contentsOf: earlier), earlierBytes)
        XCTAssertEqual(try Data(contentsOf: accepted), acceptedBytes)
    }

    func testBackupCopyIsAcceptedBeforeOrAfterSheetCloses() async throws {
        let source = VaultRepository(root: root.appendingPathComponent("library"))
        try source.create(password: "disposable picker ordering key")
        _ = try source.add(data: Data("Backup selection".utf8), name: "sample.txt", contentType: "public.plain-text")
        let original = root.appendingPathComponent("Sample.arithenbackup")
        try source.exportBackup(to: original)
        let bytes = try Data(contentsOf: original)

        for closesFirst in [false, true] {
            let input = BackupInputModel()
            input.choose(.file)
            let request = try XCTUnwrap(input.request)
            func closeSheet() {
                input.isChoosing = false
                input.fileSheetClosed()
            }
            if closesFirst { closeSheet() }
            input.pickedCopy(BackupSelection(original), for: request)
            if !closesFirst { closeSheet() }
            try await settle { input.working }

            let staged = try XCTUnwrap(input.backup)
            XCTAssertNil(input.notice)
            XCTAssertNil(input.request)
            XCTAssertNotEqual(staged.url, original)
            XCTAssertEqual(try Data(contentsOf: staged.url), bytes)
            XCTAssertEqual(try Data(contentsOf: original), bytes)
        }
    }

    func testSupersededBackupCopyCannotConsumeNewRequest() throws {
        let input = BackupInputModel()
        input.choose(.file)
        let old = try XCTUnwrap(input.request)
        input.isChoosing = false
        input.fileSheetClosed()
        input.choose(.file)
        let current = try XCTUnwrap(input.request)
        let obsolete = BackupSelection(root.appendingPathComponent("Obsolete.arithenbackup"))

        input.pickedCopy(obsolete, for: old)
        XCTAssertEqual(input.request?.id, current.id)
        XCTAssertTrue(input.isChoosing)
        XCTAssertNil(input.backup)
        input.pickedCopy(nil, for: current)
        XCTAssertFalse(input.isChoosing)
        XCTAssertNil(input.request)
        XCTAssertNil(input.backup)
    }
}
