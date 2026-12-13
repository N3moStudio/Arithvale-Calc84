import XCTest
@testable import CalcCore

private actor RecoveryOnlyStore: CloudStore {
    private let files: [String: URL]
    private let badPath: String?
    private(set) var reads: [String] = []
    init(_ plan: CloudPlan, corrupt: UUID? = nil) {
        files = Dictionary(uniqueKeysWithValues: plan.snapshot.records.compactMap { record -> (String, URL)? in
            guard let url = plan.sources[record.id] else { return nil }
            return (plan.snapshot.objectPath(record), url)
        })
        badPath = plan.snapshot.records.first { $0.id == corrupt }.map { plan.snapshot.objectPath($0) }
    }
    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage { throw CloudError.permission }
    func upload(file: URL, path: String) async throws { throw CloudError.permission }
    func size(path: String) async throws -> Int? {
        guard let url = files[path] else { return nil }
        return try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
    }
    func download(path: String, to: URL, maximum: Int) async throws {
        reads.append(path)
        guard let file = files[path] else { throw CloudError.missing }
        var data = try Data(contentsOf: file)
        guard data.count <= maximum else { throw CloudError.service }
        if path == badPath { data[0] ^= 1 }
        try data.write(to: to, options: .withoutOverwriting)
    }
}

final class CloudRecoveryReviewTests: XCTestCase {
    private let password = "test source recovery phrase"
    private let current = "separate destination phrase"
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var scratch: URL { root.appendingPathComponent("downloads") }
    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    private func source() throws -> (plan: CloudPlan, photo: VaultItem, video: UUID, thumb: UUID, other: UUID) {
        let repo = VaultRepository(root: root.appendingPathComponent("source"))
        try repo.create(password: password)
        let photo = try repo.add(data: Data([1, 2]), name: "Trip.heic", contentType: "public.heic",
                                 details: .init(captured: Date(timeIntervalSince1970: 1_600_000_100)))
        let video = try repo.add(data: Data([3, 4]), name: "Motion.mov", contentType: "com.apple.quicktime-movie")
        let thumb = try repo.add(data: Data([5]), name: "Small.jpg", contentType: "public.jpeg")
        try repo.associate(primary: photo.id, companion: video.id, thumbnail: thumb.id)
        try repo.update(id: photo.id, favorite: true, album: "Trip")
        let other = try repo.add(data: Data([6]), name: "Other.txt", contentType: "public.plain-text")
        let plan = try repo.cloudPlanIncludingAllForTest()
        repo.lock()
        return (plan, photo, video.id, thumb.id, other.id)
    }

    private func destination() async throws -> VaultEngine {
        let engine = VaultEngine(root: root.appendingPathComponent("destination"))
        _ = try await engine.create(password: current)
        _ = try await engine.add(data: Data([8]), name: "Existing", contentType: "public.data")
        return engine
    }

