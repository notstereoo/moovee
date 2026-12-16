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
        var trailerKey: String?
    }

    private(set) var phase: Phase = .intro
    private(set) var queue: [Movie] = []
    private(set) var facts: [Int: Facts] = [:]
    /// Подряд сохранённых в Saved за текущую сессию свайпов.
    private(set) var saveStreak = 0
    /// Сколько карточек пролистано в текущей сессии (save + skip).
    private(set) var browseCount = 0
    /// Инкремент при milestone browse — UI вешает fire-burst.
    private(set) var browseMilestoneTick = 0
    /// Можно вернуть последнюю карточку (после skip/save).
    var canUndo: Bool { undoItem != nil }
    var filter = DiscoverFilter()

    private enum UndoKind { case skip, save }
    private var undoItem: (movie: Movie, kind: UndoKind)?

    private let catalog: any MovieCatalog
    private let collections: any CollectionRepository
    private let reviews: any ReviewRepository
    private let session: AppSession
    private let preferences: PreferencesStore?
    private let favorites: (any FavoritesRepository)?
    private var page = 0
    private var totalPages = 1
    private var isFetching = false
    private var generation = 0
    private var requested: Set<Int> = []
    private let defaults = UserDefaults.standard
    private static let streakMilestones: Set<Int> = [3, 5, 10]
    private static let browseMilestones: Set<Int> = [10, 25, 50]

    init(
        catalog: any MovieCatalog, collections: any CollectionRepository, reviews: any ReviewRepository, session: AppSession,
        preferences: PreferencesStore? = nil, favorites: (any FavoritesRepository)? = nil
    ) {
        self.preferences = preferences
        self.favorites = favorites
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
        browseCount = 0
        undoItem = nil
        phase = .intro
    }

    private func reload() {
        generation += 1
        queue = []
        page = 0
        totalPages = 1
        isFetching = false
        saveStreak = 0
        browseCount = 0
        undoItem = nil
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
            confirmSaved(movie)
        } catch {
            errorMessageToast(error)
        }
        advance(movie, kind: .save)
    }

    func skip() {
        guard let movie = current else { return }
        saveStreak = 0
        // Свайп «нет» — явное «не интересно»: запоминаем на сервере, чтобы не предлагать нигде.
        preferences?.hide(movie)
        countSkipped(movie, by: 1)
        advance(movie, kind: .skip)
    }

    /// Фильм сохранили в подборку через лист: считаем это симпатией и идём дальше.
    func savedElsewhere() {
        guard let movie = current else { return }
        remember(liked: movie)
        bumpSaveStreak(movie)
        advance(movie, kind: .save)
    }

    /// Вернуть последнюю карточку в колоду.
    func undo() {
        guard let item = undoItem else { return }
        ToastCenter.shared.dismiss()
        switch item.kind {
        case .skip:
            preferences?.restore(item.movie.id)
            countSkipped(item.movie, by: -1)
        case .save:
            if let me = session.currentUser {
                try? collections.remove(movieID: item.movie.id, from: collections.watchLater(of: me), as: me)
            }
            if saveStreak > 0 { saveStreak -= 1 }
        }
        unmarkSeen(item.movie.id)
        if browseCount > 0 { browseCount -= 1 }
        queue.insert(item.movie, at: 0)
        undoItem = nil
        phase = .swiping
        prefetchFacts()
        prefetchPosters()
    }

    private func errorMessageToast(_ error: Error) {
        ToastCenter.shared.show(userMessage(for: error))
    }

    private func bumpSaveStreak(_ movie: Movie) {
        saveStreak += 1
    }

    /// Короткое «сохранено» с кнопкой «Change»; на серии сохранений вместо обычного текста — поздравление.
    private func confirmSaved(_ movie: Movie) {
        let message = Self.streakMilestones.contains(saveStreak)
            ? streakToast(for: saveStreak) : String(localized: "Added to Saved")
        SaveFlow.shared.showSaved(movie, message: message)
    }

    private func streakToast(for streak: Int) -> String {
        switch streak {
        case 3: String(localized: "3 in a row — you're cooking")
        case 5: String(localized: "5 streak! Stack looking good")
        case 10: String(localized: "10 saves — absolute menace")
        default: String(localized: "Nice")
        }
    }

    private func advance(_ movie: Movie, kind: UndoKind) {
        undoItem = (movie, kind)
        markSeen(movie.id)
        browseCount += 1
        if Self.browseMilestones.contains(browseCount) {
            browseMilestoneTick += 1
            // Не перебиваем подсказку о сохранении: в ней кнопка «Change».
            if kind == .skip { ToastCenter.shared.show(browseToast(for: browseCount)) }
        }
        if !queue.isEmpty { queue.removeFirst() }
        // Пока листали, фильм могли сохранить или отметить просмотренным на его странице.
        let taken = excludedIDs
        queue.removeAll { taken.contains($0.id) }
        if queue.isEmpty {
            phase = isFetching || page < totalPages ? .loading : .empty
        }
        // Держим запас карточек и картинок, чтобы не мигал пустой экран.
        if queue.count < 8 { Task { await fetchMore() } }
        prefetchFacts()
        prefetchPosters()
    }

    private func browseToast(for count: Int) -> String {
        switch count {
        case 10: String(localized: "10 deep — you're on fire")
        case 25: String(localized: "25 cards — unstoppable")
        case 50: String(localized: "50 swipes — legend mode")
        default: String(localized: "Keep going")
        }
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
            let seen = seenIDs.union(excludedIDs)
            let muted = Set(mutedGenres)
            let known = Set(queue.map(\.id))
            let fresh = result.results.filter { m in
                m.posterPath != nil && !seen.contains(m.id) && !known.contains(m.id)
                    && muted.isDisjoint(with: m.genreIds ?? [])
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
                prefetchFacts()
                // Ждём первые постеры до показа колоды — без вспышки пустого кадра.
                await ImageCache.shared.prefetchPostersAwait(queue.prefix(4).map(\.posterPath), size: .w780)
                ImageCache.shared.prefetchPosters(queue.prefix(4).map(\.posterPath), size: .w342)
                guard gen == generation else { return }
                phase = .swiping
                // Если после фильтрации запас тонкий — сразу догружаем ещё страницу.
                if queue.count < 8, page < totalPages {
                    isFetching = false
                    await fetchMore()
                }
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
        let muted = mutedGenres
        if f.genres.isEmpty, f.withCast == nil, let top = tasteGenres.first(where: { !muted.contains($0) }) {
            f.genres = [top]
        }
        f.excludedGenres = muted.isEmpty ? nil : muted
        return f
    }

    func retry() {
        reload()
    }

    // MARK: Подробности карточки

    func prefetchFacts() {
        for movie in queue.prefix(4) where facts[movie.id] == nil && !requested.contains(movie.id) {
            requested.insert(movie.id)
            Task { await loadFacts(movie) }
        }
    }

    /// 3–4 следующих постера в ImageCache, чтобы смена карточки была без серой вспышки.
    func prefetchPosters() {
        let paths = queue.prefix(4).map(\.posterPath)
        ImageCache.shared.prefetchPosters(paths, size: .w780)
        // Маленький размер для фона тоже — backdrop не тормозит.
        ImageCache.shared.prefetchPosters(paths, size: .w342)
    }

    private func loadFacts(_ movie: Movie) async {
        async let detail = try? catalog.details(id: movie.id)
        async let extras = try? catalog.extras(id: movie.id, region: Locale.current.region?.identifier ?? "US")
        let (d, e) = await (detail, extras)
        var f = Facts()
        f.runtime = d?.runtime
        f.genres = (d?.genres ?? movie.genres ?? []).map(\.name)
        f.certification = e?.certification
        f.trailerKey = e?.trailer?.key
        facts[movie.id] = f
    }

    // MARK: Память о просмотренном и вкусах

    /// Всё, что уже есть у пользователя или отклонено: в колоду не попадает.
    private var excludedIDs: Set<Int> {
        var ids = preferences?.hiddenIDs ?? []
        guard let me = session.currentUser else { return ids }
        let lists = collections.collections(ownedBy: me)
            + [collections.existingWatchLater(of: me), collections.existingWatched(of: me)].compactMap { $0 }
        ids.formUnion(lists.flatMap { $0.items.map(\.movieID) })
        ids.formUnion(favorites?.favorites(of: me).map(\.movieID) ?? [])
        ids.formUnion(reviews.reviews(by: me).map(\.movieID))
        return ids
    }

    /// Мультфильмы и семейное показываем, только если жанр выбран или такое чаще сохраняют, чем пропускают.
    private var mutedGenres: [Int] {
        let optIn = DiscoverOptions.optInGenres
        guard Set(filter.genres).isDisjoint(with: optIn) else { return [] }
        let liked = defaults.dictionary(forKey: tasteKey) as? [String: Int] ?? [:]
        let skipped = defaults.dictionary(forKey: skippedKey) as? [String: Int] ?? [:]
        return optIn.filter { id in
            let yes = liked[String(id), default: 0]
            return yes < 2 || yes <= skipped[String(id), default: 0]
        }
    }

    private var skippedKey: String { "discover.skipped.\(scope)" }

    private func countSkipped(_ movie: Movie, by step: Int) {
        var raw = defaults.dictionary(forKey: skippedKey) as? [String: Int] ?? [:]
        for id in movie.genreIds ?? [] { raw[String(id)] = max(0, raw[String(id), default: 0] + step) }
        defaults.set(raw, forKey: skippedKey)
    }

    private var scope: String { session.currentUser?.id.uuidString ?? "guest" }
    private var seenKey: String { "discover.seen.\(scope)" }
    private var tasteKey: String { "discover.taste.\(scope)" }

    private var seenIDs: Set<Int> { Set(defaults.array(forKey: seenKey) as? [Int] ?? []) }

    private func markSeen(_ id: Int) {
        var list = defaults.array(forKey: seenKey) as? [Int] ?? []
        list.append(id)
        defaults.set(Array(list.suffix(2000)), forKey: seenKey)
    }

    private func unmarkSeen(_ id: Int) {
        var list = defaults.array(forKey: seenKey) as? [Int] ?? []
        list.removeAll { $0 == id }
        defaults.set(list, forKey: seenKey)
    }

    /// Жанры по убыванию симпатии.
    private var tasteGenres: [Int] {
        let raw = defaults.dictionary(forKey: tasteKey) as? [String: Int] ?? [:]
        return raw.sorted { $0.value > $1.value }.compactMap { Int($0.key) }
    }

    private func remember(liked movie: Movie) {
        var raw = defaults.dictionary(forKey: tasteKey) as? [String: Int] ?? [:]
        for id in movie.genreIds ?? movie.genres?.map(\.id) ?? [] where id != 0 { raw[String(id), default: 0] += 1 }
        defaults.set(raw, forKey: tasteKey)
    }

    /// Забыть пропущенное и сохранённое: подбор начнётся заново.
    func resetHistory() {
        defaults.removeObject(forKey: seenKey)
        reload()
    }
}
