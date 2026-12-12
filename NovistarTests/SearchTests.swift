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

    @MainActor
    private final class FakeRemote: RecentSearchRemote {
        var stored: [RecentSearch] = []
        func fetch() async throws -> [RecentSearch] { stored }
        func upsert(_ item: RecentSearch) async throws { stored.removeAll { $0.id == item.id }; stored.append(item) }
        func clear() async throws { stored = [] }
    }

    @MainActor
    func testRecentSearchesMergeWithServerHistory() async throws {
        let defaults = UserDefaults(suiteName: "search-sync-tests")!
        defaults.removePersistentDomain(forName: "search-sync-tests")
        let remote = FakeRemote()
        var other = RecentSearch.person(PersonRef(id: 9, name: "Other device", profilePath: nil))
        other.at = Date().addingTimeInterval(60)
        remote.stored = [other]
        let store = RecentSearchStore(defaults: defaults, remote: remote)
        store.load(for: UUID())
        store.record(.person(PersonRef(id: 1, name: "This device", profilePath: nil)))
        try await Task.sleep(for: .milliseconds(300))
        store.sync()
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(Set(store.items.map(\.number)), [1, 9])
        XCTAssertEqual(Set(remote.stored.map(\.number)), [1, 9])
        store.clear()
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(remote.stored.isEmpty)
    }
}
