import Foundation

protocol MovieCatalog: Sendable {
    var isConfigured: Bool { get }
    func trending(page: Int) async throws -> MoviePage
    func search(query: String, page: Int) async throws -> MoviePage
    func details(id: Int) async throws -> Movie
    func person(id: Int) async throws -> Person
    func searchPeople(query: String, page: Int) async throws -> PersonPage
    /// Самые популярные сейчас люди — для первого выбора любимых актёров.
    func popularPeople(page: Int) async throws -> PersonPage
    func trendingSeries(page: Int) async throws -> MoviePage
    func searchSeries(query: String, page: Int) async throws -> MoviePage
    func discover(_ filter: DiscoverFilter, page: Int) async throws -> MoviePage
    /// Трейлеры, кадры, похожие, где смотреть, сезоны и т. д. для фильма (`id > 0`) или сериала (`id < 0`).
    func extras(id: Int, region: String) async throws -> TitleExtras
    func season(tvID: Int, number: Int) async throws -> SeasonDetail
    func franchise(id: Int) async throws -> Franchise
    /// Оформление фильма для большого блока на главной: кадр без надписей, логотип и трейлер.
    func hero(id: Int) async throws -> HeroArt
}

extension MovieCatalog {
    func extras(id: Int, region: String) async throws -> TitleExtras { throw TMDBError.badResponse }
    func season(tvID: Int, number: Int) async throws -> SeasonDetail { throw TMDBError.badResponse }
    func franchise(id: Int) async throws -> Franchise { throw TMDBError.badResponse }
    func hero(id: Int) async throws -> HeroArt { throw TMDBError.badResponse }
    func person(id: Int) async throws -> Person { throw TMDBError.badResponse }
    func searchPeople(query: String, page: Int) async throws -> PersonPage {
        PersonPage(page: 1, results: [], totalPages: 1)
    }
    func popularPeople(page: Int) async throws -> PersonPage { PersonPage(page: 1, results: [], totalPages: 1) }
    func trendingSeries(page: Int) async throws -> MoviePage { MoviePage(page: 1, results: [], totalPages: 1) }
    func discover(_ filter: DiscoverFilter, page: Int) async throws -> MoviePage {
        MoviePage(page: 1, results: [], totalPages: 1)
    }
    func searchSeries(query: String, page: Int) async throws -> MoviePage {
        MoviePage(page: 1, results: [], totalPages: 1)
    }
}

/// Ответ TMDB для сериала; превращается в `Movie` с отрицательным `id`.
struct TVShowDTO: Decodable {
    let id: Int
    let name: String
    let overview: String?
    let posterPath: String?
    let backdropPath: String?
    let firstAirDate: String?
    let voteAverage: Double?
    let episodeRunTime: [Int]?
    let genres: [Movie.Genre]?
    let credits: Credits?
    var popularity: Double? = nil
    var genreIds: [Int]? = nil

    var movie: Movie {
        Movie(
            id: -id, title: name, overview: overview, posterPath: posterPath, backdropPath: backdropPath,
            releaseDate: firstAirDate, voteAverage: voteAverage, runtime: episodeRunTime?.first, genres: genres,
            credits: credits, popularity: popularity,
            genreIds: genreIds)
    }
}

struct TVPageDTO: Decodable {
    let page: Int
    let results: [TVShowDTO]
    let totalPages: Int

    var moviePage: MoviePage { MoviePage(page: page, results: results.map(\.movie), totalPages: totalPages) }
}

enum TMDBError: LocalizedError, Equatable {
    case missingKey, invalidKey, offline, rateLimited, server(Int), badResponse, decoding

    var errorDescription: String? {
        switch self {
        case .missingKey: String(localized: "TMDB key is not set. Add it to Config/Secrets.xcconfig (see README).")
        case .invalidKey: String(localized: "The TMDB key was rejected. Check the value in Config/Secrets.xcconfig.")
        case .offline: String(localized: "No internet connection. Check your network and try again.")
        case .rateLimited: String(localized: "The catalog has temporarily limited requests. Wait a moment and try again.")
        case .server(let code): String(localized: "The catalog is temporarily unavailable (code \(code)). Please try later.")
        case .badResponse, .decoding: String(localized: "Could not read the catalog response. Please try later.")
        }
    }
}

extension TMDBError {
    /// Временные сбои, при которых можно показать сохранённые данные.
    var allowsCachedFallback: Bool {
        switch self {
        case .offline, .rateLimited, .server: true
        case .missingKey, .invalidKey, .badResponse, .decoding: false
        }
    }
}

enum TMDBImage {
    enum Size: String { case w185, w342, w500, w780, w1280, original }
    static func url(_ path: String?, _ size: Size) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/\(size.rawValue)\(path)")
    }
}

/// Клиент каталога TMDB. Два режима:
/// - через прокси (Supabase Edge Function): ключ хранится на сервере, его можно заменить без обновления приложения;
/// - напрямую со своим ключом (запасной вариант для разработки).
struct TMDBClient: MovieCatalog {
    let apiKey: String
    /// Адрес прокси без завершающего «/», например `https://xxxx.supabase.co/functions/v1/tmdb`.
    let proxyURL: URL?
    var session: URLSession = .shared