    func testAlbumDownloadsOnlyItsPhotoAndRelatedResourcesAndPreservesCurrentKey() async throws {
        let sample = try source()
        let review = try CloudRecoveryReview(sample.plan.snapshot, password: password)
        XCTAssertEqual(Set(review.items.map(\.id)), [sample.photo.id, sample.other])
        let ids = try XCTUnwrap(review.albums["Trip"])
        XCTAssertEqual(ids, [sample.photo.id])
        let wanted = sample.plan.snapshot.records.filter { $0.id != sample.other }
        XCTAssertEqual(review.downloadBytes(for: ids), wanted.reduce(Int64(0)) { $0 + Int64($1.bytes) })
        let target = try await destination()
        let store = RecoveryOnlyStore(sample.plan, corrupt: sample.other)
        let result = try await review.restore(ids, from: store, into: target, scratch: scratch)
        let reads = await store.reads
        XCTAssertEqual(Set(reads), Set(wanted.map { sample.plan.snapshot.objectPath($0) }))
        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.items.count, 4)
        let imported = try XCTUnwrap(result.items.first { $0.name == "Trip.heic" })
        XCTAssertNotEqual(imported.id, sample.photo.id)
        XCTAssertEqual(imported.captured, sample.photo.captured)
        XCTAssertEqual(imported.favorite, true)
        XCTAssertEqual(imported.albumNames, ["Trip"])
        let motion = try await target.contents(id: XCTUnwrap(imported.companionID))
        let thumb = try await target.contents(id: XCTUnwrap(imported.thumbnailID))
        XCTAssertEqual(motion, Data([3, 4]))
        XCTAssertEqual(thumb, Data([5]))
        let repeated = try await review.restore(ids, from: store, into: target, scratch: scratch)
        XCTAssertEqual(repeated.added, 0)
        XCTAssertEqual(repeated.skipped, 1)
        await target.lock()
        let reopened = try await target.unlock(password: current)
        XCTAssertEqual(Set(reopened.filter(\.visible).map(\.name)), ["Trip.heic", "Existing"])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
    }

    func testInvalidSelectionsAndCorruptionNeverPartiallyImport() async throws {
        let sample = try source()
        XCTAssertThrowsError(try CloudRecoveryReview(sample.plan.snapshot, password: current))
        let review = try CloudRecoveryReview(sample.plan.snapshot, password: password)
        let target = try await destination()
        let store = RecoveryOnlyStore(sample.plan, corrupt: sample.thumb)
        let invalidSelections: [Set<UUID>] = [[], [sample.thumb], [sample.video], [UUID(), sample.photo.id]]
        for invalid in invalidSelections {
            do {
                _ = try await review.restore(invalid, from: store, into: target, scratch: scratch)
                XCTFail("Selection was accepted")
            } catch VaultError.invalidBackup {}
        }
        let earlyReads = await store.reads
        XCTAssertTrue(earlyReads.isEmpty)
        do {
            _ = try await review.restore([sample.photo.id, sample.other], from: store, into: target, scratch: scratch)
            XCTFail("Corrupted thumbnail was accepted")
        } catch {}
        let unchanged = try await target.unlock(password: current)
        XCTAssertEqual(unchanged.map(\.name), ["Existing"])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
    }

    func testCancellationBeforeCommitLeavesDestinationUntouched() async throws {
        let sample = try source()
        let review = try CloudRecoveryReview(sample.plan.snapshot, password: password)
        let target = try await destination()
        do {
            _ = try await Task {
                try await review.restore([sample.other], from: RecoveryOnlyStore(sample.plan), into: target, scratch: self.scratch) {
                    if $0.completed == $0.total { withUnsafeCurrentTask { $0?.cancel() } }
                }
            }.value
            XCTFail("Canceled restore committed")
        } catch is CancellationError {}
        let reopened = try await target.unlock(password: current)
        XCTAssertEqual(reopened.map(\.name), ["Existing"])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: scratch.path).isEmpty)
    }

    func testLegacyUnwrappedKeyAndResourceCanBeRecovered() async throws {
        let header = VaultHeader(id: UUID(), salt: VaultCrypto.random(32), rounds: VaultCrypto.rounds)
        let key = try VaultCrypto.derive(password: password, salt: header.salt, rounds: header.rounds)
        let context = "Calc84/v1/" + header.id.uuidString + "/"
        let item = VaultItem(id: UUID(), name: "Old", contentType: "public.data", byteCount: 1, added: Date())
        let index = try VaultCrypto.seal(JSONEncoder().encode(VaultManifest(version: 1, items: [item])),
                                         key: key, context: context + "manifest")
        let body = try VaultCrypto.seal(Data([7]), key: key, context: context + item.id.uuidString)
        let source = root.appendingPathComponent("old.enc")
        try body.write(to: source)
        let record = CloudRecord(id: item.id, bytes: body.count, sha256: try CloudBackup.hash(source))
        let snapshot = CloudSnapshot(id: UUID(), vaultID: header.id, created: Date(), header: try JSONEncoder().encode(header),
                                     index: index, records: [record])
        let plan = CloudPlan(snapshot: snapshot, sources: [item.id: source], itemIDs: [item.id], revision: Data())
        let review = try CloudRecoveryReview(snapshot, password: password)
        let target = try await destination()
        let result = try await review.restore([item.id], from: RecoveryOnlyStore(plan), into: target, scratch: scratch)
        let imported = try XCTUnwrap(result.items.first { $0.name == "Old" })
        let contents = try await target.contents(id: imported.id)
        XCTAssertEqual(contents, Data([7]))
    }
}
