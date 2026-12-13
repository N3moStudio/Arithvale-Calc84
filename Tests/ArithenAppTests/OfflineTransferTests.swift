import XCTest
import CalcCore
@testable import Arithen

/// Copies the actual outgoing file to a separate directory as a stand-in for
/// AirDrop delivery. Native device discovery and acceptance need two phones.
@MainActor
final class OfflineTransferTests: XCTestCase {
    private var root: URL!
    private let secret = VaultCode.generateRecovery()
    private let original = Data("Only the encrypted version of this text may be handed off.".utf8)

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    private func sender() async throws -> VaultModel {
        let engine = VaultEngine(root: root.appendingPathComponent("sender"))
        _ = try await engine.create(password: secret)
        let items = try await engine.add(data: original, name: "PrivateOriginal.txt", contentType: "public.plain-text")
        let keep = try XCTUnwrap(items.first)
        try await engine.setCloudPolicy(.init(blocked: [keep.id]), provider: .mega)
        let all = try await engine.add(data: Data([1, 2, 3]), name: "trash.bin", contentType: "public.data")
        let trash = try XCTUnwrap(all.first { $0.name == "trash.bin" })
        let vault = VaultModel(engine: engine)
        vault.items = try await engine.update(id: trash.id, deleted: true)
        vault.unlocked = true
        return vault
    }

    private func waitUntil(_ done: () -> Bool) async throws {
        for _ in 0..<600 {
            if done() { return }
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        XCTFail("The transfer did not settle")
    }

    private func receive(from vault: VaultModel) async throws -> URL {
        let transfer = OfflineTransferModel()
        let digestBefore = UserDefaults.standard.string(forKey: "lastBackupDigest")
        let dateBefore = UserDefaults.standard.double(forKey: "lastEncryptedExport")
        transfer.prepare(vault: vault)
        XCTAssertTrue(vault.busy)
        try await waitUntil { !vault.busy }
        let request = try XCTUnwrap(transfer.request, transfer.notice ?? "No encrypted file")
        let source = request.archive.url
        XCTAssertEqual(source.pathExtension, "arithenbackup")
        let data = try Data(contentsOf: source)
        XCTAssertNil(data.range(of: original))
        XCTAssertNil(data.range(of: Data(secret.utf8)))
        XCTAssertNil(data.range(of: Data("PrivateOriginal.txt".utf8)))
        let received = root.appendingPathComponent(source.lastPathComponent)
        try FileManager.default.copyItem(at: source, to: received)
        try BackupCopy.verify(received, expected: request.archive.digest)
        transfer.finish(request.id, completed: true)
        XCTAssertNil(transfer.request)
        XCTAssertFalse(FileManager.default.fileExists(atPath: source.path))
        XCTAssertEqual(UserDefaults.standard.string(forKey: "lastBackupDigest"), digestBefore)
        XCTAssertEqual(UserDefaults.standard.double(forKey: "lastEncryptedExport"), dateBefore)
        XCTAssertNil(vault.pendingBackup)
        return received
    }

    func testFullTransferIntoFreshLibraryKeepsTrashAndProviderBlocks() async throws {
        let vault = try await sender()
        let received = try await receive(from: vault)
        let next = VaultEngine(root: root.appendingPathComponent("new"))
        let newKey = VaultCode.generateRecovery()
        let restored = try await next.initializeFromBackups([.init(url: received, recovery: secret)], recovery: newKey)
        XCTAssertNotNil(restored.first { $0.name == "trash.bin" }?.deletedAt)
        let item = try XCTUnwrap(restored.first { $0.name == "PrivateOriginal.txt" })
        let data = try await next.contents(id: item.id)
        XCTAssertEqual(data, original)
        let policies = try await next.cloudPreferences()
        XCTAssertTrue(policies.mega.blocked.contains(item.id))
        await next.lock()
        let unlocked = try await next.unlock(password: newKey)
        XCTAssertEqual(unlocked.count, 2)
        let senderID = try XCTUnwrap(vault.items.first { $0.name == "PrivateOriginal.txt" }?.id)
        let source = try await vault.engine.contents(id: senderID)
        XCTAssertEqual(source, original)
    }

    func testReceiveIntoExistingLibraryUsesReviewAndImportsOnlyActiveItems() async throws {
        let vault = try await sender()
        let received = try await receive(from: vault)
        let next = VaultEngine(root: root.appendingPathComponent("existing"))
        let currentKey = VaultCode.generateRecovery()
        _ = try await next.create(password: currentKey)
        _ = try await next.add(data: Data([9]), name: "local.bin", contentType: "public.data")
        let input = BackupInputModel()
        input.prepare(received)
        try await waitUntil { !input.working }
        let review = BackupReviewModel()
        defer { review.clear() }
        review.prepare(try XCTUnwrap(input.backup), key: secret)
        try await waitUntil { !review.working }
        XCTAssertEqual(review.items.map(\.name), ["PrivateOriginal.txt"])
        let credential = try XCTUnwrap(review.credential)
        let result = try await next.importBackup(from: review.root, credential: credential,
                                                 selected: Set(review.items.map(\.id)))
        XCTAssertEqual(result.added, 1)
        await next.lock()
        let existing = try await next.unlock(password: currentKey)
        XCTAssertEqual(Set(existing.map(\.name)), ["local.bin", "PrivateOriginal.txt"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: received.path))
    }

    func testCancelLockAndStaleShareCallbackCannotExposeOrDiscardAnotherArchive() async throws {
        let vault = try await sender()
        let transfer = OfflineTransferModel()
        transfer.prepare(vault: vault)
        transfer.cancel()
        try await waitUntil { !vault.busy }
        XCTAssertNil(transfer.request)
        transfer.prepare(vault: vault)
        try await waitUntil { !vault.busy }
        let first = try XCTUnwrap(transfer.request)
        transfer.finish(first.id, completed: false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.archive.url.path))
        transfer.prepare(vault: vault)
        try await waitUntil { !vault.busy }
        let second = try XCTUnwrap(transfer.request)
        transfer.finish(first.id, completed: true)
        XCTAssertEqual(transfer.request?.id, second.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.archive.url.path))
        vault.lock()
        XCTAssertNil(transfer.request)
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.archive.url.path))
        transfer.prepare(vault: vault)
        XCTAssertFalse(vault.busy)
        XCTAssertNil(transfer.request)
    }
}
