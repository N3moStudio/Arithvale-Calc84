import XCTest
@testable import Arithen

final class PhotoImportReviewTests: XCTestCase {
    func testCompletedImportExplainsRetainedOriginals() {
        let originals = (0..<247).map { original("source-\($0)") }
        let reasons: [PhotoOriginalRetentionReason] = [.additionalResources, .removalUnavailable, .sourceUnavailable]
        let review = PhotoImportReview(imported: 250, requested: 250, originals: originals,
                                      retainedReasons: reasons, importError: nil)

        XCTAssertEqual(review.originalCount, 247)
        XCTAssertEqual(review.keptCount, 3)
        XCTAssertEqual(review.retainedReasons, reasons)
        XCTAssertEqual(review.repeatedOriginalCount, 0)
        XCTAssertEqual(review.originalCount + review.keptCount + review.repeatedOriginalCount, review.imported)
    }

    func testRepeatedSelectionsShareAnOriginalWithoutInflatingRetainedCount() {
        let review = PhotoImportReview(imported: 4, requested: 6,
                                      originals: [original("same-source"), original("same-source")],
                                      retainedReasons: [.additionalResources, .sourceUnavailable],
                                      importError: "Two selections could not be read.")

        XCTAssertEqual(review.originalCount, 1)
        XCTAssertEqual(review.keptCount, 2)
        XCTAssertEqual(review.repeatedOriginalCount, 1)
        XCTAssertEqual(review.requested - review.imported, 2)
        XCTAssertEqual(review.originalCount + review.keptCount + review.repeatedOriginalCount, review.imported)
    }

    func testFailedImportOffersNoOriginalsForDeletion() {
        let review = PhotoImportReview(imported: 0, requested: 3, originals: [],
                                      retainedReasons: [], importError: "Import cancelled.")

        XCTAssertEqual(review.originalCount, 0)
        XCTAssertEqual(review.keptCount, 0)
        XCTAssertEqual(review.repeatedOriginalCount, 0)
        XCTAssertTrue(review.originals.isEmpty)
    }

    private func original(_ identifier: String) -> ImportedOriginal {
        ImportedOriginal(vaultID: UUID(), source: PhotoOriginal(identifier: identifier, modified: nil))
    }
}
