import XCTest
@testable import CalcCore

private actor MemoryCloud: CloudStore {
    var files: [String: Data] = [:]
    var uploaded: [String] = []
    var downloaded: [String] = []
    var readErrors: [String: [CloudError]] = [:]
    var reportedSizes: [String: Int] = [:]
    var failAfter: Int?
    var corruptDownload = false
    func configure(failAfter: Int? = nil, corruptDownload: Bool = false) {
        self.failAfter = failAfter; self.corruptDownload = corruptDownload
    }
    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage {
        let paths = Array(files.keys.filter { $0.hasPrefix(prefix) && $0 > (after ?? "") }.sorted().prefix(limit))
        return CloudListingPage(paths: paths, next: paths.count == limit ? paths.last : nil)
    }
    func size(path: String) async throws -> Int? { reportedSizes[path] ?? files[path]?.count }
    func simulateSize(_ size: Int, at path: String) { reportedSizes[path] = size }
    func replace(_ path: String, with data: Data?) { files[path] = data }
    func failReads(_ path: String, errors: [CloudError]) { readErrors[path] = errors }
    func upload(file: URL, path: String) async throws {
        if let failAfter, uploaded.count >= failAfter { throw CloudError.retry }
        files[path] = try Data(contentsOf: file); uploaded.append(path)
    }
    func download(path: String, to: URL, maximum: Int) async throws {
        downloaded.append(path)
        guard var bytes = files[path], bytes.count <= maximum else { throw CloudError.missing }
        if var errors = readErrors[path], !errors.isEmpty {
            let error = errors.removeFirst()
            readErrors[path] = errors
            try bytes.prefix(1).write(to: to, options: .withoutOverwriting)
            throw error
        }
        if corruptDownload, !bytes.isEmpty { bytes[0] ^= 1 }
        try bytes.write(to: to, options: .withoutOverwriting)
    }
    func uploads() -> [String] { uploaded }
    func raw(_ path: String) -> Data? { files[path] }
}

