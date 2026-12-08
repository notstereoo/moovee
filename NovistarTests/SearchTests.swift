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

    /// Опубликованная подборка появляется среди постов автора (раздел Posts в профиле).
    @MainActor
    func testPublishedCollectionIsListedInAuthorsPosts() async throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let deps = AppDependencies.local(context: container.mainContext, secrets: InMemorySecretStore())
        try deps.session.register(username: "author", password: "password123")
        let me = try XCTUnwrap(deps.session.currentUser)
        let c = try deps.collections.create(title: "Mine", details: "", isPublic: true, as: me)
        try await deps.posts.publish(collection: c, caption: "hello", as: me)
        let posts = try await deps.posts.posts(by: me.id, for: me)
        XCTAssertEqual(posts.map(\.collection?.title), ["Mine"])
        let others = try await deps.posts.posts(by: UUID(), for: me)
        XCTAssertTrue(others.isEmpty)
    }
}
