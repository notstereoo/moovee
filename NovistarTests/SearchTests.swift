import SwiftData
import XCTest

@testable import Novistar

final class SearchTests: XCTestCase {
    private func rank(_ query: String) -> Int? {
        CollectionSearch.rank(
            query: query, title: "Neon nights", genres: ["Science Fiction", "Thriller"],
            filmTitles: ["Drive", "Blade Runner"], details: "Rain and synths #cyberpunk")
    }

    func testCollectionPriority() {
        XCTAssertEqual(rank("neon"), 0)
        XCTAssertEqual(rank("thriller"), 1)
        XCTAssertEqual(rank("drive"), 2)
        XCTAssertEqual(rank("synths"), 3)
        XCTAssertEqual(rank("#cyberpunk"), 3)
        XCTAssertNil(rank("western"))
        XCTAssertNil(rank("  "))
    }

    @MainActor
    func testRecentSearchesKeepNewestFirstWithoutDuplicates() {
        let defaults = UserDefaults(suiteName: "search-tests")!
        defaults.removePersistentDomain(forName: "search-tests")
        let store = RecentSearchStore(defaults: defaults)
        let user = UUID()
        store.load(for: user)
        let first = RecentSearch.person(PersonRef(id: 1, name: "A", profilePath: nil))
        let second = RecentSearch.person(PersonRef(id: 2, name: "B", profilePath: nil))
        store.record(first)
        store.record(second)
        store.record(first)
        XCTAssertEqual(store.items.map(\.number), [1, 2])
        let reloaded = RecentSearchStore(defaults: defaults)
        reloaded.load(for: user)
        XCTAssertEqual(reloaded.items.map(\.number), [1, 2])
    }

}
