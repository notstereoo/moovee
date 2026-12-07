import Foundation

// MARK: - Дополнительные данные фильма или сериала

struct TitleVideo: Codable, Hashable, Identifiable, Sendable {
    let key: String
    let name: String
    let type: String
    let official: Bool
    let language: String?
    let publishedAt: String?

    var id: String { key }
}

struct GalleryImage: Codable, Hashable, Identifiable, Sendable {
    let path: String
    let width: Int
    let height: Int

    var id: String { path }
}

struct WatchProvider: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let logoPath: String?
}

/// Где смотреть в одной стране: подписка, прокат, покупка. Данные JustWatch.
struct WatchProviders: Codable, Hashable, Sendable {
    var link: String?
    var stream: [WatchProvider] = []
    var rent: [WatchProvider] = []
    var buy: [WatchProvider] = []

    var isEmpty: Bool { stream.isEmpty && rent.isEmpty && buy.isEmpty }
}

struct SeasonSummary: Codable, Hashable, Identifiable, Sendable {
    let number: Int
    let name: String
    let overview: String?
    let episodeCount: Int
    let airDate: String?
    let posterPath: String?
    let voteAverage: Double?

    var id: Int { number }
    var year: String? { airDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil } }
}

struct FranchiseRef: Codable, Hashable, Sendable {
    let id: Int
    let name: String
}

struct TitleExtras: Codable, Hashable, Sendable {
    var tagline: String?
    var status: String?
    var budget: Int?
    var revenue: Int?
    var certification: String?
    var keywords: [String] = []
    var videos: [TitleVideo] = []
    var backdrops: [GalleryImage] = []
    var posters: [GalleryImage] = []
    var similar: [Movie] = []
    var recommendations: [Movie] = []
    var providers: WatchProviders?
    var seasons: [SeasonSummary] = []
    var franchise: FranchiseRef?

    /// Главный трейлер для шапки: официальный трейлер с YouTube, иначе тизер.
    var trailer: TitleVideo? {
        let youtube = videos
        func best(_ type: String) -> TitleVideo? {
            youtube.filter { $0.type == type }
                .sorted {
                    if $0.official != $1.official { return $0.official }
                    let aEn = $0.language == "en" || $0.language == nil, bEn = $1.language == "en" || $1.language == nil
                    if aEn != bEn { return aEn }
                    return ($0.publishedAt ?? "") > ($1.publishedAt ?? "")
                }.first
        }
        return best("Trailer") ?? best("Teaser")
    }

    var hasMoney: Bool { (budget ?? 0) > 0 || (revenue ?? 0) > 0 }
}

struct Episode: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let overview: String?
    let airDate: String?
    let episodeNumber: Int
    let runtime: Int?
    let stillPath: String?
    let voteAverage: Double?
    let voteCount: Int?
}

struct SeasonDetail: Codable, Hashable, Sendable {
    let id: Int
    let name: String
    let overview: String?
    let seasonNumber: Int
    let episodes: [Episode]
}

struct Franchise: Codable, Hashable, Sendable {
    let name: String
    let parts: [Movie]
}

// MARK: - Разбор ответа TMDB

/// Ответ `/movie/{id}` или `/tv/{id}` со всеми дополнениями. Ключи заданы явно (в нём есть `watch/providers`).
struct ExtrasDTO: Decodable {
    struct Videos: Decodable {
        struct V: Decodable {
            let key: String
            let name: String
            let site: String
            let type: String
            let official: Bool?
            let iso_639_1: String?
            let published_at: String?
        }
        let results: [V]
    }

    struct Images: Decodable {
        struct I: Decodable {
            let file_path: String
            let width: Int
            let height: Int
        }
        let backdrops: [I]?
        let posters: [I]?
    }

    struct Loose: Decodable {
        let id: Int
        let title: String?
        let name: String?
        let poster_path: String?
        let backdrop_path: String?
        let release_date: String?
        let first_air_date: String?
        let vote_average: Double?
    }

    struct LooseList: Decodable { let results: [Loose] }

    struct Keywords: Decodable {
        struct K: Decodable { let name: String }
        let keywords: [K]?
        let results: [K]?
    }

    struct Providers: Decodable {
        struct P: Decodable {
            let provider_id: Int
            let provider_name: String
            let logo_path: String?
        }
        struct Region: Decodable {
            let link: String?
            let flatrate: [P]?
            let rent: [P]?
            let buy: [P]?
        }
        let results: [String: Region]?
    }

    struct ReleaseDates: Decodable {
        struct Country: Decodable {
            struct R: Decodable {
                let certification: String?
                let type: Int?
            }
            let iso_3166_1: String
            let release_dates: [R]
        }
        let results: [Country]
    }

