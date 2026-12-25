import SwiftData
import XCTest

@testable import Novistar

/// Какие изменения фильмов уходят на сервер, когда подборку редактируют несколько человек.
final class CollectionItemsPlanTests: XCTestCase {
    private func entry(_ id: UUID, _ title: String, _ position: Int) -> CollectionItemsPlan.Entry {
        .init(id: id, title: title, position: position)
    }

    private let a = UUID(), b = UUID(), c = UUID()

    func testCoauthorAdditionIsNotDeleted() {
        // `b` добавил соавтор после моей сверки: у меня его нет, но удалять нельзя.
        let plan = CollectionItemsPlan.make(
            local: [entry(a, "1", 0), entry(c, "3", 1)], remote: [entry(a, "1", 0), entry(b, "2", 1)],
            base: [a: 0], shared: true)
        XCTAssertEqual(plan.delete, [])
        XCTAssertEqual(plan.insert, [entry(c, "3", 2)], "мой фильм встаёт после чужого")
        XCTAssertEqual(plan.move, [])
    }

    func testMyRemovalIsSent() {
        let plan = CollectionItemsPlan.make(
            local: [entry(a, "1", 0)], remote: [entry(a, "1", 0), entry(b, "2", 1)], base: [a: 0, b: 1], shared: true)
        XCTAssertEqual(plan.delete, [b])
        XCTAssertEqual(plan.insert, [])
    }

    func testCoauthorRemovalIsNotUndone() {
        let plan = CollectionItemsPlan.make(
            local: [entry(a, "1", 0), entry(b, "2", 1)], remote: [entry(a, "1", 0)], base: [a: 0, b: 1], shared: true)
        XCTAssertEqual(plan, CollectionItemsPlan())
    }

    func testSameMovieIsNotAddedTwice() {
        let plan = CollectionItemsPlan.make(local: [entry(c, "1", 0)], remote: [entry(a, "1", 0)], base: [:], shared: true)
        XCTAssertEqual(plan.insert, [])
    }

    func testOrderIsSentOnlyWhenChangedHere() {
        let remote = [entry(a, "1", 1), entry(b, "2", 0)]
        let untouched = CollectionItemsPlan.make(
            local: [entry(a, "1", 0), entry(b, "2", 1)], remote: remote, base: [a: 0, b: 1], shared: true)
        XCTAssertEqual(untouched.move, [], "чужую перестановку не откатываем")
        let reordered = CollectionItemsPlan.make(
            local: [entry(b, "2", 0), entry(a, "1", 1)], remote: [entry(a, "1", 0), entry(b, "2", 1)],
            base: [a: 0, b: 1], shared: true)
        XCTAssertEqual(reordered.move, [entry(b, "2", 0), entry(a, "1", 1)])
    }

    func testWithoutBaseOnlyPersonalCollectionMayDelete() {
        let local = [entry(a, "1", 0)], remote = [entry(a, "1", 0), entry(b, "2", 1)]
        XCTAssertEqual(CollectionItemsPlan.make(local: local, remote: remote, base: nil, shared: false).delete, [b])
        XCTAssertEqual(CollectionItemsPlan.make(local: local, remote: remote, base: nil, shared: true).delete, [])
    }
}

@MainActor
final class CoauthorPermissionTests: XCTestCase {
    private var container: ModelContainer!
    private var deps: AppDependencies!
    private var owner: UserAccount!
    private var friend: UserAccount!
    private var shared: MovieCollection!

    override func setUp() async throws {
        container = try AppSchema.makeContainer(inMemory: true)
        deps = .local(context: container.mainContext, catalog: UITestCatalog(), secrets: InMemorySecretStore())
        try deps.session.register(username: "owner", password: "password1")
        owner = deps.session.currentUser!
        try deps.session.register(username: "friend", password: "password1")
        friend = deps.session.currentUser!
        shared = try deps.collections.create(title: "Together", details: "", isPublic: false, as: owner)
        shared.coauthorIDs = friend.id.uuidString
        try container.mainContext.save()
    }

    private func movie(_ id: Int) -> Movie {
        Movie(
            id: id, title: "M\(id)", overview: nil, posterPath: "/\(id).jpg", backdropPath: nil, releaseDate: nil,
            voteAverage: nil, runtime: nil, genres: nil)
    }

    func testCoauthorEditsButCannotDeleteOrPublish() throws {
        XCTAssertEqual(deps.collections.collections(ownedBy: friend).map(\.id), [shared.id])
        XCTAssertTrue(shared.isVisible(to: friend))
        try deps.collections.add(movie(1), to: shared, as: friend)
        try deps.collections.update(shared, title: "Ours", details: "", isPublic: true, as: friend)
        XCTAssertEqual(shared.title, "Ours")
        XCTAssertFalse(shared.isPublic, "видимость меняет только владелец")
        XCTAssertEqual(shared.items.first?.addedByID, friend.id.uuidString)
        XCTAssertThrowsError(try deps.collections.delete(shared, as: friend))
    }

    func testRemovingFromSavedKeepsSharedCollections() throws {
        try deps.collections.add(movie(1), to: shared, as: owner)
        let saved = deps.collections.watchLater(of: owner)
        try deps.collections.remove(movieID: 1, from: saved, as: owner)
        XCTAssertEqual(shared.items.count, 1)
        deps.collections.ensureSystemCollections(for: owner)
        XCTAssertTrue(saved.items.isEmpty, "из общих подборок фильм в «Saved» не возвращается")
    }

    func testCoauthorAdditionsAreNotMySaved() throws {
        try deps.collections.add(movie(2), to: shared, as: friend)
        XCTAssertFalse(deps.collections.isMovieSaved(2, by: owner))
        XCTAssertTrue(deps.collections.isMovieSaved(2, by: friend))
    }

    func testSavedCopyReplacesOriginalInSavedList() throws {
        try deps.session.register(username: "reader", password: "password1")
        let reader = deps.session.currentUser!
        let open = try deps.collections.create(title: "Open", details: "", isPublic: true, as: owner)
        try deps.social.setSaved(true, open, as: reader)

        let copy = MovieCollection(title: "Open as saved", details: "", isPublic: true)
        copy.frozenFor = reader.id.uuidString
        copy.originalID = open.id.uuidString
        container.mainContext.insert(copy)
        copy.owner = owner
        try container.mainContext.save()

        XCTAssertEqual(deps.social.savedCollections(of: reader).map(\.title), ["Open as saved"])
        XCTAssertTrue(deps.social.isSaved(copy, by: reader))
        XCTAssertEqual(deps.social.saveCount(of: copy), 1)
        XCTAssertFalse(copy.canEdit(owner.id))
        XCTAssertFalse(copy.isVisible(to: owner), "копия видна только тому, кто сохранил")
        XCTAssertFalse(deps.collections.collections(ownedBy: owner).contains { $0.id == copy.id })
        XCTAssertFalse(deps.collections.publicCollections(excluding: reader).contains { $0.id == copy.id })
    }
}
