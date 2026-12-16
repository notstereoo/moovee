import Foundation
import SwiftUI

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
    /// Жанры, которых не должно быть в выдаче.
    var excludedGenres: [Int]?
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
    /// Актёр (id в TMDB): только фильмы, где он снимался.
    var withCast: Int?
    /// Верхняя граница возрастного рейтинга (США: G, PG, PG-13, R, NC-17). Только для фильмов.
    var maxCertification: String?

    /// Сколько условий задано (для значка на кнопке фильтров).
    var activeCount: Int {
        var n = 0
        if !genres.isEmpty { n += 1 }
        if yearFrom != nil || yearTo != nil { n += 1 }
        if minRating > 0 { n += 1 }
        if sort != .popularity { n += 1 }
        if minRuntime != nil || maxRuntime != nil { n += 1 }
        if language != nil { n += 1 }
        if withCast != nil { n += 1 }
        if maxCertification != nil { n += 1 }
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

        if let excludedGenres, !excludedGenres.isEmpty {
            // «|» — исключить фильм с любым из этих жанров.
            items.append(.init(name: "without_genres", value: excludedGenres.map(String.init).joined(separator: "|")))
        }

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
        if let withCast, !series { items.append(.init(name: "with_cast", value: String(withCast))) }
        if let maxCertification, !series {
            items.append(.init(name: "certification_country", value: "US"))
            items.append(.init(name: "certification.lte", value: maxCertification))
        }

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

    /// Мультфильмы, семейное и детское: без явного интереса пользователя не предлагаются.
    static let optInGenres = [16, 10751, 10762]

    static func genres(series: Bool) -> [GenreOption] { series ? seriesGenres : movieGenres }

    /// Эмодзи-префикс для жанровых чипов в Discover.
    static func genreEmoji(id: Int) -> String {
        switch id {
        case 28, 10759: "💥"
        case 12: "🧭"
        case 16: "✨"
        case 35: "😂"
        case 80: "🔫"
        case 99: "🎥"
        case 18: "🎭"
        case 10751: "🏠"
        case 14, 10765: "🐉"
        case 36: "📜"
        case 27: "👻"
        case 10402: "🎵"
        case 9648: "🔍"
        case 10749: "💕"
        case 878: "🚀"
        case 53: "😱"
        case 10752, 10768: "⚔️"
        case 37: "🤠"
        case 10762: "🧒"
        case 10764: "📺"
        default: "🎬"
        }
    }

    /// Типографика плиток жанра — вайб без эмодзи.
    static func genreFont(id: Int) -> Font {
        switch id {
        case 28, 10759, 53, 10752, 10768:
            .system(size: 15, weight: .black, design: .default)
        case 18, 36, 99:
            .system(size: 16, weight: .semibold, design: .serif)
        case 35, 10751, 10762, 16:
            .system(size: 16, weight: .bold, design: .rounded)
        case 27, 80, 9648:
            .system(size: 15, weight: .heavy, design: .monospaced)
        case 10749, 10402, 14, 10765:
            .system(size: 16, weight: .medium, design: .serif)
        case 878, 12:
            .system(size: 14, weight: .heavy, design: .rounded)
        case 37, 10764:
            .system(size: 15, weight: .bold, design: .default)
        default:
            .system(size: 15, weight: .semibold, design: .default)
        }
    }

    static var yearBounds: ClosedRange<Int> {
        let current = Calendar.current.component(.year, from: .now)
        return 1950...(current + 1)
    }

    /// Эпохи для быстрых year-чипов вместо wheel picker.
    static let eras: [(id: String, title: String, from: Int?, to: Int?)] = {
        let current = Calendar.current.component(.year, from: .now)
        return [
            ("any", "Any", nil, nil),
            ("2020s", "2020s", 2020, current + 1),
            ("2010s", "2010s", 2010, 2019),
            ("2000s", "2000s", 2000, 2009),
            ("90s", "90s", 1990, 1999),
            ("classic", "Classic", nil, 1989),
        ]
    }()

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

// MARK: - Секции ленты

/// Одна секция ленты: ряд постеров или блок редакционных подборок (по их ключам).
enum FeedSection: Hashable, Sendable, Identifiable {
    case row(id: String, title: String, source: ListSource)
    case collections(ids: [String])
    /// Самые популярные подборки пользователей.
    case community
    /// Персональные рекомендации.
    case picks
    /// Подборки людей, близкие по вкусу.
    case collectionsForYou
    /// Фильмы с любимыми актёрами.
    case actors

    var id: String {
        switch self {
        case .row(let id, _, _): id
        case .collections(let ids): "collections-" + ids.joined(separator: ",")
        case .community: "community"
        case .picks: "picks"
        case .collectionsForYou: "collections-for-you"
        case .actors: "actors"
        }
    }

    static func sections(series: Bool) -> [FeedSection] {
        func discover(_ configure: (inout DiscoverFilter) -> Void) -> ListSource {
            var f = DiscoverFilter(series: series)
            configure(&f)
            return .discover(f)
        }
        let kind = series ? "tv" : "movie"
        // Порядок главной: тренды, «для вас», подборки для вас, скоро, популярные подборки, любимые актёры,
        // тематические ряды и в конце — подборки Novistar.
        let top: [FeedSection] = [
            .row(id: "\(kind)-trending", title: String(localized: "Trending now"), source: .trending(series: series)),
            .picks,
            .collectionsForYou,
            .row(id: "\(kind)-soon", title: String(localized: "Coming soon"), source: discover { $0.upcomingWithinDays = 120 }),
            .community,
            .actors,
        ]
        if series {
            return top + [
                .row(id: "tv-top-rated", title: String(localized: "Top rated"), source: discover { $0.sort = .rating }),
                .row(id: "tv-anime", title: String(localized: "Anime"), source: discover { $0.genres = [16]; $0.language = "ja"; $0.sort = .rating; $0.minVotes = 300 }),
                .row(id: "tv-gems", title: String(localized: "Hidden gems"), source: discover { $0.sort = .rating; $0.minRating = 8.0; $0.minVotes = 200 }),
                .collections(ids: ["tv-top", "tv-popular", "tv-drama"]),
            ]
        }
        return top + [
            .row(id: "\(kind)-top-rated", title: String(localized: "Top rated of all time"), source: discover { $0.sort = .rating; $0.minVotes = 5000 }),
            .row(id: "\(kind)-gems", title: String(localized: "Hidden gems"), source: discover { $0.sort = .rating; $0.minRating = 7.6; $0.minVotes = 600 }),
            .row(id: "\(kind)-short", title: String(localized: "Under 90 minutes"), source: discover { $0.maxRuntime = 90; $0.sort = .rating; $0.minVotes = 1500 }),
            .collections(ids: ["movie-top", "movie-boxoffice", "movie-popular"]),
        ]
    }
}
