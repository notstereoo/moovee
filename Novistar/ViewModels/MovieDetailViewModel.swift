import Foundation

@MainActor @Observable
final class MovieDetailViewModel {
    let movie: Movie
    private(set) var detail: Movie?
    private(set) var extras: TitleExtras?
    private(set) var franchise: Franchise?
    /// Кадр для шапки: при каждом заходе на страницу случайный из имеющихся.
    private(set) var pickedHeader: String?
    private(set) var extrasFinished = false
    /// Что с тайтлом делали люди из подписок.
    private(set) var proof: [ProofPerson] = []
    /// Что показывали в прошлый заход (до перезапуска приложения), чтобы не повторяться подряд.
    private static var lastHeader: [Int: String] = [:]
    private(set) var isLoading = false
    private(set) var loadError: String?
    var actionError: String?

    private let catalog: any MovieCatalog
    private let reviewRepository: any ReviewRepository
    private let favoritesRepository: any FavoritesRepository
    private let session: AppSession
    private let socialProof: (any SocialProofService)?

    init(
        movie: Movie, catalog: any MovieCatalog, reviews: any ReviewRepository,
        favorites: any FavoritesRepository, session: AppSession, socialProof: (any SocialProofService)? = nil
    ) {
        self.socialProof = socialProof
        self.movie = movie
        self.catalog = catalog
        self.reviewRepository = reviews
        self.favoritesRepository = favorites
        self.session = session
    }

    var shown: Movie { detail ?? movie }

    /// Пока кадры загружаются — пусто, чтобы картинка не менялась на глазах.
    var headerPath: String? { pickedHeader ?? (extrasFinished ? shown.backdropPath : nil) }

    static func pickHeader(from paths: [String], avoiding last: String?) -> String? {
        paths.filter { $0 != last }.randomElement() ?? paths.first
    }

    // MARK: Каталог

    func load() async {
        guard detail == nil else { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }
        do { detail = try await catalog.details(id: movie.id) } catch is CancellationError {} catch {
            loadError = userMessage(for: error)
        }
    }

    /// Кадры, где смотреть, похожие и прочее. Страница уже показана, эти блоки появляются по мере загрузки.
    func loadExtras() async {
        guard extras == nil else { return }
        let region = Locale.current.region?.identifier ?? "US"
        extras = try? await catalog.extras(id: movie.id, region: region)
        // Только первые (лучшие по оценкам TMDB) кадры.
        let candidates = (extras?.backdrops ?? []).prefix(10).map(\.path)
        pickedHeader = Self.pickHeader(from: Array(candidates), avoiding: Self.lastHeader[movie.id])
        Self.lastHeader[movie.id] = pickedHeader
        extrasFinished = true
        if let ref = extras?.franchise, franchise == nil {
            franchise = try? await catalog.franchise(id: ref.id)
        }
    }

    /// Без сети и без миграции 0018 плашки просто нет: страницу это не должно ломать.
    func loadProof() async {
        guard let socialProof, let people = try? await socialProof.people(for: movie.id) else { return }
        proof = people
    }

    // MARK: Оценки и отзывы

    /// Рейтинг сообщества Novistar (не путать с рейтингом TMDB).
    var communityRating: CommunityRating? {
        _ = reviewRepository.revision
        return reviewRepository.communityRating(forMovie: movie.id)
    }

    var myReview: Review? {
        _ = reviewRepository.revision
        guard let me = session.currentUser else { return nil }
        return reviewRepository.review(by: me, movieID: movie.id)
    }

    /// Отзывы других пользователей (свой показывается отдельно).
    var otherReviews: [Review] {
        _ = reviewRepository.revision
        let myID = session.currentUser?.id
        return reviewRepository.reviews(forMovie: movie.id).filter { $0.author?.id != myID }
    }

    // MARK: Любимые

    var isFavorite: Bool {
        _ = favoritesRepository.revision
        guard let me = session.currentUser else { return false }
        return favoritesRepository.isFavorite(movieID: movie.id, of: me)
    }

    func toggleFavorite() {
        guard let me = session.currentUser else { return }
        do {
            if isFavorite {
                try favoritesRepository.remove(movieID: movie.id, as: me)
            } else {
                try favoritesRepository.add(shown, as: me)
            }
        } catch { actionError = userMessage(for: error) }
    }
}
