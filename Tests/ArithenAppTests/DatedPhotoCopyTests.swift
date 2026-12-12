import XCTest
import UIKit
import ImageIO
import UniformTypeIdentifiers
import CalcCore
@testable import Arithen

/// Inspect the JPEG itself after copying only its bytes. Neither Photos access
/// nor timestamps on the temporary file should determine the recovered date.
@MainActor
final class DatedPhotoCopyTests: XCTestCase {
    private var root: URL!
    private let base = ISO8601DateFormatter().date(from: "2021-08-12T15:24:35Z")!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    private func jpeg(withDate: Bool = true, offset: String = "+00:00") throws -> URL {
        let size = CGSize(width: 48, height: 32)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        let file = root.appendingPathComponent("source.jpg")
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(
            file as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 33.75, kCGImagePropertyGPSLatitudeRef: "N",
                                          kCGImagePropertyGPSLongitude: 118.25, kCGImagePropertyGPSLongitudeRef: "W"]
        ]
        if withDate {
            properties[kCGImagePropertyExifDictionary] = [
                kCGImagePropertyExifDateTimeOriginal: "2021:08:12 15:24:35",
                "OffsetTimeOriginal" as CFString: offset,
                kCGImagePropertyExifSubsecTimeOriginal: "125"
            ]
        }
        CGImageDestinationAddImage(destination, try XCTUnwrap(image.cgImage), properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return file
    }

    private func readJPEG(_ file: URL) throws -> [CFString: Any] {
        let bytes = try Data(contentsOf: file)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(bytes as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, UTType.jpeg.identifier)
        _ = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    private func checkDatedCopy(_ source: URL, stored: Date?, expected: Date, stamp: String) throws {
        let original = try Data(contentsOf: source)
        XCTAssertNotNil(try readJPEG(source)[kCGImagePropertyGPSDictionary])
        let copy = root.appendingPathComponent("copy.jpg")
        try DatedPhotoCopy.make(from: source, to: copy, captured: stored)
        let properties = try readJPEG(copy)
        let exif = try XCTUnwrap(properties[kCGImagePropertyExifDictionary] as? [CFString: Any])
        XCTAssertEqual(exif[kCGImagePropertyExifDateTimeOriginal] as? String, stamp)
        XCTAssertEqual(exif["OffsetTimeOriginal" as CFString] as? String, "+00:00")
        let digits = try XCTUnwrap(exif[kCGImagePropertyExifSubsecTimeOriginal] as? String)
        let fraction = try XCTUnwrap(Double("0." + digits))
        XCTAssertEqual(fraction, expected.timeIntervalSince1970.truncatingRemainder(dividingBy: 1), accuracy: 0.001)
        let parsed = try XCTUnwrap(MediaBridge.imageDetails(properties).captured)
        XCTAssertEqual(parsed.timeIntervalSince1970, expected.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        XCTAssertEqual(try Data(contentsOf: source), original)
    }

    func testDatedCopyUsesAdjustedVaultInstantOverEmbeddedDate() async throws {
        let adjusted = base.addingTimeInterval(86_400.875)
        try checkDatedCopy(jpeg(), stored: adjusted, expected: adjusted, stamp: "2021:08:13 15:24:35")
    }

    func testDatedCopyUsesStoredInstantWithoutEmbeddedDateOrZone() async throws {
        let stored = base.addingTimeInterval(0.375)
        try checkDatedCopy(jpeg(withDate: false), stored: stored, expected: stored, stamp: "2021:08:12 15:24:35")
    }

    func testLegacyDatedCopyFallsBackToEmbeddedDate() async throws {
        try checkDatedCopy(jpeg(), stored: nil, expected: base.addingTimeInterval(0.125), stamp: "2021:08:12 15:24:35")
    }

    func testOriginalOffsetSurvivesAcrossMidnightWithMillisecondPrecision() async throws {
        let copy = root.appendingPathComponent("timezone.jpg")
        let instant = base.addingTimeInterval(-36_000 + 0.007)
        try DatedPhotoCopy.make(from: jpeg(offset: "-07:00"), to: copy, captured: instant)
        let properties = try readJPEG(copy)
        let exif = try XCTUnwrap(properties[kCGImagePropertyExifDictionary] as? [CFString: Any])
        XCTAssertEqual(exif[kCGImagePropertyExifDateTimeOriginal] as? String, "2021:08:11 22:24:35")
        XCTAssertEqual(exif["OffsetTimeOriginal" as CFString] as? String, "-07:00")
        let parsed = try XCTUnwrap(MediaBridge.imageDetails(properties).captured)
        XCTAssertEqual(parsed.timeIntervalSince1970, instant.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        #if targetEnvironment(simulator)
        // Hand only this generated solid-color fixture to the Android job.
        // Copy the bytes so the receiving filesystem has no original timestamp.
        let library = try FileManager.default.url(for: .libraryDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: false)
        try Data(contentsOf: copy).write(to: library.appendingPathComponent("ArithenTestCapture.jpg"), options: .atomic)
        #endif
    }

    func testMissingDateDoesNotInventCaptureTimeOrLeaveACopy() async throws {
        let file = try jpeg(withDate: false)
        let original = try Data(contentsOf: file)
        let copy = root.appendingPathComponent("undated.jpg")
        XCTAssertThrowsError(try DatedPhotoCopy.make(from: file, to: copy, captured: nil))
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertEqual(try Data(contentsOf: file), original)
    }

    func testPrivateCopyStillOmitsCaptureDateAndLocation() async throws {
        let file = try jpeg()
        let original = try Data(contentsOf: file)
        let copy = root.appendingPathComponent("private.jpg")
        try PrivatePhotoCopy.make(from: file, to: copy)
        let properties = try readJPEG(copy)
        XCTAssertNil(MediaBridge.imageDetails(properties).captured)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary])
        XCTAssertEqual(try Data(contentsOf: file), original)
    }
}