    /// Настройки из Info.plist (значения приходят из `Config/Secrets.xcconfig`).
    init() {
        let info = Bundle.main
        let key = (info.object(forInfoDictionaryKey: "TMDBAPIKey") as? String) ?? ""
        let proxy = (info.object(forInfoDictionaryKey: "TMDBProxyURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let url = proxy.flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil }
        self.init(apiKey: key, proxyURL: url)
    }

    init(apiKey: String, proxyURL: URL? = nil, session: URLSession = .shared) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.proxyURL = proxyURL
        self.session = session
    }

    var isConfigured: Bool {
        proxyURL != nil || (!apiKey.isEmpty && !apiKey.hasPrefix("$(") && apiKey != "ВАШ_КЛЮЧ")
    }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    func trending(page: Int) async throws -> MoviePage {
        try await get("/trending/movie/week", [URLQueryItem(name: "page", value: String(page))])
    }

    func search(query: String, page: Int) async throws -> MoviePage {
        try await get(
            "/search/movie",
            [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "include_adult", value: "false"),
            ])
    }

    func details(id: Int) async throws -> Movie {
        let extra = [URLQueryItem(name: "append_to_response", value: "credits")]
        if id < 0 {
            let show: TVShowDTO = try await get("/tv/\(-id)", extra)
            return show.movie
        }
        return try await get("/movie/\(id)", extra)
    }

    func trendingSeries(page: Int) async throws -> MoviePage {
        let result: TVPageDTO = try await get("/trending/tv/week", [URLQueryItem(name: "page", value: String(page))])
        return result.moviePage
    }

    func discover(_ filter: DiscoverFilter, page: Int) async throws -> MoviePage {
        let items = filter.queryItems() + [URLQueryItem(name: "page", value: String(page))]
        if filter.series {
            let result: TVPageDTO = try await get("/discover/tv", items)
            return result.moviePage
        }
        return try await get("/discover/movie", items)
    }

    func searchSeries(query: String, page: Int) async throws -> MoviePage {
        let result: TVPageDTO = try await get(
            "/search/tv",
            [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "include_adult", value: "false"),
            ])
        return result.moviePage
    }

    func extras(id: Int, region: String) async throws -> TitleExtras {
        let series = id < 0
        let append = series
            ? "videos,images,similar,recommendations,keywords,watch/providers,content_ratings"
            : "videos,images,similar,recommendations,keywords,watch/providers,release_dates"
        let dto: ExtrasDTO = try await get(
            "/\(series ? "tv" : "movie")/\(abs(id))",
            [
                URLQueryItem(name: "append_to_response", value: append),
                URLQueryItem(name: "include_image_language", value: "en,null"),
                URLQueryItem(name: "include_video_language", value: "en,null"),
            ], decoder: ExtrasDTO.decoder)
        return dto.extras(series: series, region: region)
    }

    func hero(id: Int) async throws -> HeroArt {
        // Сериалы хранятся с отрицательным id.
        let dto: HeroDTO = try await get(
            id < 0 ? "/tv/\(-id)" : "/movie/\(id)",
            [
                URLQueryItem(name: "append_to_response", value: "images,videos"),
                URLQueryItem(name: "include_image_language", value: "en,null"),
                URLQueryItem(name: "include_video_language", value: "en,null"),
            ], decoder: JSONDecoder())
        return dto.art
    }

    func season(tvID: Int, number: Int) async throws -> SeasonDetail {
        try await get("/tv/\(abs(tvID))/season/\(number)")
    }

    func franchise(id: Int) async throws -> Franchise {
        struct DTO: Decodable {
            struct Part: Decodable {
                let id: Int
                let title: String
                let posterPath: String?
                let releaseDate: String?
                let voteAverage: Double?
            }
            let name: String
            let parts: [Part]
        }
        let dto: DTO = try await get("/collection/\(id)")
        let parts = dto.parts.sorted { ($0.releaseDate ?? "9999") < ($1.releaseDate ?? "9999") }.map {
            Movie(
                id: $0.id, title: $0.title, overview: nil, posterPath: $0.posterPath, backdropPath: nil,
                releaseDate: $0.releaseDate, voteAverage: $0.voteAverage, runtime: nil, genres: nil)
        }
        return Franchise(name: dto.name, parts: parts)
    }

    func person(id: Int) async throws -> Person {
        try await get("/person/\(id)", [URLQueryItem(name: "append_to_response", value: "movie_credits")])
    }

    func searchPeople(query: String, page: Int) async throws -> PersonPage {
        try await get(
            "/search/person",
            [
                URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "include_adult", value: "false"),
            ])
    }

    func popularPeople(page: Int) async throws -> PersonPage {
        try await get("/person/popular", [URLQueryItem(name: "page", value: String(page))])
    }

    private func get<T: Decodable>(
        _ path: String, _ items: [URLQueryItem] = [], decoder: JSONDecoder = TMDBClient.decoder
    ) async throws -> T {
        guard isConfigured else { throw TMDBError.missingKey }
        let base = proxyURL?.absoluteString ?? "https://api.themoviedb.org/3"
        guard var comps = URLComponents(string: "\(base)\(path)") else {
            throw TMDBError.badResponse
        }
        var query = items + [URLQueryItem(name: "language", value: "en-US")]
        // Через прокси ключ подставляет сервер; напрямую — свой ключ (v3 в запросе или v4-токен в заголовке).
        let useBearer = proxyURL == nil && apiKey.hasPrefix("eyJ")
        if proxyURL == nil && !useBearer { query.append(URLQueryItem(name: "api_key", value: apiKey)) }
        comps.queryItems = query
        guard let url = comps.url else { throw TMDBError.badResponse }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if useBearer { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw TMDBError.badResponse }
            switch http.statusCode {
            case 200..<300: break
            case 401: throw TMDBError.invalidKey
            case 429: throw TMDBError.rateLimited
            default: throw TMDBError.server(http.statusCode)
            }
            do { return try decoder.decode(T.self, from: data) } catch { throw TMDBError.decoding }
        } catch let error as TMDBError {
            throw error
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw TMDBError.offline
        }
    }
}