final class CloudBackupTests: XCTestCase {
    var root: URL!
    let password = "four long words recovery secret"
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    func library(_ name: String = "vault") throws -> VaultRepository {
        let repo = VaultRepository(root: root.appendingPathComponent(name)); try repo.create(password: password); return repo
    }
    func testCloudRoundTripRestoresOriginalBytesDatesAndLivePhotoRelations() async throws {
        let repo = try library()
        let captured = Date(timeIntervalSince1970: 1590000000)
        let item = try repo.add(data: Data("original photo bytes".utf8), name: "private original.heic", contentType: "public.heic", details: .init(captured: captured))
        let companion = try repo.add(data: Data("paired video".utf8), name: "video.mov", contentType: "com.apple.quicktime-movie")
        let thumbnail = try repo.add(data: Data("private thumbnail".utf8), name: "thumb.jpg", contentType: "public.jpeg")
        try repo.associate(primary: item.id, companion: companion.id, thumbnail: thumbnail.id)
        try repo.update(id: item.id, favorite: true, album: "secret album")
        let plan = try repo.cloudPlanIncludingAllForTest(); let store = MemoryCloud()
        let catalogSHA256 = try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
        let rawCatalog = await store.raw(plan.snapshot.path)
        let catalog = try XCTUnwrap(rawCatalog)
        let catalogFile = root.appendingPathComponent("uploaded.c84cloud")
        try catalog.write(to: catalogFile)
        XCTAssertEqual(catalogSHA256, try CloudBackup.hash(catalogFile))
        XCTAssertNil(catalog.range(of: Data("private original".utf8)))
        XCTAssertNil(catalog.range(of: Data("secret album".utf8)))
        XCTAssertNil(catalog.range(of: Data(password.utf8)))
        let snapshot = try CloudSnapshot.decode(catalog)
        XCTAssertEqual(try VaultRepository.validateCloudRecovery(snapshot, password: password), 1)
        let archive = root.appendingPathComponent("cloud.c84backup")
        try await CloudTransfer.download(snapshot, store: store, scratch: root, destination: archive, progress: { _ in })
        repo.lock(); try FileManager.default.removeItem(at: repo.root)
        let restored = VaultRepository(root: root.appendingPathComponent("restored"))
        try restored.restore(from: archive, password: password)
        let recovered = try XCTUnwrap(restored.items.first(where: { $0.id == item.id }))
        XCTAssertEqual(recovered.captured, captured); XCTAssertEqual(recovered.album, "secret album")
        XCTAssertEqual(recovered.favorite, true); XCTAssertEqual(recovered.companionID, companion.id)
        XCTAssertEqual(recovered.thumbnailID, thumbnail.id)
        XCTAssertEqual(try restored.contents(of: item.id), Data("original photo bytes".utf8))
    }
    func testInterruptedUploadNeverPublishesRecoveryCatalog() async throws {
        let repo = try library()
        try repo.add(data: Data([1, 2]), name: "a", contentType: "public.data")
        try repo.add(data: Data([3, 4]), name: "b", contentType: "public.data")
        let plan = try repo.cloudPlanIncludingAllForTest(); let store = MemoryCloud()
        await store.configure(failAfter: 1)
        do { try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in }); XCTFail("Must fail") } catch {}
        let missing = await store.raw(plan.snapshot.path); XCTAssertNil(missing)
        await store.configure()
        try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
        let paths = await store.uploads()
        XCTAssertEqual(paths.filter { $0.contains("/objects/") }.count, 2, "Resume should reuse the first object")
        XCTAssertEqual(paths.last, plan.snapshot.path)
    }
    func testLargeTransferResumesAcrossPlansAndRejectsCorruptParts() async throws {
        let repo = try library()
        let bytes = Data(repeating: 0x9d, count: 2 * CloudTransfer.partBytes + 511)
        let large = try repo.add(data: bytes, name: "movie.mov", contentType: "com.apple.quicktime-movie")
        let plan = try repo.cloudPlanIncludingAllForTest()
        let store = MemoryCloud()
        await store.configure(failAfter: 1)
        do {
            try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
            XCTFail("Interrupted transfer published a catalog")
        } catch CloudError.retry {}
        let initial = await store.uploads()
        XCTAssertEqual(initial.count, 1)
        XCTAssertTrue(initial[0].hasSuffix(".part-0"))
        await store.configure()
        let retry = try repo.cloudPlanIncludingAllForTest()
        try await CloudTransfer.upload(retry, store: store, scratch: root, progress: { _ in })
        let paths = await store.uploads()
        XCTAssertEqual(paths.filter { $0 == initial[0] }.count, 1)
        XCTAssertEqual(paths.count, 4)
        let catalog = await store.raw(retry.snapshot.path)
        let snapshot = try CloudSnapshot.decode(XCTUnwrap(catalog))
        XCTAssertEqual(snapshot.version, 3)
        XCTAssertEqual(snapshot.segmentedIDs, [large.id])
        XCTAssertEqual(try VaultRepository.validateCloudRecovery(snapshot, password: password), 1)
        let copy = root.appendingPathComponent("restored.arithenbackup")
        try await CloudTransfer.download(snapshot, store: store, scratch: root, destination: copy, progress: { _ in })
        let restored = VaultRepository(root: root.appendingPathComponent("reopened"))
        try restored.restore(from: copy, password: password)
        XCTAssertEqual(try restored.contents(of: large.id), bytes)
        let part = await store.raw(paths[1])
        var damaged = try XCTUnwrap(part)
        damaged[0] ^= 1
        await store.replace(paths[1], with: damaged)
        let invalid = root.appendingPathComponent("bad")
        do {
            try await CloudTransfer.downloadObject(snapshot.records[0], snapshot: snapshot, store: store, to: invalid)
            XCTFail("A modified part must not be restored")
        } catch VaultError.invalidBackup {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: invalid.path))
        var wrong = snapshot
        wrong.segmentedIDs = [UUID()]
        XCTAssertThrowsError(try wrong.validate())

        // A receipt for an older whole object cannot skip checking the parts.
        let record = snapshot.records[0]
        let repair = try repo.cloudPlanIncludingAllForTest()
        try await CloudTransfer.upload(repair, store: store, scratch: root,
            previouslyVerified: [record.filename], progress: { _ in })
        let repaired = await store.raw(paths[1])
        XCTAssertTrue(repaired == part)

        // A newly visible, damaged full-size file must also be checked.
        let full = snapshot.objectPath(record)
        await store.replace(full, with: Data(repeating: 0, count: record.bytes))
        let again = try repo.cloudPlanIncludingAllForTest()
        try await CloudTransfer.upload(again, store: store, scratch: root,
            previouslyVerified: [record.partsReceipt], progress: { _ in })
        let fixed = await store.raw(full)
        XCTAssertTrue(fixed == (try Data(contentsOf: XCTUnwrap(again.sources[record.id]))))
    }
    func testInsufficientTransferWorkspaceStopsBeforeWriting() async throws {
        let repo = try library()
        try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let plan = try repo.cloudPlanIncludingAllForTest(), store = MemoryCloud()
        do {
            try await CloudTransfer.upload(plan, store: store, scratch: root, requireSpace: { bytes in
                XCTAssertGreaterThanOrEqual(bytes, Int64(2 * CloudTransfer.partBytes))
                throw VaultError.limit
            }, progress: { _ in })
            XCTFail("Cloud upload must respect the device space check")
        } catch VaultError.limit {}
        let paths = await store.uploads()
        XCTAssertTrue(paths.isEmpty)
    }
    func testDelayedVisibilityRetriesReadOnlyAndRemovesPartialFile() async throws {
        let repo = try library()
        try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let plan = try repo.cloudPlanIncludingAllForTest(), store = MemoryCloud()
        let path = plan.snapshot.objectPath(plan.snapshot.records[0])
        await store.failReads(path, errors: [.missing])
        try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
        let writes = await store.uploads(), reads = await store.downloaded
        XCTAssertEqual(writes, [path, plan.snapshot.path])
        XCTAssertEqual(reads, [path, path, plan.snapshot.path])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["vault"])
    }
    func testCatalogRetryIsBoundedAndReplayingPlanDoesNotRewriteCatalog() async throws {
        let repo = try library()
        try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let plan = try repo.cloudPlanIncludingAllForTest(), store = MemoryCloud()
        let path = plan.snapshot.path
        await store.failReads(path, errors: [.retry, .retry])
        do {
            try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
            XCTFail("An unverified catalog must not complete the backup")
        } catch CloudError.retry {}
        let published = await store.raw(path)
        var bytes = try XCTUnwrap(published)
        let digest = try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
        XCTAssertEqual(digest, CloudBackup.catalogSHA256(bytes))
        bytes[0] ^= 1
        await store.replace(path, with: bytes)
        do {
            try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
            XCTFail("A different catalog at the same path must not be replaced")
        } catch VaultError.invalidBackup {}
        let writes = await store.uploads()
        XCTAssertEqual(writes.filter { $0 == path }.count, 1)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["vault"])
    }
    func testReadbackAuthenticationFailureIsNotRetried() async throws {
        let repo = try library()
        try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let plan = try repo.cloudPlanIncludingAllForTest(), store = MemoryCloud()
        let path = plan.snapshot.objectPath(plan.snapshot.records[0])
        await store.failReads(path, errors: [.authentication])
        do {
            try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in })
            XCTFail("Signing in again is required")
        } catch CloudError.authentication {}
        let reads = await store.downloaded, writes = await store.uploads()
        XCTAssertEqual(reads, [path])
        XCTAssertEqual(writes, [path])
    }
    func testPauseAtPublishBoundaryLeavesOnlyVerifiedObjects() async throws {
        let repo = try library()
        try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let plan = try repo.cloudPlanIncludingAllForTest(), store = MemoryCloud()
        let scratch = try XCTUnwrap(root)
        let upload = Task {
            try await CloudTransfer.upload(plan, store: store, scratch: scratch, progress: { state in
                if state.completed == state.total - 1 { withUnsafeCurrentTask { $0?.cancel() } }
            })
        }
        do {
            _ = try await upload.value
            XCTFail("Cancellation must stop catalog publication")
        } catch is CancellationError {}
        let writes = await store.uploads()
        XCTAssertEqual(writes, [plan.snapshot.objectPath(plan.snapshot.records[0])])
    }
    func testChangedSourceCannotReplaceObjectUsedByOlderCatalog() async throws {
        let repo = try library()
        let item = try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let first = try repo.cloudPlanIncludingAllForTest(), store = MemoryCloud()
        try await CloudTransfer.upload(first, store: store, scratch: root, progress: { _ in })
        let second = try repo.cloudPlanIncludingAllForTest()
        let source = try XCTUnwrap(second.sources[item.id])
        var bytes = try Data(contentsOf: source)
        bytes[0] ^= 1
        try bytes.write(to: source)
        // Simulate a damaged response for an intact object during Recheck All.
        await store.configure(corruptDownload: true)
        do {
            try await CloudTransfer.upload(second, store: store, scratch: root, progress: { _ in })
            XCTFail("Repair from a changed source would damage the earlier backup")
        } catch VaultError.changed {}
        let writes = await store.uploads()
        XCTAssertEqual(writes, [first.snapshot.objectPath(first.snapshot.records[0]), first.snapshot.path])
    }
    func testReceiptCannotHideAMissingObjectAndFullRecheckRepairsSameSizeDamage() async throws {
        let repo = try library()
        let item = try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let first = try repo.cloudPlanIncludingAllForTest(), store = MemoryCloud()
        let record = first.snapshot.records[0], path = first.snapshot.objectPath(record)
        try await CloudTransfer.upload(first, store: store, scratch: root, progress: { _ in })
        await store.replace(path, with: nil)
        let second = try repo.cloudPlanIncludingAllForTest()
        try await CloudTransfer.upload(second, store: store, scratch: root, previouslyVerified: [record.filename], progress: { _ in })
        let original = try Data(contentsOf: XCTUnwrap(first.sources[item.id]))
        let replaced = await store.raw(path)
        XCTAssertEqual(replaced, original)
        var damaged = original
        damaged[0] ^= 1
        await store.replace(path, with: damaged)
        let third = try repo.cloudPlanIncludingAllForTest()
        try await CloudTransfer.upload(third, store: store, scratch: root, progress: { _ in })
        let repaired = await store.raw(path)
        XCTAssertEqual(repaired, original)
    }
    func testDiscoveryRejectsCatalogWhichShrankAfterSizeCheck() async throws {
        let repo = try library()
        let snapshot = try repo.cloudPlanIncludingAllForTest().snapshot, store = MemoryCloud()
        let data = try JSONEncoder().encode(snapshot)
        await store.replace(snapshot.path, with: data)
        await store.simulateSize(data.count + 1, at: snapshot.path)
        let summary = CloudSnapshotSummary(snapshot, catalogSHA256: CloudBackup.catalogSHA256(data))
        do {
            _ = try await CloudDiscovery.load(summary, store: store, scratch: root)
            XCTFail("A changed length cannot establish a stable catalog")
        } catch CloudDiscovery.CatalogError.changed {}
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), ["vault"])
    }
    func testNewCloudCatalogAuthenticatesInventoryBeforeDownload() throws {
        let repo = try library()
        _ = try repo.add(data: Data("original".utf8), name: "kept.jpg", contentType: "public.jpeg")
        let plan = try repo.cloudPlanIncludingAllForTest()
        XCTAssertEqual(plan.snapshot.version, 2)
        XCTAssertNotNil(plan.snapshot.archiveEnvelope)
        XCTAssertEqual(try VaultRepository.validateCloudRecovery(plan.snapshot, password: password), 1)
        let records = plan.snapshot.records.map { CloudRecord(id: $0.id, bytes: $0.bytes, sha256: String(repeating: "0", count: 64)) }
        let forged = CloudSnapshot(version: 2, id: plan.snapshot.id, vaultID: plan.snapshot.vaultID,
            created: plan.snapshot.created, header: plan.snapshot.header, index: plan.snapshot.index,
            records: records, archiveEnvelope: plan.snapshot.archiveEnvelope)
        XCTAssertThrowsError(try VaultRepository.validateCloudRecovery(forged, password: password))
    }
    func testCorruptReadBackDoesNotReportComplete() async throws {
        let repo = try library(); try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let plan = try repo.cloudPlanIncludingAllForTest(); let store = MemoryCloud(); await store.configure(corruptDownload: true)
        do { try await CloudTransfer.upload(plan, store: store, scratch: root, progress: { _ in }); XCTFail("Must fail") } catch {}
        let catalog = await store.raw(plan.snapshot.path); XCTAssertNil(catalog)
    }
    func testIncrementalUploadRetainsEarlierDeletedObjectAndSnapshot() async throws {
        let repo = try library()
        let original = try repo.add(data: Data([1, 2, 3]), name: "a", contentType: "public.data")
        let first = try repo.cloudPlanIncludingAllForTest(); let store = MemoryCloud()
        try await CloudTransfer.upload(first, store: store, scratch: root, progress: { _ in })
        try repo.remove(id: original.id)
        try repo.add(data: Data([4, 5]), name: "b", contentType: "public.data")
        let second = try repo.cloudPlanIncludingAllForTest()
        try await CloudTransfer.upload(second, store: store, scratch: root, previouslyVerified: Set(first.snapshot.records.map(\.filename)), progress: { _ in })
        let old = await store.raw(first.snapshot.path); XCTAssertNotNil(old)
        let object = await store.raw(first.snapshot.objectPath(first.snapshot.records[0])); XCTAssertNotNil(object)
        let uploads = await store.uploads(); XCTAssertEqual(uploads.count, 4)
    }
    func testBadRecoveryKeyAndMissingInventoryFailBeforeDownload() throws {
        let repo = try library(); try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let snapshot = try repo.cloudPlanIncludingAllForTest().snapshot
        XCTAssertThrowsError(try VaultRepository.validateCloudRecovery(snapshot, password: "incorrect recovery secret"))
        let bad = CloudSnapshot(id: snapshot.id, vaultID: snapshot.vaultID, created: snapshot.created, header: snapshot.header, index: snapshot.index, records: [])
        XCTAssertThrowsError(try VaultRepository.validateCloudRecovery(bad, password: password))
    }
    func testCatalogBoundsAndObjectPathRestrictions() throws {
        let repo = try library(); try repo.add(data: Data([1]), name: "a", contentType: "public.data")
        let snapshot = try repo.cloudPlanIncludingAllForTest().snapshot
        let record = CloudRecord(id: UUID(), bytes: 30, sha256: "../../outside")
        let bad = CloudSnapshot(id: UUID(), vaultID: snapshot.vaultID, created: Date(), header: snapshot.header, index: snapshot.index, records: [record])
        XCTAssertThrowsError(try bad.validate())
        XCTAssertNoThrow(try CloudObjectPath.validateObjectPath(snapshot.path))
        XCTAssertThrowsError(try CloudObjectPath.validateObjectPath("c84/v1/../../secret"))
    }
}
