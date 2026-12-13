import XCTest
@testable import CalcCore

final class CaptureMetadataTests: XCTestCase {
    private var directory: URL!
    private var repository: VaultRepository!
    private let recovery = "temporary capture edit test password"

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        repository = VaultRepository(root: directory.appendingPathComponent("source"))
        try repository.create(password: recovery)
    }
    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    func testLivePhotoEditTravelsWithBothResourcesThroughRestore() throws {
        let image = directory.appendingPathComponent("still.heic")
        let video = directory.appendingPathComponent("motion.mov")
        try Data([10, 20, 30]).write(to: image)
        try Data([40, 50]).write(to: video)
        try repository.addMedia(file: image, name: image.lastPathComponent, contentType: "public.heic",
            details: MediaDetails(captured: Date(timeIntervalSince1970: 600), duration: 2.5, latitude: 47, longitude: -125),
            companion: video, companionType: "com.apple.quicktime-movie", thumbnail: Data([6]))
        let original = try XCTUnwrap(repository.items.first(where: \.visible))
        let motion = try XCTUnwrap(original.companionID)
        let thumbnail = try XCTUnwrap(original.thumbnailID)
        let adjusted = Date(timeIntervalSince1970: 1_628_745_875.125)
        try repository.updateCaptureMetadata(id: original.id, captured: adjusted, latitude: -31.25, longitude: 115.75)
        let archive = directory.appendingPathComponent("edited.arithenbackup")
        try repository.exportBackup(to: archive)
        let restored = VaultRepository(root: directory.appendingPathComponent("restored"))
        try restored.restore(from: archive, password: recovery)
        for id in [original.id, motion] {
            let saved = try XCTUnwrap(restored.items.first(where: { $0.id == id }))
            XCTAssertEqual(saved.captured, adjusted)
            XCTAssertEqual(saved.latitude, -31.25)
            XCTAssertEqual(saved.longitude, 115.75)
            XCTAssertEqual(saved.duration, 2.5)
        }
        XCTAssertEqual(restored.items.first(where: \.visible)?.added, original.added)
        XCTAssertNil(restored.items.first(where: { $0.id == thumbnail })?.captured)
        XCTAssertEqual(try restored.contents(of: original.id), Data([10, 20, 30]))
        XCTAssertEqual(try restored.contents(of: motion), Data([40, 50]))
        try restored.updateCaptureMetadata(id: original.id, captured: adjusted, latitude: nil, longitude: nil)
        restored.lock()
        try restored.unlock(password: recovery)
        XCTAssertTrue(restored.items.allSatisfy { $0.latitude == nil && $0.longitude == nil })
        XCTAssertThrowsError(try restored.updateCaptureMetadata(id: motion, captured: adjusted, latitude: 1, longitude: 1))
    }

    func testInvalidMetadataAndInactiveItemsCannotBeEdited() throws {
        let entry = try repository.add(data: Data([1]), name: "a.png", contentType: "public.png",
                                       details: .init(isScreenshot: true))
        let invalid: [(Double?, Double?)] = [(90.01, 15), (-5, -181), (0, nil), (nil, 0), (.nan, 0), (0, .infinity)]
        for point in invalid {
            XCTAssertThrowsError(try repository.updateCaptureMetadata(id: entry.id, captured: Date(),
                                                                       latitude: point.0, longitude: point.1))
        }
        XCTAssertThrowsError(try repository.updateCaptureMetadata(id: entry.id, captured: Date(timeIntervalSince1970: .infinity),
                                                                  latitude: 0, longitude: 0))
        XCTAssertEqual(repository.items, [entry])
        try repository.updateCaptureMetadata(id: entry.id, captured: nil, latitude: -90, longitude: 180)
        repository.lock()
        XCTAssertThrowsError(try repository.updateCaptureMetadata(id: entry.id, captured: nil, latitude: nil, longitude: nil))
        try repository.unlock(password: recovery)
        XCTAssertEqual(repository.items.first?.isScreenshot, true)
        XCTAssertNil(repository.items.first?.captured)
        XCTAssertEqual(repository.items.first?.longitude, 180)
        try repository.update(id: entry.id, deleted: true)
        XCTAssertThrowsError(try repository.updateCaptureMetadata(id: entry.id, captured: Date(), latitude: nil, longitude: nil))
    }
}