    struct ContentRatings: Decodable {
        struct C: Decodable {
            let iso_3166_1: String
            let rating: String
        }
        let results: [C]
    }

    struct Collection: Decodable {
        let id: Int
        let name: String
    }

    struct Season: Decodable {
        let season_number: Int
        let name: String
        let overview: String?
        let episode_count: Int?
        let air_date: String?
        let poster_path: String?
        let vote_average: Double?
    }

    let tagline: String?
    let status: String?
    let budget: Int?
    let revenue: Int?
    let videos: Videos?
    let images: Images?
    let similar: LooseList?
    let recommendations: LooseList?
    let keywords: Keywords?
    let release_dates: ReleaseDates?
    let content_ratings: ContentRatings?
    let belongs_to_collection: Collection?
    let seasons: [Season]?
    let providers: Providers?

    private enum CodingKeys: String, CodingKey {
        case tagline, status, budget, revenue, videos, images, similar, recommendations, keywords
        case release_dates, content_ratings, belongs_to_collection, seasons
        case providers = "watch/providers"
    }

    static let decoder = JSONDecoder()

    /// Превращает ответ в удобную модель для страны `region` (код ISO, например `US`).
    func extras(series: Bool, region: String) -> TitleExtras {
        func movie(_ l: Loose) -> Movie {
            let isSeries = series ? l.name != nil && l.title == nil : false
            return Movie(
                id: isSeries ? -l.id : l.id, title: l.title ?? l.name ?? "", overview: nil, posterPath: l.poster_path,
                backdropPath: l.backdrop_path, releaseDate: l.release_date ?? l.first_air_date,
                voteAverage: l.vote_average, runtime: nil, genres: nil)
        }
        func provider(_ p: Providers.P) -> WatchProvider {
            WatchProvider(id: p.provider_id, name: p.provider_name, logoPath: p.logo_path)
        }
        func image(_ i: Images.I) -> GalleryImage { GalleryImage(path: i.file_path, width: i.width, height: i.height) }

        var out = TitleExtras()
        out.tagline = (tagline?.isEmpty ?? true) ? nil : tagline
        out.status = status
        out.budget = budget
        out.revenue = revenue
        out.videos = (videos?.results ?? []).filter { $0.site == "YouTube" }.map {
            TitleVideo(
                key: $0.key, name: $0.name, type: $0.type, official: $0.official ?? false, language: $0.iso_639_1,
                publishedAt: $0.published_at)
        }
        out.backdrops = (images?.backdrops ?? []).prefix(30).map(image)
        out.posters = (images?.posters ?? []).prefix(30).map(image)
        out.similar = (similar?.results ?? []).filter { $0.poster_path != nil }.map(movie)
        out.recommendations = (recommendations?.results ?? []).filter { $0.poster_path != nil }.map(movie)
        out.keywords = ((keywords?.keywords ?? keywords?.results) ?? []).map(\.name)
        if let region = providers?.results?[region] ?? providers?.results?["US"] {
            let result = WatchProviders(
                link: region.link, stream: (region.flatrate ?? []).map(provider), rent: (region.rent ?? []).map(provider),
                buy: (region.buy ?? []).map(provider))
            out.providers = result.isEmpty ? nil : result
        }
        out.certification = Self.certification(region: region, releases: release_dates, ratings: content_ratings)
        out.seasons = (seasons ?? []).filter { $0.season_number > 0 }.map {
            SeasonSummary(
                number: $0.season_number, name: $0.name, overview: $0.overview, episodeCount: $0.episode_count ?? 0,
                airDate: $0.air_date, posterPath: $0.poster_path, voteAverage: $0.vote_average)
        }
        out.franchise = belongs_to_collection.map { FranchiseRef(id: $0.id, name: $0.name) }
        return out
    }

    private static func certification(region: String, releases: ReleaseDates?, ratings: ContentRatings?) -> String? {
        if let ratings {
            let hit = ratings.results.first { $0.iso_3166_1 == region } ?? ratings.results.first { $0.iso_3166_1 == "US" }
            if let r = hit?.rating, !r.isEmpty { return r }
        }
        if let releases {
            for code in [region, "US"] {
                guard let country = releases.results.first(where: { $0.iso_3166_1 == code }) else { continue }
                // Берём возраст театрального/цифрового релиза: первый непустой.
                if let c = country.release_dates.map({ $0.certification ?? "" }).first(where: { !$0.isEmpty }) { return c }
            }
        }
        return nil
    }
}
