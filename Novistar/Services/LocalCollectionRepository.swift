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
        allCollections().filter { !$0.isSystem && !$0.isCopy && ($0.owner?.id == user.id || $0.isCoauthor(user.id)) }
    }

    func editorialCollections(series: Bool) -> [MovieCollection] {
        let prefix = series ? "tv-" : "movie-"
        return allCollections().filter { $0.editorialKey.hasPrefix(prefix) }.sorted {
            ($0.editorialKey) < ($1.editorialKey)
        }
    }

    @ObservationIgnored private var savedIDs: (revision: Int, user: UUID, ids: Set<Int>)?

    /// Набор сохранённых фильмов считается один раз на изменение данных, а не на каждый постер в ленте.
    /// «Watched» тоже считается: тогда вместо «+» стоит галочка, и по ней открывается выбор подборок.
    func isMovieSaved(_ movieID: Int, by user: UserAccount) -> Bool {
        if let cache = savedIDs, cache.revision == revision, cache.user == user.id {
            return cache.ids.contains(movieID)
        }
        // Добавленное соавторами в общую подборку не считается моим сохранённым.
        let me = user.id.uuidString
        let ids = Set(user.collections.filter { !$0.isCopy }.flatMap { c in
            c.items.filter { !c.isShared || $0.addedByID.isEmpty || $0.addedByID == me }.map(\.movieID)
        })
        savedIDs = (revision, user.id, ids)
        return ids.contains(movieID)
    }

    func existingWatchLater(of user: UserAccount) -> MovieCollection? { user.collections.first(where: \.isWatchLater) }
    func watchLater(of user: UserAccount) -> MovieCollection {
        if let existing = existingWatchLater(of: user) { return existing }
        return makeSystem(for: user, title: String(localized: "Saved")) { $0.isWatchLater = true }
    }

    func existingWatched(of user: UserAccount) -> MovieCollection? { user.collections.first(where: \.isWatched) }
    func watched(of user: UserAccount) -> MovieCollection {
        if let existing = existingWatched(of: user) { return existing }
        return makeSystem(for: user, title: String(localized: "Watched")) { $0.isWatched = true }
    }

    func ensureSystemCollections(for user: UserAccount) {
        createSystemCollections(for: user)
        backfillSaved(for: user)
    }

    func createSystemCollections(for user: UserAccount) {
        let missing = existingWatchLater(of: user) == nil || existingWatched(of: user) == nil
        _ = watchLater(of: user)
        _ = watched(of: user)
        if missing { revision += 1 }
    }

    /// Дописывает в «Saved» фильмы, которые лежат в своих подборках, но туда ещё не попали
    /// (сохранены раньше или из веб-версии). `true` — что-то добавлено.
    @discardableResult
    func backfillSaved(for user: UserAccount) -> Bool {
        let saved = watchLater(of: user)
        var have = Set(saved.items.map(\.movieID))
        var position = saved.items.map(\.position).max() ?? -1
        let older = collections(ownedBy: user).filter { $0.editorialKey.isEmpty && !$0.isShared }.flatMap(\.items)
            .sorted { $0.addedAt < $1.addedAt }
        var added = false
        for source in older where have.insert(source.movieID).inserted {
            let item = CollectionItem(movie: Movie(item: source))
            position += 1
            item.position = position
            item.addedAt = source.addedAt
            context.insert(item)
            item.collection = saved
            added = true
        }
        if added { try? commit() }
        return added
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
            if let user, $0.isCoauthor(user.id) { return false }
            return !$0.isCopy && $0.isPublic && !owner.isProfilePrivate && owner.id != user?.id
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
        // Открытой или закрытой подборку делает только владелец.
        if c.owner?.id == user.id { c.isPublic = isPublic }
        try commit()
    }

    func delete(_ c: MovieCollection, as user: UserAccount) throws {
        guard c.owner?.id == user.id else { throw CollectionError.notOwner }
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
        insert(movie, into: c, by: user)
        // Всё, что лежит в своих подборках, есть и в «Saved».
        if !c.isSystem, c.editorialKey.isEmpty {
            let saved = watchLater(of: user)
            if !saved.items.contains(where: { $0.movieID == movie.id }) { insert(movie, into: saved, by: user) }
        }
        try commit()
    }

    private func insert(_ movie: Movie, into c: MovieCollection, by user: UserAccount) {
        let item = CollectionItem(movie: movie)
        item.addedByID = user.id.uuidString
        item.position = (c.items.map(\.position).max() ?? -1) + 1
        context.insert(item)
        item.collection = c
    }

    func remove(movieID: Int, from c: MovieCollection, as user: UserAccount) throws {
        try authorize(c, user)
        delete(movieID: movieID, from: c)
        // Убрали из «Saved» — значит, убрали отовсюду.
        if c.isWatchLater {
            // Общие подборки не трогаем: там фильмы нужны и соавторам.
            for other in collections(ownedBy: user) where !other.isShared { delete(movieID: movieID, from: other) }
        }
        try commit()
    }

    private func delete(movieID: Int, from c: MovieCollection) {
        for item in c.items where item.movieID == movieID {
            if c.coverPosterPath != nil, c.coverPosterPath == item.posterPath { c.coverPosterPath = nil }
            context.delete(item)
        }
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
        guard c.canEdit(user.id) else { throw CollectionError.notOwner }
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
