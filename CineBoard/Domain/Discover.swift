import Foundation

// MARK: - Фильтры подбора

enum DiscoverSort: String, Codable, CaseIterable, Identifiable, Sendable {
    case popularity, rating, newest, boxOffice
    var id: String { rawValue }

    var title: String {
        switch self {
        case .popularity: String(localized: "Popular")
        case .rating: String(localized: "Top rated")
        case .newest: String(localized: "Newest")
        case .boxOffice: String(localized: "Box office")
        }
    }
}

/// Условия подбора фильмов или сериалов в каталоге: жанры, годы, рейтинг, длительность, язык, порядок.
struct DiscoverFilter: Hashable, Codable, Sendable {
    var series = false
    var genres: [Int] = []
    var yearFrom: Int?
    var yearTo: Int?
    var minRating: Double = 0
    /// Минимум голосов: отсекает «10 из 10» у фильмов с парой оценок.
    var minVotes: Int = 0
    var sort: DiscoverSort = .popularity
    var minRuntime: Int?
    var maxRuntime: Int?
    /// Язык оригинала, например `ko`.
    var language: String?
    /// Вышли за последние N дней / выйдут в ближайшие N дней.
    var releasedWithinDays: Int?
    var upcomingWithinDays: Int?

    /// Сколько условий задано (для значка на кнопке фильтров).
    var activeCount: Int {
        var n = 0
        if !genres.isEmpty { n += 1 }
        if yearFrom != nil || yearTo != nil { n += 1 }
        if minRating > 0 { n += 1 }
        if sort != .popularity { n += 1 }
        if minRuntime != nil || maxRuntime != nil { n += 1 }
        if language != nil { n += 1 }
        return n
    }

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    private static func day(_ date: Date) -> String { dateFormat.string(from: date) }

    /// Параметры запроса `/discover/movie` или `/discover/tv`.
    func queryItems(today: Date = .now) -> [URLQueryItem] {
        var items: [URLQueryItem] = [URLQueryItem(name: "include_adult", value: "false")]
        let dateKey = series ? "first_air_date" : "primary_release_date"
        if !genres.isEmpty { items.append(.init(name: "with_genres", value: genres.map(String.init).joined(separator: ","))) }

        var from: String? = yearFrom.map { "\($0)-01-01" }
        var to: String? = yearTo.map { "\($0)-12-31" }
        let cal = Calendar(identifier: .gregorian)
        if let days = releasedWithinDays {
            from = Self.day(cal.date(byAdding: .day, value: -days, to: today) ?? today)
            to = Self.day(today)
        }
        if let days = upcomingWithinDays {
            from = Self.day(cal.date(byAdding: .day, value: 1, to: today) ?? today)
            to = Self.day(cal.date(byAdding: .day, value: days, to: today) ?? today)
        }
        // «Новинки» не должны включать ещё не вышедшее.
        if sort == .newest, to == nil { to = Self.day(today) }
        if let from { items.append(.init(name: "\(dateKey).gte", value: from)) }
        if let to { items.append(.init(name: "\(dateKey).lte", value: to)) }

        if minRating > 0 { items.append(.init(name: "vote_average.gte", value: String(format: "%.1f", minRating))) }
        let votes = minVotes > 0 ? minVotes : (sort == .rating ? (series ? 150 : 400) : 0)
        if votes > 0 { items.append(.init(name: "vote_count.gte", value: String(votes))) }
        if let minRuntime { items.append(.init(name: "with_runtime.gte", value: String(minRuntime))) }
        if let maxRuntime { items.append(.init(name: "with_runtime.lte", value: String(maxRuntime))) }
        if let language { items.append(.init(name: "with_original_language", value: language)) }

        let sortKey: String
        switch sort {
        case .popularity: sortKey = "popularity.desc"
        case .rating: sortKey = "vote_average.desc"
        case .newest: sortKey = "\(dateKey).desc"
        case .boxOffice: sortKey = series ? "popularity.desc" : "revenue.desc"
        }
        items.append(.init(name: "sort_by", value: sortKey))
        return items
    }

