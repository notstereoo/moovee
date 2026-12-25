import Foundation
import Observation

/// Один персональный ряд главной («Для вас» или «С любимыми актёрами»).
@MainActor @Observable
final class RecommendationFeed {
    private(set) var titles: [RecommendedTitle] = []
    private(set) var mode: TasteMode = .popular
    private(set) var isLoaded = false

    /// «Не интересно» убирает из ряда сразу.
    func remove(_ movieID: Int) { titles.removeAll { $0.id == movieID } }

    func apply(_ page: RecommendationPage) {
        titles = page.titles
        mode = page.mode
        isLoaded = true
    }
}

/// Берёт рекомендации на сервере. Если сервер недоступен — последний полученный список этого пользователя,
/// а если его нет — популярное (и честно не называет его персональным).
@MainActor @Observable
final class RecommendationCenter {
    @ObservationIgnored private let service: (any RecommendationService)?
    @ObservationIgnored private let catalog: any MovieCatalog
    @ObservationIgnored private let cache: any CatalogCacheStore
    @ObservationIgnored private let preferences: PreferencesStore
    @ObservationIgnored private let excluded: (UUID) -> Set<Int>
    @ObservationIgnored private let now: () -> Date
    private var userID: UUID?
    @ObservationIgnored private var feeds: [String: RecommendationFeed] = [:]
    @ObservationIgnored private var loadedAt: [String: Date] = [:]
    @ObservationIgnored private var loading: Set<String> = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var rotation = PickRotation()
    /// Растёт при смене предпочтений: ряды перечитываются.
    private(set) var revision = 0

    /// Как часто ряд перечитывается сам.
    static let lifetime: TimeInterval = 60
    /// Короче этого ряд не делаем: лучше повторить давно показанное.
    static let rowMinimum = 14

    init(
        service: (any RecommendationService)?, catalog: any MovieCatalog, cache: any CatalogCacheStore,
        preferences: PreferencesStore, excluded: @escaping (UUID) -> Set<Int>, now: @escaping () -> Date = Date.init,
        defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults
        self.service = service
        self.catalog = catalog
        self.cache = cache
        self.preferences = preferences
        self.excluded = excluded
        self.now = now
    }

    /// Списки другого аккаунта не должны мелькнуть даже на миг.
    func activate(userID id: UUID?) {
        guard userID != id else { return }
        userID = id
        feeds = [:]
        loadedAt = [:]
        loading = []
        rotation = id.flatMap { defaults.data(forKey: rotationKey($0)) }
            .flatMap { try? JSONDecoder().decode(PickRotation.self, from: $0) } ?? PickRotation()
        rotation.prune(at: now())
        revision += 1
    }

    // MARK: Ротация рядов

    private func rotationKey(_ user: UUID) -> String { "reco.rotation.\(user.uuidString)" }

    /// Постер ряда был на экране.
    func markSeen(_ movieID: Int) {
        rotation.seen(movieID, at: now())
        saveRotation()
    }

    /// Открыли страницу названия — откуда угодно.
    func markOpened(_ movieID: Int) {
        rotation.opened(movieID, at: now())
        saveRotation()
    }

    private func saveRotation() {
        guard let userID, let data = try? JSONEncoder().encode(rotation) else { return }
        defaults.set(data, forKey: rotationKey(userID))
    }

    private func key(_ kind: RecommendationKind, _ series: Bool) -> String { "\(kind.rawValue)-\(series ? "tv" : "movie")" }
    private func cacheKey(_ key: String, _ user: UUID) -> String { "reco-v1-\(user.uuidString)-\(key)" }

    func feed(_ kind: RecommendationKind, series: Bool) -> RecommendationFeed {
        _ = revision
        let key = key(kind, series)
        if let existing = feeds[key] { return existing }
        let feed = RecommendationFeed()
        feeds[key] = feed
        return feed
    }

    /// Загружает ряд, если он ещё не загружен или устарел. `force` — пересчитать на сервере прямо сейчас.
    func load(_ kind: RecommendationKind, series: Bool, force: Bool = false) async {
        let key = key(kind, series)
        let feed = feed(kind, series: series)
        if !force, let at = loadedAt[key], now().timeIntervalSince(at) < Self.lifetime { return }
        guard !loading.contains(key) else { return }
        loading.insert(key)
        let user = userID
        defer { loading.remove(key) }
        do {
            var page = try await page(kind, series: series, page: 1, refresh: force)
            guard user == userID else { return }
            page.titles = rotation.arrange(page.titles, minimum: Self.rowMinimum, at: now(), id: \.id)
            feed.apply(page)
            loadedAt[key] = now()
            // Сервер считает новый список: заберём его чуть позже.
            if page.stale { loadedAt[key] = now().addingTimeInterval(8 - Self.lifetime) }
        } catch is CancellationError {
        } catch {
            guard user == userID else { return }
            feed.apply(RecommendationPage(mode: .popular, titles: [], page: 1, totalPages: 1))
        }
    }

    /// Всё загруженное пора перечитать (сменились предпочтения, прошёл опросник).
    func invalidate() {
        loadedAt = [:]
        revision += 1
    }

    /// Страница списка: сервер → сохранённая копия → популярное.
    func page(_ kind: RecommendationKind, series: Bool, page number: Int, refresh: Bool = false) async throws
        -> RecommendationPage
    {
        let key = key(kind, series)
        let user = userID
        if let service, let user {
            do {
                var result = try await service.titles(kind, series: series, page: number, refresh: refresh && number == 1)
                if number == 1, let data = try? JSONEncoder().encode(result) { cache.store(data, for: cacheKey(key, user)) }
                result.titles = filtered(result.titles, user: user)
                return result
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if number == 1, let data = cache.data(for: cacheKey(key, user)),
                    var saved = try? JSONDecoder().decode(RecommendationPage.self, from: data)
                {
                    saved.titles = filtered(saved.titles, user: user)
                    saved.totalPages = 1
                    return saved
                }
                // Следующую страницу сохранить неоткуда — пусть список предложит повторить.
                if number > 1 { throw error }
            }
        }
        // Без сервера «фильмы с любимыми актёрами» не из чего собрать.
        guard kind == .picks else { return RecommendationPage(mode: .popular, titles: [], page: 1, totalPages: 1) }
        var filter = DiscoverFilter(series: series)
        filter.releasedWithinDays = 540
        filter.minVotes = series ? 80 : 200
        let popular = try await catalog.discover(filter, page: number)
        return RecommendationPage(
            mode: .popular,
            titles: filtered(popular.results.filter { $0.posterPath != nil }.map { RecommendedTitle(movie: $0) }, user: user),
            page: number, totalPages: popular.totalPages)
    }

    private func filtered(_ titles: [RecommendedTitle], user: UUID?) -> [RecommendedTitle] {
        var skip = preferences.hiddenIDs
        if let user { skip.formUnion(excluded(user)) }
        return titles.filter { !skip.contains($0.id) }
    }
}
