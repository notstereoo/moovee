import Foundation
import SwiftData

enum CollectionError: LocalizedError, Equatable {
    case notOwner, emptyTitle, saveFailed, pinLimitReached, systemCollection, itemLimitReached

    var errorDescription: String? {
        switch self {
        case .notOwner: String(localized: "You can only edit your own collections.")
        case .systemCollection: String(localized: "This built-in collection can't be changed or deleted.")
        case .emptyTitle: String(localized: "Enter a collection title.")
        case .saveFailed: String(localized: "Could not save changes. Please try again.")
        case .itemLimitReached:
            String(localized: "A collection can hold up to \(CollectionRules.maxItems) movies.")
        case .pinLimitReached:
            String(localized: "You can pin up to \(CollectionRules.profileLimit) collections. Unpin one first.")
        }
    }
}

/// Локальная реализация на SwiftData — единственная точка изменения коллекций.
@MainActor @Observable
final class LocalCollectionRepository: CollectionRepository {
    private(set) var revision = 0
    @ObservationIgnored private let context: ModelContext

    init(context: ModelContext) { self.context = context }

    // MARK: Чтение

    func collections(ownedBy user: UserAccount) -> [MovieCollection] {
        allCollections().filter { $0.owner?.id == user.id && !$0.isSystem }
    }

    func editorialCollections(series: Bool) -> [MovieCollection] {
        let prefix = series ? "tv-" : "movie-"
        return allCollections().filter { $0.editorialKey.hasPrefix(prefix) }.sorted {
            ($0.editorialKey) < ($1.editorialKey)
        }
    }

    @ObservationIgnored private var savedIDs: (revision: Int, user: UUID, ids: Set<Int>)?
    @ObservationIgnored private var watchedIDs: (revision: Int, user: UUID, ids: Set<Int>)?

    /// Набор сохранённых фильмов считается один раз на изменение данных, а не на каждый постер в ленте.
    /// «Watched» сюда не входит: это отдельный значок «уже смотрел».
    func isMovieSaved(_ movieID: Int, by user: UserAccount) -> Bool {
        if let cache = savedIDs, cache.revision == revision, cache.user == user.id {
            return cache.ids.contains(movieID)
        }
        let ids = Set(user.collections.filter { !$0.isWatched }.flatMap { $0.items.map(\.movieID) })
        savedIDs = (revision, user.id, ids)
        return ids.contains(movieID)
    }

    func isMovieWatched(_ movieID: Int, by user: UserAccount) -> Bool {
        if let cache = watchedIDs, cache.revision == revision, cache.user == user.id {
            return cache.ids.contains(movieID)
        }
        let ids = Set((existingWatched(of: user)?.items ?? []).map(\.movieID))
        watchedIDs = (revision, user.id, ids)
        return ids.contains(movieID)
    }

    func setWatched(_ watched: Bool, _ movie: Movie, as user: UserAccount) throws {
        let collection = self.watched(of: user)
        if watched {
            try add(movie, to: collection, as: user)
        } else {
            try remove(movieID: movie.id, from: collection, as: user)
        }
    }

    func existingWatchLater(of user: UserAccount) -> MovieCollection? { user.collections.first(where: \.isWatchLater) }
    func existingWatched(of user: UserAccount) -> MovieCollection? { user.collections.first(where: \.isWatched) }

    func watchLater(of user: UserAccount) -> MovieCollection {
        if let existing = existingWatchLater(of: user) { return existing }
        return makeSystem(for: user, title: String(localized: "Watch later")) { $0.isWatchLater = true }
    }

    func watched(of user: UserAccount) -> MovieCollection {
        if let existing = existingWatched(of: user) { return existing }
        return makeSystem(for: user, title: String(localized: "Watched")) { $0.isWatched = true }
    }

    func ensureSystemCollections(for user: UserAccount) {
        let missing = existingWatchLater(of: user) == nil || existingWatched(of: user) == nil
        _ = watchLater(of: user)
        _ = watched(of: user)
        if missing { revision += 1 }
    }

    private func makeSystem(for user: UserAccount, title: String, _ configure: (MovieCollection) -> Void) -> MovieCollection {
        let c = MovieCollection(title: title, details: "", isPublic: false)
        configure(c)
        // Раньше всех обычных подборок, чтобы не мешать сортировке по дате.
        c.createdAt = .distantPast
        context.insert(c)
        c.owner = user
        try? context.save()
        return c
    }

    func publicCollections(excluding user: UserAccount?) -> [MovieCollection] {
        allCollections().filter {
            guard let owner = $0.owner else { return false }
            return $0.isPublic && !owner.isProfilePrivate && owner.id != user?.id
        }
    }

