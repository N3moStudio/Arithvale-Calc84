import XCTest
@testable import CalcCore

extension VaultRepository {
    func cloudPlanIncludingAllForTest() throws -> CloudPlan {
        try setCloudPolicy(.init(mode: .automatic), provider: .mega)
        return try cloudPlan(provider: .mega)
    }
}

final class CloudPolicyTests: XCTestCase {
    var root: URL!
    var repo: VaultRepository!
    let secret = "a disposable recovery secret"
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        repo = VaultRepository(root: root.appendingPathComponent("vault"))
        try repo.create(password: secret)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    func add(_ name: String) throws -> VaultItem { try repo.add(data: Data(name.utf8), name: name, contentType: "public.data") }
    func testDefaultManualAndProvidersAreIndependent() throws {
        let a = try add("a"), b = try add("b")
        XCTAssertEqual(CloudProvider.backupProviders, [.mega, .koofr])
        XCTAssertTrue(try repo.cloudPlan(provider: .mega).itemIDs.isEmpty)
        XCTAssertTrue(try repo.cloudPlan(provider: .koofr).itemIDs.isEmpty)
        try repo.setCloudPolicy(.init(selected: [a.id]), provider: .mega)
        try repo.setCloudPolicy(.init(selected: [b.id]), provider: .koofr)
        _ = try add("new")
        XCTAssertEqual(try repo.cloudPlan(provider: .mega).itemIDs, [a.id])
        XCTAssertEqual(try repo.cloudPlan(provider: .koofr).itemIDs, [b.id])
    }
    func testOlderPoliciesDoNotOptInKoofrOrRedirectRetiredSelectionsAndBlocks() throws {
        let a = try add("a"), b = try add("b")
        let legacy = """
        {"retired":{"mode":"automatic","selected":["\(a.id)"],"blocked":["\(b.id)"]},
         "mega":{"mode":"manual","selected":["\(b.id)"],"blocked":[]}}
        """
        var policies = try JSONDecoder().decode(CloudPreferences.self, from: Data(legacy.utf8))
        XCTAssertEqual(policies.koofr, CloudBackupPolicy())
        XCTAssertEqual(policies.mega, .init(selected: [b.id]))
        XCTAssertEqual(policies[.mega].itemIDs(in: repo.items), [b.id])
        XCTAssertTrue(policies[.koofr].itemIDs(in: repo.items).isEmpty)
        policies[.koofr] = .init(mode: .automatic, blocked: [a.id])
        XCTAssertEqual(policies[.koofr].itemIDs(in: repo.items), [b.id])
        let saved = try JSONEncoder().encode(policies)
        XCTAssertEqual(try JSONDecoder().decode(CloudPreferences.self, from: saved), policies)
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any]).keys
        XCTAssertEqual(Set(keys), ["mega", "koofr"])
        var invalid = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(legacy.utf8)) as? [String: Any])
        invalid["koofr"] = NSNull()
        XCTAssertThrowsError(try JSONDecoder().decode(CloudPreferences.self, from: JSONSerialization.data(withJSONObject: invalid)))
    }
    func testOnlySupportedProvidersCanBeSelectedOrDecoded() throws {
        XCTAssertEqual(CloudProvider.allCases, [.mega, .koofr])
        XCTAssertEqual(CloudProvider.backupProviders, CloudProvider.allCases)
        XCTAssertThrowsError(try JSONDecoder().decode(CloudProvider.self, from: Data(#""retired""#.utf8)))
        // Reject broken policies for known providers even when old keys exist.
        let invalid = Data(#"{"mega":null,"retired":{"mode":"automatic","selected":[],"blocked":[]}}"#.utf8)
        XCTAssertThrowsError(try JSONDecoder().decode(CloudPreferences.self, from: invalid))
    }
    func testBlockedOverridesBothModesAndExcludesAllRelatedResources() throws {
        let a = try add("allowed"), b = try add("blocked"), thumb = try add("private thumbnail"), video = try add("private live video")
        try repo.associate(primary: b.id, companion: video.id, thumbnail: thumb.id)
        for mode in [CloudBackupPolicy.Mode.manual, .automatic] {
            try repo.setCloudPolicy(.init(mode: mode, selected: [a.id, b.id], blocked: [b.id]), provider: .mega)
            let plan = try repo.cloudPlan(provider: .mega)
            XCTAssertEqual(plan.itemIDs, [a.id])
            XCTAssertEqual(Set(plan.snapshot.records.map(\.id)), [a.id])
            XCTAssertEqual(Set(plan.sources.keys), [a.id])
            let archive = root.appendingPathComponent(UUID().uuidString + ".c84backup")
            try CloudBackup.assemble(plan.snapshot, objects: plan.sources, to: archive)
            let restored = VaultRepository(root: root.appendingPathComponent(UUID().uuidString))
            try restored.restore(from: archive, password: secret)
            XCTAssertEqual(restored.items.map(\.id), [a.id], "Encrypted index must not contain blocked metadata")
            XCTAssertEqual(try restored.cloudPreferences(), .init(), "Cloud restore must not re-enable upload")
            XCTAssertEqual(try restored.credential().key, try repo.credential().key)
        }
        XCTAssertEqual(repo.items.count, 4, "Projection must not change local files")
    }
    func testAutomaticIncludesNewItemsButSkipsRecentlyDeleted() throws {
        let a = try add("deleted"), b = try add("kept")
        try repo.update(id: a.id, deleted: true)
        try repo.setCloudPolicy(.init(mode: .automatic), provider: .mega)
        let c = try add("new")
        XCTAssertEqual(try repo.cloudPlan(provider: .mega).itemIDs, [b.id, c.id])
    }
    func testAutomaticPlanReusesCompletedRevisionAcrossUnlockAndUnrelatedChanges() throws {
        let included = try add("included"), excluded = try add("excluded")
        try repo.setCloudPolicy(.init(mode: .automatic, blocked: [excluded.id]), provider: .mega)
        let plan = try XCTUnwrap(repo.automaticCloudPlan(provider: .mega, receipt: nil))
        var receipt = completedReceipt(for: plan)
        receipt.needsBackup = true

        try repo.update(id: excluded.id, favorite: true)
        try repo.setCloudPolicy(.init(selected: [excluded.id]), provider: .koofr)
        repo.lock()
        try repo.unlock(password: secret)
        let persisted = try JSONDecoder().decode(CloudReceipt.self, from: JSONEncoder().encode(receipt))
        XCTAssertNil(try repo.automaticCloudPlan(provider: .mega, receipt: persisted))

        // Manual backup and forced recheck still prepare the upload.
        let manual = try repo.cloudPlan(provider: .mega)
        XCTAssertEqual(manual.revision, plan.revision)
        XCTAssertNotEqual(manual.snapshot.id, plan.snapshot.id)
        XCTAssertEqual(manual.itemIDs, [included.id])

        try repo.setCloudPolicy(.init(mode: .automatic, blocked: [excluded.id]), provider: .koofr)
        let otherProvider = try XCTUnwrap(repo.automaticCloudPlan(provider: .koofr, receipt: persisted))
        XCTAssertEqual(otherProvider.itemIDs, manual.itemIDs)
        XCTAssertNotEqual(otherProvider.revision, plan.revision)
    }
    func testAutomaticPlanDetectsCommittedChangesWithAnOldCleanReceipt() throws {
        let first = try add("first")
        try repo.setCloudPolicy(.init(mode: .automatic), provider: .mega)
        let original = try repo.cloudPlan(provider: .mega)

        try repo.update(id: first.id, favorite: true)
        let edited = try XCTUnwrap(repo.automaticCloudPlan(provider: .mega, receipt: completedReceipt(for: original)))
        XCTAssertEqual(edited.itemIDs, original.itemIDs)
        XCTAssertNotEqual(edited.revision, original.revision)

        let second = try add("second")
        let imported = try XCTUnwrap(repo.automaticCloudPlan(provider: .mega, receipt: completedReceipt(for: edited)))
        XCTAssertEqual(imported.itemIDs, [first.id, second.id])
        try repo.setCloudPolicy(.init(mode: .automatic, blocked: [first.id]), provider: .mega)
        let reduced = try XCTUnwrap(repo.automaticCloudPlan(provider: .mega, receipt: completedReceipt(for: imported)))
        XCTAssertEqual(reduced.itemIDs, [second.id])
    }
    func testAutomaticPlanRequiresReceiptRevisionAndSkipsResourcePreparationOnMatch() throws {
        let item = try add("item")
        try repo.setCloudPolicy(.init(mode: .automatic), provider: .mega)
        let plan = try repo.cloudPlan(provider: .mega)
        let receipt = completedReceipt(for: plan)
        var legacyJSON = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(receipt)) as? [String: Any])
        legacyJSON.removeValue(forKey: "revision")
        let legacy = try JSONDecoder().decode(CloudReceipt.self, from: JSONSerialization.data(withJSONObject: legacyJSON))
        XCTAssertNil(legacy.revision)
        XCTAssertNotNil(try repo.automaticCloudPlan(provider: .mega, receipt: legacy))

        try FileManager.default.removeItem(at: XCTUnwrap(plan.sources[item.id]))
        XCTAssertNil(try repo.automaticCloudPlan(provider: .mega, receipt: receipt))
        XCTAssertThrowsError(try repo.cloudPlan(provider: .mega))
    }
    private func completedReceipt(for plan: CloudPlan) -> CloudReceipt {
        var receipt = CloudReceipt()
        receipt.vaultID = plan.snapshot.vaultID
        receipt.snapshotID = plan.snapshot.id
        receipt.saved = plan.snapshot.created
        receipt.needsBackup = false
        receipt.revision = plan.revision
        return receipt
    }
    func testSelectionAndBlocksSurviveUnlockAndFullBackup() throws {
        let a = try add("a"), b = try add("b")
        let policy = CloudBackupPolicy(mode: .automatic, selected: [a.id], blocked: [b.id])
        let koofr = CloudBackupPolicy(selected: [b.id], blocked: [a.id])
        try repo.setCloudPolicy(policy, provider: .mega)
        try repo.setCloudPolicy(koofr, provider: .koofr)
        repo.lock(); try repo.unlock(password: secret)
        XCTAssertEqual(try repo.cloudPreferences()[.mega], policy)
        XCTAssertEqual(try repo.cloudPreferences()[.koofr], koofr)
        let archive = root.appendingPathComponent("full.c84backup")
        try repo.exportBackup(to: archive)
        let restored = VaultRepository(root: root.appendingPathComponent("restored"))
        try restored.restore(from: archive, password: secret)
        XCTAssertEqual(restored.items.count, 2)
        XCTAssertEqual(try restored.cloudPreferences()[.mega], policy)
        XCTAssertEqual(try restored.cloudPreferences()[.koofr], koofr)
        try repo.remove(id: b.id)
        repo.lock(); try repo.unlock(password: secret)
        XCTAssertTrue(try repo.cloudPreferences()[.mega].blocked.isEmpty)
        XCTAssertEqual(try repo.cloudPreferences()[.koofr], .init(blocked: [a.id]))
    }
    func testLegacyManifestAndInvalidPoliciesFailClosed() throws {
        let legacy = try JSONDecoder().decode(VaultManifest.self, from: Data(#"{"version":2,"items":[]}"#.utf8))
        XCTAssertNil(legacy.cloudPreferences)
        XCTAssertThrowsError(try repo.setCloudPolicy(.init(selected: [UUID()]), provider: .mega))
        XCTAssertTrue(try repo.cloudPlan(provider: .mega).itemIDs.isEmpty)
        XCTAssertThrowsError(try JSONDecoder().decode(CloudBackupPolicy.self, from: Data(#"{"mode":"unknown","selected":[],"blocked":[]}"#.utf8)))
    }
    func testSharedExcludedResourcesRejectPlan() throws {
        let a = try add("allowed"), b = try add("denied"), thumb = try add("shared")
        try repo.associate(primary: a.id, companion: nil, thumbnail: thumb.id)
        try repo.associate(primary: b.id, companion: nil, thumbnail: thumb.id)
        try repo.setCloudPolicy(.init(selected: [a.id], blocked: [b.id]), provider: .mega)
        XCTAssertThrowsError(try repo.cloudPlan(provider: .mega))
    }
}
