import Foundation

/// Подбор фильмов «по-тиндеровски»: очередь карточек из каталога, свайп вправо — в «Saved», влево — не интересно.
@MainActor @Observable
final class DiscoverViewModel {
    enum Phase: Equatable { case intro, loading, swiping, empty, failed(String) }

    /// Подробности карточки, которых нет в списках каталога: длительность, возраст, жанры.
    struct Facts: Equatable {
        var runtime: Int?
        var certification: String?
        var genres: [String] = []
    }

    private(set) var phase: Phase = .intro
    private(set) var queue: [Movie] = []
    private(set) var facts: [Int: Facts] = [:]
    /// Подряд сохранённых в Saved за текущую сессию свайпов.
    private(set) var saveStreak = 0
    var filter = DiscoverFilter()

    private let catalog: any MovieCatalog
    private let collections: any CollectionRepository
    private let reviews: any ReviewRepository
    private let session: AppSession
    private let preferences: PreferencesStore?
    private var page = 0
    private var totalPages = 1
    private var isFetching = false
    private var generation = 0
    private var requested: Set<Int> = []
    private let defaults = UserDefaults.standard
    private static let streakMilestones: Set<Int> = [3, 5, 10]

    init(
        catalog: any MovieCatalog, collections: any CollectionRepository, reviews: any ReviewRepository, session: AppSession,
        preferences: PreferencesStore? = nil
    ) {
        self.preferences = preferences
        self.catalog = catalog
        self.collections = collections
        self.reviews = reviews
        self.session = session
    }

    var current: Movie? { queue.first }
    var upcoming: Movie? { queue.dropFirst().first }

    func communityRating(for movie: Movie) -> CommunityRating? {
        _ = reviews.revision
        return reviews.communityRating(forMovie: movie.id)
    }

    // MARK: Запуск и фильтры

    /// Начало: выбранные жанры (пусто — «удиви меня», учитывая то, что нравилось раньше).
    func start(genres: [Int], series: Bool) {
        filter = DiscoverFilter(series: series)
        filter.genres = genres
        reload()
    }

    func apply(_ newFilter: DiscoverFilter) {
        filter = newFilter
        reload()
    }

    func backToIntro() {
        generation += 1
        queue = []
        saveStreak = 0
        phase = .intro
    }

    private func reload() {
        generation += 1
        queue = []
        page = 0
        totalPages = 1
        isFetching = false
        saveStreak = 0
        phase = .loading
        Task { await fetchMore() }
    }

    // MARK: Свайпы

    func save() {
        guard let movie = current, let me = session.currentUser else { return }
        do {
            try collections.add(movie, to: collections.watchLater(of: me), as: me)
            remember(liked: movie)
            bumpSaveStreak(movie)
        } catch {
            errorMessageToast(error)
        }
        advance(movie)
    }

    func skip() {
        guard let movie = current else { return }
        saveStreak = 0
        // Свайп «нет» — явное «не интересно»: запоминаем на сервере, чтобы не предлагать нигде.
        preferences?.hide(movie)
        advance(movie)
    }

    /// Фильм сохранили в подборку через лист: считаем это симпатией и идём дальше.
    func savedElsewhere() {
        guard let movie = current else { return }
        remember(liked: movie)
        bumpSaveStreak(movie)
        advance(movie)
    }

    private func errorMessageToast(_ error: Error) {
        ToastCenter.shared.show(userMessage(for: error))
    }

    private func bumpSaveStreak(_ movie: Movie) {
        saveStreak += 1
        let message = Self.streakMilestones.contains(saveStreak)
            ? streakToast(for: saveStreak) : String(localized: "Added to Saved")
        SaveFlow.shared.showSaved(movie, message: message)
    }

    private func streakToast(for streak: Int) -> String {
        switch streak {
        case 3: String(localized: "3 in a row — you're cooking")
        case 5: String(localized: "5 streak! Stack looking good")
        case 10: String(localized: "10 saves — absolute menace")
        default: String(localized: "Added to Saved")
        }
    }

