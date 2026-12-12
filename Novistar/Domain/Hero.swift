import Foundation

/// Всё, что нужно большому блоку Trending: кадр без надписей, логотип названия и трейлер.
struct HeroArt: Codable, Hashable, Sendable {
    var backdropPath: String?
    var logoPath: String?
    var trailerKey: String?
    var genres: [String] = []
}

/// Ответ TMDB `/movie/{id}?append_to_response=images,videos`.
struct HeroDTO: Decodable {
    struct Genre: Decodable { let name: String }

    struct Image: Decodable {
        let file_path: String
        let width: Int
        let iso_639_1: String?
        let vote_average: Double?
        let vote_count: Int?
    }

    struct Images: Decodable {
        let backdrops: [Image]?
        let logos: [Image]?
    }

    struct Video: Decodable {
        let key: String
        let name: String
        let type: String
        let site: String
        let official: Bool?
        let iso_639_1: String?
        let published_at: String?
    }

    struct Videos: Decodable { let results: [Video] }

    let genres: [Genre]?
    let images: Images?
    let videos: Videos?

    var art: HeroArt {
        func best(_ list: [Image]) -> String? {
            list.max {
                ($0.vote_average ?? 0, $0.vote_count ?? 0) < ($1.vote_average ?? 0, $1.vote_count ?? 0)
            }?.file_path
        }
        // Без надписей в TMDB помечены картинки без языка (или «xx»).
        let clean = (images?.backdrops ?? []).filter { $0.iso_639_1 == nil || $0.iso_639_1 == "xx" }
        let sharp = clean.filter { $0.width >= 1920 }
        let logos = (images?.logos ?? []).filter { $0.iso_639_1 == "en" && $0.file_path.hasSuffix(".png") }
        var extras = TitleExtras()
        extras.videos = (videos?.results ?? []).filter { $0.site == "YouTube" }.map {
            TitleVideo(
                key: $0.key, name: $0.name, type: $0.type, official: $0.official ?? false, language: $0.iso_639_1,
                publishedAt: $0.published_at)
        }
        return HeroArt(
            backdropPath: best(sharp.isEmpty ? clean : sharp), logoPath: best(logos), trailerKey: extras.trailer?.key,
            genres: (genres ?? []).map(\.name))
    }
}