    /// Стабильный ключ для кэша: одинаковые условия в один день дают один ключ.
    func cacheKey(page: Int, today: Date = .now) -> String {
        let q = queryItems(today: today).map { "\($0.name)=\($0.value ?? "")" }.joined(separator: "&")
        return "v1-en-discover-\(series ? "tv" : "movie")-\(q)-\(page)"
    }
}

// MARK: - Справочники

struct GenreOption: Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
}

enum DiscoverOptions {
    static let movieGenres: [GenreOption] = [
        (28, "Action"), (12, "Adventure"), (16, "Animation"), (35, "Comedy"), (80, "Crime"), (99, "Documentary"),
        (18, "Drama"), (10751, "Family"), (14, "Fantasy"), (36, "History"), (27, "Horror"), (10402, "Music"),
        (9648, "Mystery"), (10749, "Romance"), (878, "Science Fiction"), (53, "Thriller"), (10752, "War"), (37, "Western"),
    ].map { GenreOption(id: $0.0, name: $0.1) }

    static let seriesGenres: [GenreOption] = [
        (10759, "Action & Adventure"), (16, "Animation"), (35, "Comedy"), (80, "Crime"), (99, "Documentary"),
        (18, "Drama"), (10751, "Family"), (10762, "Kids"), (9648, "Mystery"), (10764, "Reality"),
        (10765, "Sci-Fi & Fantasy"), (10768, "War & Politics"), (37, "Western"),
    ].map { GenreOption(id: $0.0, name: $0.1) }

    static func genres(series: Bool) -> [GenreOption] { series ? seriesGenres : movieGenres }

    static let languages: [(code: String, name: String)] = [
        ("en", "English"), ("ko", "Korean"), ("ja", "Japanese"), ("fr", "French"), ("es", "Spanish"),
        ("de", "German"), ("it", "Italian"), ("hi", "Hindi"), ("zh", "Chinese"), ("ru", "Russian"), ("tr", "Turkish"),
    ]

    static var years: [Int] {
        let current = Calendar.current.component(.year, from: .now)
        return Array((1950...current + 1).reversed())
    }
}

// MARK: - Источники списков и готовые подборки

/// Откуда берётся список: «в тренде» или подбор по условиям.
enum ListSource: Hashable, Sendable {
    case trending(series: Bool)
    case discover(DiscoverFilter)
}

/// Готовая подборка редакции: название, оформление и условия подбора в каталоге.
struct CuratedCollection: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let themeID: String
    let filter: DiscoverFilter

    var theme: CollectionTheme { CollectionTheme.all.first { $0.id == themeID } ?? CollectionTheme.all[0] }
}

extension CuratedCollection {
    private static func make(
        _ id: String, _ title: String, _ subtitle: String, _ theme: String, series: Bool = false,
        _ configure: (inout DiscoverFilter) -> Void
    ) -> CuratedCollection {
        var filter = DiscoverFilter(series: series)
        configure(&filter)
        return CuratedCollection(id: "\(series ? "tv" : "movie")-\(id)", title: title, subtitle: subtitle, themeID: theme, filter: filter)
    }

