import XCTest
import UIKit
import UniformTypeIdentifiers
@testable import Arithen

final class MediaDetailsPullTests: XCTestCase {
    func testUpwardDragCanRevealPhotoDetailsButStaysWithPDFScrolling() {
        let upward = CGPoint(x: 4, y: -200)
        XCTAssertTrue(MediaDetailsPull.shouldBegin(velocity: upward, contentType: UTType.jpeg.identifier))
        XCTAssertFalse(MediaDetailsPull.shouldBegin(velocity: upward, contentType: UTType.pdf.identifier))
    }

    func testReversingBeforeReleaseRetractsDetails() {
        let positions: [CGFloat] = [0, -32, -80, -32, -5, 0]
        let pull = positions.map { MediaDetailsPull(translation: CGPoint(x: 0, y: $0)) }
        XCTAssertEqual(pull[2].progress, 1)
        XCTAssertEqual(pull[1].progress, pull[3].progress)
        XCTAssertEqual(pull[5].progress, 0)
        XCTAssertFalse(pull[4].shouldOpen(onRelease: .zero))
        XCTAssertFalse(pull[2].shouldOpen(onRelease: CGPoint(x: 0, y: 350)))
        XCTAssertTrue(pull[2].shouldOpen(onRelease: .zero))
    }

    func testOnlyAnUpwardFlickCanOpenDetailsEarly() {
        let velocity = CGPoint(x: 0, y: -700)
        XCTAssertTrue(MediaDetailsPull(translation: CGPoint(x: 2, y: -32)).shouldOpen(onRelease: velocity))
        XCTAssertFalse(MediaDetailsPull(translation: CGPoint(x: 50, y: -32)).shouldOpen(onRelease: velocity))
        XCTAssertFalse(MediaDetailsPull(translation: CGPoint(x: 0, y: 32)).shouldOpen(onRelease: velocity))
    }
}
