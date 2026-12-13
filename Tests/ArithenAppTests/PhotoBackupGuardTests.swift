import XCTest
import CalcCore
@testable import Arithen

@MainActor
final class PhotoBackupGuardTests: XCTestCase {
    private func review(_ ids: [UUID]) -> PhotoImportReview {
        let originals = ids.map { ImportedOriginal(vaultID: $0, source: .init(identifier: "fixture", modified: nil)) }
        return PhotoImportReview(imported: ids.count, requested: ids.count, originals: originals,
                                 retainedReasons: [], importError: nil)
    }

    func testProofCannotBeReplayedAfterAnotherReviewAccountOrCatalog() throws {
        let library = UUID(), connection = UUID()
        let ids = [UUID(), UUID()]
        let current = review(ids)
        XCTAssertEqual(current.originalCount, 1)
        var receipt = CloudReceipt()
        receipt.vaultID = library
        receipt.snapshotID = UUID()
        receipt.connectionID = connection
        receipt.catalogSHA256 = String(repeating: "b", count: 64)
        receipt.saved = Date()
        receipt.needsBackup = false
        receipt.itemIDs = [ids[0]]
        XCTAssertNil(PhotoBackupProof(review: current, provider: .koofr, receipt: receipt,
                                      libraryID: library, connectionID: connection))
        receipt.itemIDs = Set(ids)
        let proof = try XCTUnwrap(PhotoBackupProof(review: current, provider: .koofr, receipt: receipt,
                                                   libraryID: library, connectionID: connection))
        XCTAssertTrue(proof.matches(current, receipt: receipt, libraryID: library, connectionID: connection))
        XCTAssertFalse(proof.matches(review(ids), receipt: receipt, libraryID: library, connectionID: connection))
        XCTAssertFalse(proof.matches(current, receipt: receipt, libraryID: library, connectionID: UUID()))
        XCTAssertFalse(proof.matches(current, receipt: receipt, libraryID: UUID(), connectionID: connection))
        receipt.catalogSHA256 = String(repeating: "c", count: 64)
        XCTAssertFalse(proof.matches(current, receipt: receipt, libraryID: library, connectionID: connection))
        receipt.catalogSHA256 = proof.digest
        receipt.snapshotID = UUID()
        XCTAssertFalse(proof.matches(current, receipt: receipt, libraryID: library, connectionID: connection))
    }

    func testManualAdditionPreservesSelectionAndNeverOverridesBlock() {
        let first = UUID(), second = UUID(), existing = UUID(), blocked = UUID()
        let current = review([first, second])
        let choice = CloudBackupPolicy(selected: [existing], blocked: [blocked])
        XCTAssertEqual(current.includingOriginals(in: choice),
                       .init(selected: [first, second, existing], blocked: [blocked]))
        XCTAssertNil(current.includingOriginals(in: .init(blocked: [second])))
        XCTAssertNil(current.includingOriginals(in: .init(mode: .automatic, blocked: [first])))
        XCTAssertNil(review([]).includingOriginals(in: choice))
    }

    func testDirectRemovalRequestWithOnlyALocalCopyStopsBeforePhotoKit() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = VaultEngine(root: root)
        _ = try await engine.create(password: "synthetic recovery phrase for deletion tests")
        let items = try await engine.add(data: Data([1, 2, 3]), name: "sample.jpg", contentType: "public.jpeg")
        let item = try XCTUnwrap(items.first)
        let vault = VaultModel(engine: engine)
        vault.items = items
        vault.unlocked = true
        let current = review([item.id])
        vault.photoImportReview = current
        let defaults = UserDefaults.standard
        let key = PhotoBackupProof.preference
        let prior = defaults.object(forKey: key)
        defer {
            if let prior { defaults.set(prior, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        defaults.set(true, forKey: key)
        let result = await vault.deleteImportedOriginals(current)
        XCTAssertEqual(result, "Back up and check these items in a connected cloud account first. Originals remain in Photos.")
        XCTAssertEqual(vault.photoImportReview?.id, current.id)
        XCTAssertFalse(vault.busy)
    }
}