    static let movies: [CuratedCollection] = [
        make("top", "Top rated of all time", "The best-reviewed films ever", "gold") { $0.sort = .rating; $0.minVotes = 5000 },
        make("popular", "Most popular right now", "What everyone is watching", "sunset") { $0.sort = .popularity },
        make("horror", "Top horror", "Best scares, ranked", "crimson") { $0.genres = [27]; $0.sort = .rating; $0.minVotes = 1500 },
        make("scifi", "Sci-fi essentials", "Other worlds and big ideas", "indigo") { $0.genres = [878]; $0.sort = .rating; $0.minVotes = 2500 },
        make("comedy", "Comedies to rewatch", "Laughs guaranteed", "amber") { $0.genres = [35]; $0.sort = .rating; $0.minVotes = 2500 },
        make("thriller", "Edge-of-your-seat thrillers", "Tension from start to finish", "ember") { $0.genres = [53]; $0.sort = .rating; $0.minVotes = 2500 },
        make("animation", "Animation worth your evening", "Hand-drawn and digital worlds", "sky") { $0.genres = [16]; $0.sort = .rating; $0.minVotes = 2000 },
        make("romance", "Romance for a rainy night", "Love stories that last", "rose") { $0.genres = [10749]; $0.sort = .rating; $0.minVotes = 2000 },
        make("drama", "Powerful dramas", "Films that stay with you", "midnight") { $0.genres = [18]; $0.sort = .rating; $0.minVotes = 5000 },
        make("crime", "Crime and heists", "Clever plans, bad decisions", "ink") { $0.genres = [80]; $0.sort = .rating; $0.minVotes = 3000 },
        make("war", "War cinema", "Courage and cost", "moss") { $0.genres = [10752]; $0.sort = .rating; $0.minVotes = 1500 },
        make("western", "Dust and revolvers", "The best westerns", "clay") { $0.genres = [37]; $0.sort = .rating; $0.minVotes = 800 },
        make("fantasy", "Fantasy adventures", "Magic, quests and dragons", "violet") { $0.genres = [14]; $0.sort = .rating; $0.minVotes = 2500 },
        make("mystery", "Mysteries to solve", "Who did it?", "plum") { $0.genres = [9648]; $0.sort = .rating; $0.minVotes = 2000 },
        make("family", "Family movie night", "For all ages", "mint") { $0.genres = [10751]; $0.sort = .rating; $0.minVotes = 2000 },
        make("doc", "Documentaries", "True stories, well told", "teal") { $0.genres = [99]; $0.sort = .rating; $0.minVotes = 300 },
        make("music", "Music on screen", "Stories told in song", "magenta") { $0.genres = [10402]; $0.sort = .rating; $0.minVotes = 800 },
        make("history", "History comes alive", "Real events on screen", "stone") { $0.genres = [36]; $0.sort = .rating; $0.minVotes = 1500 },
        make("90s", "Classics of the 90s", "A golden decade", "peach") { $0.yearFrom = 1990; $0.yearTo = 1999; $0.sort = .rating; $0.minVotes = 3000 },
        make("80s", "Hits of the 80s", "Neon, synths and blockbusters", "magenta") { $0.yearFrom = 1980; $0.yearTo = 1989; $0.sort = .rating; $0.minVotes = 2000 },
        make("2000s", "The 2000s", "Films that defined the decade", "ocean") { $0.yearFrom = 2000; $0.yearTo = 2009; $0.sort = .rating; $0.minVotes = 4000 },
        make("2010s", "The 2010s", "Modern favourites", "lagoon") { $0.yearFrom = 2010; $0.yearTo = 2019; $0.sort = .rating; $0.minVotes = 5000 },
        make("gems", "Hidden gems", "Great films you may have missed", "sage") { $0.sort = .rating; $0.minRating = 7.6; $0.minVotes = 600 },
        make("short", "Under 90 minutes", "Great stories, short runtime", "lime") { $0.maxRuntime = 90; $0.sort = .rating; $0.minVotes = 1500 },
        make("korean", "Korean cinema", "From Seoul with love", "coral") { $0.language = "ko"; $0.sort = .rating; $0.minVotes = 600 },
        make("japan", "Japanese cinema", "Anime and live action", "cherry") { $0.language = "ja"; $0.sort = .rating; $0.minVotes = 800 },
        make("boxoffice", "Box office giants", "The biggest hits ever", "graphite") { $0.sort = .boxOffice },
    ]