    func collection(id: UUID) -> MovieCollection? {
        (try? context.fetch(FetchDescriptor<MovieCollection>(predicate: #Predicate { $0.id == id })))?.first
    }

    private func allCollections() -> [MovieCollection] {
        let descriptor = FetchDescriptor<MovieCollection>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: Изменение

    func create(title: String, details: String, isPublic: Bool, as user: UserAccount) throws -> MovieCollection {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw CollectionError.emptyTitle }
        let c = MovieCollection(
            title: t, details: details.trimmingCharacters(in: .whitespacesAndNewlines), isPublic: isPublic)
        context.insert(c)
        c.owner = user
        try commit()
        return c
    }

    func update(_ c: MovieCollection, title: String, details: String, isPublic: Bool, as user: UserAccount) throws {
        try authorize(c, user)
        guard !c.isSystem else { throw CollectionError.systemCollection }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw CollectionError.emptyTitle }
        c.title = t
        c.details = details.trimmingCharacters(in: .whitespacesAndNewlines)
        c.isPublic = isPublic
        try commit()
    }

    func delete(_ c: MovieCollection, as user: UserAccount) throws {
        try authorize(c, user)
        guard !c.isSystem else { throw CollectionError.systemCollection }
        SocialCleanup.removeData(ofCollection: c.id, in: context)
        let wasPinned = c.pinPosition >= 0
        context.delete(c)
        if wasPinned { renumberPinned(of: user) }
        try commit()
    }

    func add(_ movie: Movie, to c: MovieCollection, as user: UserAccount) throws {
        try authorize(c, user)
        guard !c.items.contains(where: { $0.movieID == movie.id }) else { return }
        if !c.isSystem, c.items.count >= CollectionRules.maxItems { throw CollectionError.itemLimitReached }
        let item = CollectionItem(movie: movie)
        item.position = (c.items.map(\.position).max() ?? -1) + 1
        context.insert(item)
        item.collection = c
        try commit()
    }

    func remove(movieID: Int, from c: MovieCollection, as user: UserAccount) throws {
        try authorize(c, user)
        for item in c.items where item.movieID == movieID {
            if c.coverPosterPath != nil, c.coverPosterPath == item.posterPath { c.coverPosterPath = nil }
            context.delete(item)
        }
        try commit()
    }

    func setCover(of c: MovieCollection, movieID: Int, as user: UserAccount) throws {
        try authorize(c, user)
        guard let path = c.items.first(where: { $0.movieID == movieID })?.posterPath else { return }
        c.coverPosterPath = path
        try commit()
    }

    func moveItems(in c: MovieCollection, from source: IndexSet, to destination: Int, as user: UserAccount) throws {
        try authorize(c, user)
        let list = reordered(c.items(sortedBy: .manual), from: source, to: destination)
        for (index, item) in list.enumerated() { item.position = index }
        try commit()
    }

    func setTheme(_ themeID: String, of c: MovieCollection, as user: UserAccount) throws {
        try authorize(c, user)
        guard c.themeID != themeID else { return }
        c.themeID = themeID
        try commit()
    }

    func pin(_ c: MovieCollection, as user: UserAccount) throws {
        try authorize(c, user)
        guard !c.isSystem else { throw CollectionError.systemCollection }
        guard c.pinPosition < 0 else { return }
        let pinned = pinnedCollections(of: user)
        guard pinned.count < CollectionRules.profileLimit else { throw CollectionError.pinLimitReached }
        c.pinPosition = pinned.count
        try commit()
    }

    func unpin(_ c: MovieCollection, as user: UserAccount) throws {
        try authorize(c, user)
        guard c.pinPosition >= 0 else { return }
        c.pinPosition = -1
        renumberPinned(of: user)
        try commit()
    }

    func movePinned(from source: IndexSet, to destination: Int, as user: UserAccount) throws {
        let list = reordered(pinnedCollections(of: user), from: source, to: destination)
        for (index, c) in list.enumerated() { c.pinPosition = index }
        try commit()
    }

    private func pinnedCollections(of user: UserAccount) -> [MovieCollection] {
        collections(ownedBy: user).filter { $0.pinPosition >= 0 }.sorted { $0.pinPosition < $1.pinPosition }
    }

    private func renumberPinned(of user: UserAccount) {
        for (index, c) in pinnedCollections(of: user).enumerated() { c.pinPosition = index }
    }

    private func authorize(_ c: MovieCollection, _ user: UserAccount) throws {
        guard c.owner?.id == user.id else { throw CollectionError.notOwner }
    }

    private func commit() throws {
        do {
            try context.save()
            revision += 1
        } catch {
            context.rollback()
            throw CollectionError.saveFailed
        }
    }
}
