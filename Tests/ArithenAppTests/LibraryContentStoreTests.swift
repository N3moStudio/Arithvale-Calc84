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

    private func item(_ name: String, metadata: [String: Any] = [:]) throws -> VaultItem {
        var json = metadata
        json["id"] = UUID().uuidString
        json["name"] = name
        json["contentType"] = "public.jpeg"
        json["byteCount"] = 1
        json["added"] = 0
        return try JSONDecoder().decode(VaultItem.self, from: JSONSerialization.data(withJSONObject: json))
    }
}