    static let series: [CuratedCollection] = [
        make("top", "Top rated series", "The best-reviewed shows", "gold", series: true) { $0.sort = .rating; $0.minVotes = 1500 },
        make("popular", "Most popular series", "What everyone is binging", "sunset", series: true) { $0.sort = .popularity },
        make("crime", "Crime dramas", "Detectives and gangsters", "ink", series: true) { $0.genres = [80]; $0.sort = .rating; $0.minVotes = 800 },
        make("scifi", "Sci-fi & fantasy", "Worlds to get lost in", "indigo", series: true) { $0.genres = [10765]; $0.sort = .rating; $0.minVotes = 800 },
        make("comedy", "Comedy series", "Laugh track optional", "amber", series: true) { $0.genres = [35]; $0.sort = .rating; $0.minVotes = 800 },
        make("anime", "Anime", "From Japan with imagination", "cherry", series: true) { $0.genres = [16]; $0.language = "ja"; $0.sort = .rating; $0.minVotes = 300 },
        make("drama", "Prestige dramas", "Television at its best", "midnight", series: true) { $0.genres = [18]; $0.sort = .rating; $0.minVotes = 1500 },
        make("doc", "Documentary series", "True stories in chapters", "teal", series: true) { $0.genres = [99]; $0.sort = .rating; $0.minVotes = 150 },
        make("korean", "Korean dramas", "K-drama favourites", "coral", series: true) { $0.language = "ko"; $0.sort = .rating; $0.minVotes = 200 },
        make("mystery", "Mystery series", "Puzzles and twists", "plum", series: true) { $0.genres = [9648]; $0.sort = .rating; $0.minVotes = 600 },
        make("family", "Family series", "Something for everyone", "mint", series: true) { $0.genres = [10751]; $0.sort = .rating; $0.minVotes = 300 },
        make("gems", "Hidden gems", "Great shows you may have missed", "sage", series: true) { $0.sort = .rating; $0.minRating = 8.0; $0.minVotes = 200 },
    ]

    static func all(series: Bool) -> [CuratedCollection] { series ? self.series : movies }
}

// MARK: - Секции ленты

/// Одна секция ленты: ряд постеров или блок готовых подборок.
enum FeedSection: Hashable, Sendable, Identifiable {
    case row(id: String, title: String, source: ListSource)
    case collections(ids: [String])

    var id: String {
        switch self {
        case .row(let id, _, _): id
        case .collections(let ids): "collections-" + ids.joined(separator: ",")
        }
    }

    static func sections(series: Bool) -> [FeedSection] {
        func discover(_ configure: (inout DiscoverFilter) -> Void) -> ListSource {
            var f = DiscoverFilter(series: series)
            configure(&f)
            return .discover(f)
        }
        let kind = series ? "tv" : "movie"
        if series {
            return [
                .row(id: "tv-trending", title: String(localized: "Trending now"), source: .trending(series: true)),
                .row(id: "tv-new", title: String(localized: "New series"), source: discover { $0.sort = .newest; $0.releasedWithinDays = 90 }),
                .collections(ids: ["tv-top", "tv-crime", "tv-scifi"]),
                .row(id: "tv-top-rated", title: String(localized: "Top rated"), source: discover { $0.sort = .rating }),
                .row(id: "tv-anime", title: String(localized: "Anime"), source: discover { $0.genres = [16]; $0.language = "ja"; $0.sort = .rating; $0.minVotes = 300 }),
                .collections(ids: ["tv-comedy", "tv-drama", "tv-korean"]),
                .row(id: "tv-gems", title: String(localized: "Hidden gems"), source: discover { $0.sort = .rating; $0.minRating = 8.0; $0.minVotes = 200 }),
            ]
        }
        return [
            .row(id: "\(kind)-trending", title: String(localized: "Trending now"), source: .trending(series: false)),
            .row(id: "\(kind)-new", title: String(localized: "New releases"), source: discover { $0.sort = .newest; $0.releasedWithinDays = 60 }),
            .collections(ids: ["movie-top", "movie-horror", "movie-scifi"]),
            .row(id: "\(kind)-top-rated", title: String(localized: "Top rated of all time"), source: discover { $0.sort = .rating; $0.minVotes = 5000 }),
            .row(id: "\(kind)-soon", title: String(localized: "Coming soon"), source: discover { $0.upcomingWithinDays = 120 }),
            .collections(ids: ["movie-thriller", "movie-comedy", "movie-animation"]),
            .row(id: "\(kind)-gems", title: String(localized: "Hidden gems"), source: discover { $0.sort = .rating; $0.minRating = 7.6; $0.minVotes = 600 }),
            .row(id: "\(kind)-short", title: String(localized: "Under 90 minutes"), source: discover { $0.maxRuntime = 90; $0.sort = .rating; $0.minVotes = 1500 }),
        ]
    }
}
