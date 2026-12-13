import XCTest
import CalcCore
@testable import Arithen

@MainActor
final class LibraryContentStoreTests: XCTestCase {
    func testNotInAnAlbumFiltersSearchAndExcludesDeletedAndInternalItems() async throws {
        let unfiled = try item("Trip photo")
        let explicitlyUnfiled = try item("Receipt", metadata: ["albums": [String]()])
        let legacyFiled = try item("Trip legacy", metadata: ["album": "Travel"])
        let filed = try item("Trip filed", metadata: ["albums": ["Travel", "Favorites"]])
        let deleted = try item("Trip deleted", metadata: ["deletedAt": 1])
        let companion = try item("Trip companion", metadata: ["isCompanion": true])
        let thumbnail = try item("Trip thumbnail", metadata: ["isThumbnail": true])
        let pending = try item("Trip pending", metadata: ["pendingImport": true])
        let items = [unfiled, explicitlyUnfiled, legacyFiled, filed, deleted, companion, thumbnail, pending]
        let store = LibraryContentStore()
        var query = LibraryQuery(filter: LibraryQuery.notInAnAlbum, search: "", dateSource: .captured, newestFirst: true)

        store.update(items: items, query: query)
        XCTAssertEqual(Set(store.visible.map(\.id)), [unfiled.id, explicitlyUnfiled.id])

        query.search = "Trip"
        store.update(items: items, query: query)
        XCTAssertEqual(store.visible.map(\.id), [unfiled.id])

        query.filter = "All"
        store.update(items: items, query: query)
        XCTAssertEqual(Set(store.visible.map(\.id)), [unfiled.id, legacyFiled.id, filed.id])
    }

    func testSmartAlbumCountsMatchRoutesForActiveOriginalsOnly() throws {
        let today = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2026, month: 4, day: 12, hour: 12)))
        let captured = try XCTUnwrap(Calendar.current.date(byAdding: .year, value: -1, to: today))
        let old = try item("IMG_1.png", metadata: ["isScreenshot": true, "captured": captured.timeIntervalSinceReferenceDate])
        let byName = try item("Screen Shot 2015.png")
        let falseMatch = try item("Screenshot of a sunset.jpg", metadata: ["isScreenshot": false])
        let movie = try item("trip.mov", type: "com.apple.quicktime-movie", bytes: 100_000_000)
        let document = try item("book.pdf", type: "com.adobe.pdf", bytes: 99_999_999)
        let removed = try item("Screenshot.png", metadata: ["deletedAt": 5])
        let hidden = try item("Screenshot.png", metadata: ["isThumbnail": true])
        let items = [old, byName, falseMatch, movie, document, removed, hidden]
        var query = LibraryQuery(filter: "All", search: "", dateSource: .imported, newestFirst: true,
                                 albumDay: today, unprotected: [old.id, movie.id, removed.id], includeSmartCounts: true)
        let store = LibraryContentStore()
        store.update(items: items, query: query)
        let expected: [LibrarySmartAlbum: Set<UUID>] = [
            .screenshots: [old.id, byName.id], .videos: [movie.id], .documents: [document.id],
            .anniversary: [old.id], .unprotected: [old.id, movie.id], .large: [movie.id]
        ]
        for group in LibrarySmartAlbum.allCases {
            XCTAssertEqual(store.smartCounts[group], expected[group]?.count)
            query.filter = group.route
            store.update(items: items, query: query)
            XCTAssertEqual(Set(store.visible.map(\.id)), expected[group])
        }
        query.filter = LibrarySmartAlbum.unprotected.route
        query.unprotected = []
        store.update(items: items, query: query)
        XCTAssertTrue(store.visible.isEmpty)
        query.filter = LibrarySmartAlbum.anniversary.route
        query.albumDay = captured
        store.update(items: items, query: query)
        XCTAssertTrue(store.visible.isEmpty)
        XCTAssertNil(LibrarySmartAlbum(route: "album:Videos"))
    }

    func testMonthPickerUsesActiveDateSourceAndKeepsSectionIDs() throws {
        var first = try item("first.jpg")
        var second = try item("second.jpg")
        first.captured = Date(timeIntervalSince1970: 1_636_000_000)
        second.captured = Date(timeIntervalSince1970: 1_696_000_000)
        let groups = LibraryPresentation.sections([first, second], source: .captured, newestFirst: true)
        let years = LibraryMonthPicker.monthsByYear(groups)
        XCTAssertEqual(years.count, 2)
        XCTAssertEqual(Set(years.values.flatMap { $0 }.map(\.id)), Set(groups.map(\.id)))
        let imported = LibraryPresentation.sections([first, second], source: .imported, newestFirst: false)
        XCTAssertEqual(LibraryMonthPicker.monthsByYear(imported).count, 1)
    }

    func testCoordinateEntryAcceptsNegativeAndCommaDecimalsAndRejectsInvalidRanges() {
        XCTAssertEqual(CaptureMetadataEditor.coordinate(" −33,25 ", limit: 90), -33.25)
        XCTAssertEqual(CaptureMetadataEditor.coordinate("179.123", limit: 180), 179.123)
        XCTAssertNil(CaptureMetadataEditor.coordinate("NaN", limit: 90))
        XCTAssertNil(CaptureMetadataEditor.coordinate("90.001", limit: 90))
        XCTAssertNil(CaptureMetadataEditor.coordinate("-181", limit: 180))
    }

    private func item(_ name: String, type: String = "public.jpeg", bytes: Int = 1, metadata: [String: Any] = [:]) throws -> VaultItem {
        var json = metadata
        json["id"] = UUID().uuidString
        json["name"] = name
        json["contentType"] = type
        json["byteCount"] = bytes
        json["added"] = 0
        return try JSONDecoder().decode(VaultItem.self, from: JSONSerialization.data(withJSONObject: json))
    }
}
