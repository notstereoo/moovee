import Foundation
import SwiftData

@MainActor @Observable
final class CollectionDetailViewModel {
    enum Availability: Equatable { case available, removed, privateToViewer }

    let collection: MovieCollection
    var errorMessage: String?
    var query = ""
    var sort: CollectionSort = .added
    /// Компактный вид: маленькая обложка и название в строку, без кнопок — удобно листать длинные подборки.
    var isCompact = false
    /// Фильтры из кнопки сверху.
    var filter = SavedFilter()
    /// Жанры в шапке и в фильтрах — одно и то же: остаются фильмы, где есть все выбранные.
    var selectedGenres: Set<String> {
        get { filter.genres }
        set { filter.genres = newValue }
    }
    private let repository: any CollectionRepository
    private let social: any SocialRepository
    private let reviews: any ReviewRepository
    private let catalog: any MovieCatalog
    private let session: AppSession

    init(
        collection: MovieCollection, repository: any CollectionRepository, social: any SocialRepository,
        reviews: any ReviewRepository, catalog: any MovieCatalog, session: AppSession
    ) {
        self.collection = collection
        // У редакционных подборок порядок — это рейтинг (первое место наверху). Свои, переставленные вручную,
        // тоже показываются в этом порядке: выбора сортировки на экране нет.
        if !collection.editorialKey.isEmpty || collection.isRearranged { self.sort = .manual }
        self.repository = repository
        self.social = social
        self.reviews = reviews
        self.catalog = catalog
        self.session = session
    }

    // MARK: Сохранение подборки

    var saveCount: Int {
        _ = social.revision
        return social.saveCount(of: collection)
    }

    var isSaved: Bool {
        _ = social.revision
        guard let me = session.currentUser else { return false }
        return social.isSaved(collection, by: me)
    }

    /// Сохранять можно только чужие подборки.
    var canInteract: Bool { session.currentUser != nil && !canEdit && !collection.isSystem }

    // MARK: Соавторы и копия

    /// Владелец или соавтор.
    var canEdit: Bool {
        guard let me = session.currentUser else { return false }
        return collection.canEdit(me.id)
    }

    var isCoauthor: Bool { canEdit && !isOwner }

    /// Владелец и соавторы по порядку.
    var authors: [UserAccount] {
        _ = repository.revision
        return [collection.owner].compactMap { $0 } + collection.coauthors.compactMap(account)
    }

    func account(_ id: UUID) -> UserAccount? {
        try? collection.modelContext?.fetch(FetchDescriptor<UserAccount>(predicate: #Predicate { $0.id == id })).first
    }

    /// Кто добавил фильм в общую подборку.
    func addedBy(_ movieID: Int) -> UserAccount? {
        guard collection.isShared,
              let id = collection.items.first(where: { $0.movieID == movieID }).flatMap({ UUID(uuidString: $0.addedByID) })
        else { return nil }
        return account(id)
    }

    /// Моя запись о сохранении этой подборки.
    var savedState: SavedCollection? {
        _ = social.revision
        _ = repository.revision
        guard let me = session.currentUser?.id else { return nil }
        let id = collection.sourceID
        return try? collection.modelContext?.fetch(
            FetchDescriptor<SavedCollection>(predicate: #Predicate { $0.userID == me && $0.collectionID == id })).first
    }

    func toggleSave() {
        guard let me = session.currentUser else { return }
        do { try social.setSaved(!social.isSaved(collection, by: me), collection, as: me) } catch {
            errorMessage = userMessage(for: error)
        }
    }

    // MARK: Жанры и недостающие данные

    /// Жанры подборки: слева самые частые, справа реже.
    var genreRanking: [String] {
        var counts: [String: Int] = [:]
        for item in collection.items {
            for g in item.genres.split(separator: "|") { counts[String(g), default: 0] += 1 }
        }
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
    }

    func backfillMissingDetails() async {
        guard collection.modelContext != nil else { return }
        await backfillDetails(of: collection.items, catalog: catalog, limit: 200)
    }

    /// Защита от обращения к удалённой модели и от доступа к чужой приватной подборке.
    var availability: Availability {
        if collection.modelContext == nil || collection.isDeleted { return .removed }
        if !collection.isVisible(to: session.currentUser) { return .privateToViewer }
        return .available
    }

    var isOwner: Bool {
        guard let me = session.currentUser else { return false }
        return collection.owner?.id == me.id
    }

    /// Фильмы с учётом поиска, фильтров и порядка.
    var movies: [Movie] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return collection.items(sortedBy: sort)
            .filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
            .filter { filter.matches($0) }
            .map(Movie.init(item:))
    }

    func toggleGenre(_ genre: String) {
        if selectedGenres.contains(genre) { selectedGenres.remove(genre) } else { selectedGenres.insert(genre) }
    }

    /// Средняя оценка пользователей приложения.
    func communityRating(of movieID: Int) -> CommunityRating? {
        _ = reviews.revision
        return reviews.communityRating(forMovie: movieID)
    }

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Фильмы в порядке автора — для экрана перестановки.
    var manualOrder: [CollectionItem] { collection.items(sortedBy: .manual) }

    func moveItems(from source: IndexSet, to destination: Int) {
        perform { try repository.moveItems(in: collection, from: source, to: destination, as: $0) }
        sort = .manual
    }

    func setCover(movieID: Int) {
        perform { try repository.setCover(of: collection, movieID: movieID, as: $0) }
    }

    func remove(movieID: Int) {
        perform { try repository.remove(movieID: movieID, from: collection, as: $0) }
    }

    /// `true`, если подборка удалена.
    @discardableResult
    func delete() -> Bool {
        perform { try repository.delete(collection, as: $0) }
    }

    @discardableResult
    private func perform(_ op: (UserAccount) throws -> Void) -> Bool {
        guard let user = session.currentUser else { return false }
        do {
            try op(user)
            return true
        } catch {
            errorMessage = userMessage(for: error)
            return false
        }
    }
}