    private func advance(_ movie: Movie) {
        markSeen(movie.id)
        if !queue.isEmpty { queue.removeFirst() }
        if queue.isEmpty {
            phase = isFetching || page < totalPages ? .loading : .empty
        }
        if queue.count < 6 { Task { await fetchMore() } }
        prefetchFacts()
    }

    // MARK: Загрузка

    private func fetchMore() async {
        guard !isFetching, page < totalPages || page == 0 else {
            if queue.isEmpty { phase = .empty }
            return
        }
        isFetching = true
        let gen = generation
        var f = effectiveFilter()
        // Первая страница случайная из первых нескольких: подбор не повторяется при каждом входе.
        let next = page == 0 ? Int.random(in: 1...4) : page + 1
        defer { if gen == generation { isFetching = false } }
        do {
            var result = try await catalog.discover(f, page: next)
            if result.results.isEmpty, page == 0, next > 1 {
                f = effectiveFilter()
                result = try await catalog.discover(f, page: 1)
                page = 1
            } else {
                page = next
            }
            guard gen == generation else { return }
            totalPages = max(result.totalPages, page)
            let seen = seenIDs.union(preferences?.hiddenIDs ?? [])
            let known = Set(queue.map(\.id))
            let fresh = result.results.filter { m in
                m.posterPath != nil && !seen.contains(m.id) && !known.contains(m.id)
            }
            queue.append(contentsOf: fresh)
            if queue.isEmpty {
                if page < totalPages {
                    isFetching = false
                    await fetchMore()
                } else {
                    phase = .empty
                }
            } else {
                phase = .swiping
                prefetchFacts()
            }
        } catch {
            guard gen == generation else { return }
            if queue.isEmpty { phase = .failed(userMessage(for: error)) }
        }
    }

    /// Без выбранных жанров подмешиваем те, что пользователь чаще сохранял.
    private func effectiveFilter() -> DiscoverFilter {
        var f = filter
        f.minVotes = max(f.minVotes, f.series ? 80 : 300)
        if f.minRating == 0 { f.minRating = 5.8 }
        if f.genres.isEmpty, f.withCast == nil, let top = tasteGenres.first {
            f.genres = [top]
        }
        return f
    }

    func retry() {
        reload()
    }

    // MARK: Подробности карточки

    func prefetchFacts() {
        for movie in queue.prefix(3) where facts[movie.id] == nil && !requested.contains(movie.id) {
            requested.insert(movie.id)
            Task { await loadFacts(movie) }
        }
    }

    private func loadFacts(_ movie: Movie) async {
        async let detail = try? catalog.details(id: movie.id)
        async let extras = try? catalog.extras(id: movie.id, region: Locale.current.region?.identifier ?? "US")
        let (d, e) = await (detail, extras)
        var f = Facts()
        f.runtime = d?.runtime
        f.genres = (d?.genres ?? movie.genres ?? []).map(\.name)
        f.certification = e?.certification
        facts[movie.id] = f
    }

    // MARK: Память о просмотренном и вкусах

    private var scope: String { session.currentUser?.id.uuidString ?? "guest" }
    private var seenKey: String { "discover.seen.\(scope)" }
    private var tasteKey: String { "discover.taste.\(scope)" }

    private var seenIDs: Set<Int> { Set(defaults.array(forKey: seenKey) as? [Int] ?? []) }

    private func markSeen(_ id: Int) {
        var list = defaults.array(forKey: seenKey) as? [Int] ?? []
        list.append(id)
        defaults.set(Array(list.suffix(2000)), forKey: seenKey)
    }

    /// Жанры по убыванию симпатии.
    private var tasteGenres: [Int] {
        let raw = defaults.dictionary(forKey: tasteKey) as? [String: Int] ?? [:]
        return raw.sorted { $0.value > $1.value }.compactMap { Int($0.key) }
    }

    private func remember(liked movie: Movie) {
        var raw = defaults.dictionary(forKey: tasteKey) as? [String: Int] ?? [:]
        for g in movie.genres ?? [] { raw[String(g.id), default: 0] += 1 }
        defaults.set(raw, forKey: tasteKey)
    }

    /// Забыть пропущенное и сохранённое: подбор начнётся заново.
    func resetHistory() {
        defaults.removeObject(forKey: seenKey)
        reload()
    }
}
