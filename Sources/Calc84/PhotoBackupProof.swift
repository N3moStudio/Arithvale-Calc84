#if os(iOS)
import Foundation
import CalcCore

/// Short-lived evidence, created only by a full cloud readback while the
/// import review is open. Closing the review or locking discards the proof.
struct PhotoBackupProof {
    static let preference = "requireCloudCopyBeforePhotoDeletion"
    let reviewID: UUID
    let provider: CloudProvider
    let connectionID: UUID
    let libraryID: UUID
    let snapshotID: UUID
    let digest: String
    let ids: Set<UUID>

    init?(review: PhotoImportReview, provider: CloudProvider, receipt: CloudReceipt,
          libraryID: UUID?, connectionID: UUID?) {
        guard let libraryID, let connectionID, let snapshot = receipt.snapshotID,
              let digest = receipt.catalogSHA256,
              BackupHealth.permitsRemoval(ids: review.originalIDs, receipt: receipt,
                                          libraryID: libraryID, connectionID: connectionID) else { return nil }
        self.reviewID = review.id
        self.provider = provider
        self.connectionID = connectionID
        self.libraryID = libraryID
        self.snapshotID = snapshot
        self.digest = digest
        self.ids = review.originalIDs
    }

    func matches(_ review: PhotoImportReview, receipt: CloudReceipt?, libraryID: UUID?, connectionID: UUID?) -> Bool {
        guard self.libraryID == libraryID, self.connectionID == connectionID,
              reviewID == review.id, ids == review.originalIDs,
              receipt?.snapshotID == snapshotID, receipt?.catalogSHA256 == digest else { return false }
        return BackupHealth.permitsRemoval(ids: ids, receipt: receipt, libraryID: libraryID, connectionID: connectionID)
    }
}

extension PhotoImportReview {
    var originalIDs: Set<UUID> { Set(originals.map(\.vaultID)) }

    /// Never remove a block. Manual mode may expand only after confirmation.
    func includingOriginals(in current: CloudBackupPolicy) -> CloudBackupPolicy? {
        let ids = originalIDs
        guard !ids.isEmpty, ids.isDisjoint(with: current.blocked) else { return nil }
        var policy = current
        if policy.mode == .manual { policy.selected.formUnion(ids) }
        return policy
    }
}

extension VaultModel {
    func recordVerifiedPhotoBackup(provider: CloudProvider, receipt: CloudReceipt) {
        guard unlocked, cloud.backupConnections.contains(provider), let review = photoImportReview,
              let proof = PhotoBackupProof(review: review, provider: provider, receipt: receipt,
                                            libraryID: cloud.libraryID, connectionID: cloud.connectionIDs[provider])
        else { return }
        photoImportReview?.backupProof = proof
    }

    func checkedDestination(for review: PhotoImportReview) -> CloudProvider? {
        guard unlocked, let current = photoImportReview, let proof = current.backupProof,
              cloud.backupConnections.contains(proof.provider),
              proof.matches(review, receipt: cloud.receipt(for: proof.provider),
                            libraryID: cloud.libraryID, connectionID: cloud.connectionIDs[proof.provider]),
              proof.ids.isSubset(of: cloudPreferences[proof.provider].itemIDs(in: items))
        else { return nil }
        return proof.provider
    }

    func backUpBeforeRemovingOriginals(_ review: PhotoImportReview, destination: CloudUploadDestination) async -> String? {
        let provider = destination.provider
        cloud.refresh()
        guard unlocked, !busy, photoImportReview?.id == review.id,
              cloud.backupConnections.contains(provider), cloud.destinationForReview(provider) == destination,
              let policy = review.includingOriginals(in: cloudPreferences[provider]),
              review.originalIDs.isSubset(of: policy.itemIDs(in: items))
        else { return "Review this account and the upload choices again. Originals remain in Photos." }
        photoImportReview?.backupProof = nil
        if policy != cloudPreferences[provider] {
            guard await saveCloudPolicy(policy, provider: provider) else {
                return "Could not update the selection. Originals remain in Photos."
            }
        }
        guard unlocked, !busy, photoImportReview?.id == review.id, !Task.isCancelled,
              cloud.backupConnections.contains(provider), cloud.destinationForReview(provider) == destination
        else { return "The connection changed. Originals remain in Photos." }
        cloud.backup(vault: self, only: provider, verifyAll: true)
        return nil
    }
}
#endif
