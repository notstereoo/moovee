import Foundation

@MainActor @Observable
final class CollectionDetailViewModel {
    enum Availability: Equatable { case available, removed, privateToViewer }

    let collection: MovieCollection
    var errorMessage: String?
    var query = ""
    var sort: CollectionSort = .added
    /// Компактный вид: маленькая обложка и название в строку, без кнопок — удобно листать длинные подборки.
    var isCompact = false
    /// Выбранные жанры: остаются только фильмы, где есть все выбранные.
    var selectedGenres: Set<String> = []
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
        // У редакционных подборок порядок — это рейтинг (первое место наверху).
        if !collection.editorialKey.isEmpty { self.sort = .manual }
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
    var canInteract: Bool { session.currentUser != nil && !isOwner && !collection.isSystem }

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

    /// Фильмы, добавленные из ленты, хранят только название и постер. Дозагружаем жанры и длительность.
    func backfillMissingDetails() async {
        guard catalog.isConfigured, collection.modelContext != nil else { return }
        var seen = Set<Int>()
        let missing = collection.items.filter { $0.genres.isEmpty && $0.runtime == nil && seen.insert($0.movieID).inserted }
        var changed = false
        for item in missing.prefix(40) {
            if Task.isCancelled { break }
            guard let movie = try? await catalog.details(id: item.movieID) else { continue }
            let names = (movie.genres ?? []).map(\.name).joined(separator: "|")
            for it in collection.items where it.movieID == item.movieID {
                it.genres = names
                it.runtime = movie.runtime
                changed = true
            }
        }
        if changed { try? collection.modelContext?.save() }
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

    /// Фильмы с учётом поиска и выбранной сортировки.
    var movies: [Movie] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return collection.items(sortedBy: sort)
            .filter { q.isEmpty || $0.title.localizedCaseInsensitiveContains(q) }
            .filter { selectedGenres.isEmpty || selectedGenres.isSubset(of: Set($0.genres.split(separator: "|").map(String.init))) }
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
