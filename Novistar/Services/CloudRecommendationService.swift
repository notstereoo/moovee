import Foundation
import Supabase

/// Рекомендации из edge-функции `recommend`. Токен вошедшего пользователя добавляет сам клиент Supabase.
struct CloudRecommendationService: RecommendationService {
    let client: SupabaseClient

    private struct Body: Encodable {
        let action: String
        let type: String
        let page: Int
        let pageSize: Int
        enum CodingKeys: String, CodingKey { case action, type, page, pageSize = "page_size" }
    }

    struct FeedDTO: Decodable {
        struct Item: Decodable {
            let type: String
            let id: Int
            let title: String
            let posterPath: String?
            let backdropPath: String?
            let date: String?
            let vote: Double?
            let reason: RecommendationReason?

            var recommended: RecommendedTitle {
                RecommendedTitle(
                    movie: Movie(
                        id: type == "tv" ? -id : id, title: title, overview: nil, posterPath: posterPath,
                        backdropPath: backdropPath, releaseDate: date, voteAverage: vote, runtime: nil, genres: nil),
                    reason: reason)
            }
        }

        let mode: TasteMode
        let items: [Item]
        let page: Int
        let totalPages: Int
        let stale: Bool

        enum CodingKeys: String, CodingKey { case mode, items, page, totalPages = "total_pages", stale }

        var page_: RecommendationPage {
            RecommendationPage(mode: mode, titles: items.map(\.recommended), page: page, totalPages: totalPages, stale: stale)
        }
    }

    struct CollectionsDTO: Decodable {
        struct Item: Decodable {
            let id: UUID
            let likes: Int?
        }
        let mode: TasteMode
        let items: [Item]

        var ranked: [RankedCollection] {
            mode.isPersonal ? items.map { RankedCollection(id: $0.id, likes: $0.likes ?? 0) } : []
        }
    }

    func titles(_ kind: RecommendationKind, series: Bool, page: Int, refresh: Bool) async throws -> RecommendationPage {
        let action = kind == .actors ? "actors" : (refresh ? "refresh" : "feed")
        let body = Body(action: action, type: series ? "tv" : "movie", page: page, pageSize: 20)
        let dto: FeedDTO = try await client.functions.invoke("recommend", options: FunctionInvokeOptions(body: body))
        return dto.page_
    }

    func collections() async throws -> [RankedCollection] {
        let body = Body(action: "collections", type: "movie", page: 1, pageSize: 300)
        let dto: CollectionsDTO = try await client.functions.invoke("recommend", options: FunctionInvokeOptions(body: body))
        return dto.ranked
    }
}

/// Опросник и «не интересно» в таблицах Supabase (миграция 0013).
struct CloudPreferencesRemote: PreferencesRemote {
    let client: SupabaseClient

    private struct StatusRow: Decodable { let status: OnboardingStatus }

    func onboardingStatus(userID: UUID) async throws -> OnboardingStatus? {
        let rows: [StatusRow] = try await client.from("onboarding_state").select("status")
            .eq("user_id", value: userID).limit(1).execute().value
        return rows.first?.status
    }

    private struct SubmissionParams: Encodable {
        let submission: OnboardingSubmission
        enum CodingKeys: String, CodingKey { case status = "p_status", movies = "p_movies", actors = "p_actors" }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(submission.status, forKey: .status)
            try c.encodeIfPresent(submission.movies, forKey: .movies)
            try c.encodeIfPresent(submission.actors, forKey: .actors)
        }
    }

    func saveOnboarding(_ submission: OnboardingSubmission) async throws {
        try await client.rpc("complete_onboarding", params: SubmissionParams(submission: submission)).execute()
    }

    private struct FavoriteMovieRow: Decodable {
        struct Snapshot: Decodable {
            let title: String
            let year: String?
            let posterPath: String?
            enum CodingKeys: String, CodingKey { case title, year, posterPath = "poster_path" }
        }
        let tmdbID: Int
        let media: Snapshot
        enum CodingKeys: String, CodingKey { case tmdbID = "tmdb_id", media }
    }

    private struct FavoriteActorRow: Decodable {
        struct Snapshot: Decodable {
            let name: String
            let profilePath: String?
            enum CodingKeys: String, CodingKey { case name, profilePath = "profile_path" }
        }
        let personID: Int
        let people: Snapshot
        enum CodingKeys: String, CodingKey { case personID = "person_id", people }
    }

    func currentFavorites(userID: UUID) async throws -> CurrentFavorites {
        async let movies: [FavoriteMovieRow] = client.from("favorite_movies")
            .select("tmdb_id, media(title, year, poster_path)").eq("user_id", value: userID).order("position")
            .execute().value
        async let actors: [FavoriteActorRow] = client.from("favorite_actors")
            .select("person_id, people(name, profile_path)").eq("user_id", value: userID).order("position")
            .execute().value
        return try await CurrentFavorites(
            movies: movies.map { row in
                FavoriteTitleSeed(
                    Movie(
                        id: row.tmdbID, title: row.media.title, overview: nil, posterPath: row.media.posterPath,
                        backdropPath: nil, releaseDate: row.media.year, voteAverage: nil, runtime: nil, genres: nil))
            },
            actors: actors.map {
                FavoritePersonSeed(PersonRef(id: $0.personID, name: $0.people.name, profilePath: $0.people.profilePath))
            })
    }

    private struct FeedbackParams: Encodable {
        let type: String
        let id: Int
        let active: Bool
        let at: Date
        let title: String
        let poster: String?
        enum CodingKeys: String, CodingKey {
            case type = "p_media_type", id = "p_tmdb_id", active = "p_active", at = "p_at"
            case title = "p_title", poster = "p_poster"
        }
    }

    func send(_ f: TitleFeedback) async throws {
        try await client.rpc(
            "set_title_feedback",
            params: FeedbackParams(
                type: f.movieID < 0 ? "tv" : "movie", id: abs(f.movieID), active: f.hidden, at: f.at, title: f.title,
                poster: f.posterPath)
        ).execute()
    }

    private struct FeedbackRow: Decodable {
        let mediaType: String
        let tmdbID: Int
        let title: String
        let posterPath: String?
        let updatedAt: Date
        enum CodingKeys: String, CodingKey {
            case mediaType = "media_type", tmdbID = "tmdb_id", title, posterPath = "poster_path", updatedAt = "updated_at"
        }
    }

    func hidden(userID: UUID) async throws -> [TitleFeedback] {
        let rows: [FeedbackRow] = try await client.from("title_feedback")
            .select("media_type, tmdb_id, title, poster_path, updated_at")
            .eq("user_id", value: userID).eq("active", value: true).order("updated_at", ascending: false).limit(1000)
            .execute().value
        return rows.map {
            TitleFeedback(
                movieID: $0.mediaType == "tv" ? -$0.tmdbID : $0.tmdbID, hidden: true, at: $0.updatedAt, title: $0.title,
                posterPath: $0.posterPath)
        }
    }
}
