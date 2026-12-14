import Foundation

// MARK: - Рекомендации

/// Насколько подборка основана на вкусе: пока о пользователе ничего не известно, это просто популярное.
enum TasteMode: String, Codable, Sendable {
    case popular, blend, personal
    var isPersonal: Bool { self != .popular }
}

/// Почему фильм в списке. Пишется только настоящее совпадение.
struct RecommendationReason: Codable, Hashable, Sendable {
    let type: String
    var name: String?

    var caption: String? {
        guard let name, !name.isEmpty else { return nil }
        switch type {
        case "similar": return String(localized: "Like \(name)")
        case "actor", "director": return name
        default: return nil
        }
    }
}

struct RecommendedTitle: Codable, Hashable, Identifiable, Sendable {
    let movie: Movie
    var reason: RecommendationReason?
    var id: Int { movie.id }
}

struct RecommendationPage: Codable, Sendable {
    var mode: TasteMode
    var titles: [RecommendedTitle]
    var page: Int
    var totalPages: Int
    /// Сервер отдал прежний список и уже считает новый.
    var stale: Bool = false
}

struct RankedCollection: Hashable, Sendable {
    let id: UUID
    let likes: Int
}

enum RecommendationKind: String, Sendable {
    /// «Для вас».
    case picks
    /// Фильмы с любимыми актёрами.
    case actors
}

/// Серверные рекомендации (edge-функция `recommend`). Всё считается на сервере: устройства одного аккаунта
/// получают одно и то же.
protocol RecommendationService: Sendable {
    func titles(_ kind: RecommendationKind, series: Bool, page: Int, refresh: Bool) async throws -> RecommendationPage
    /// Открытые подборки других людей от самых близких по вкусу. Пусто, пока о вкусе ничего не известно.
    func collections() async throws -> [RankedCollection]
}

// MARK: - Предпочтения

enum OnboardingStatus: String, Codable, Sendable {
    case completed, skipped
}

struct FavoriteTitleSeed: Codable, Hashable, Sendable {
    let tmdbID: Int
    let title: String
    let year: String?
    let posterPath: String?

    enum CodingKeys: String, CodingKey { case tmdbID = "tmdb_id", title, year, posterPath = "poster_path" }

    init(_ movie: Movie) {
        tmdbID = abs(movie.id)
        title = movie.title
        year = movie.year
        posterPath = movie.posterPath
    }

    var movie: Movie {
        Movie(
            id: tmdbID, title: title, overview: nil, posterPath: posterPath, backdropPath: nil, releaseDate: year,
            voteAverage: nil, runtime: nil, genres: nil)
    }
}

struct FavoritePersonSeed: Codable, Hashable, Sendable {
    let personID: Int
    let name: String
    let profilePath: String?

    enum CodingKeys: String, CodingKey { case personID = "person_id", name, profilePath = "profile_path" }

    init(_ person: PersonRef) {
        personID = person.id
        name = person.name
        profilePath = person.profilePath
    }

    var person: PersonRef { PersonRef(id: personID, name: name, profilePath: profilePath) }
}

/// Результат опросника. `nil` в списке — шаг пропущен, прежний список не трогаем.
struct OnboardingSubmission: Codable, Equatable, Sendable {
    var status: OnboardingStatus
    var movies: [FavoriteTitleSeed]?
    var actors: [FavoritePersonSeed]?
}

/// «Не интересно» (`hidden == true`) или возврат в рекомендации.
struct TitleFeedback: Codable, Equatable, Sendable {
    let movieID: Int
    var hidden: Bool
    var at: Date
    var title: String
    var posterPath: String?
}

struct CurrentFavorites: Sendable {
    var movies: [FavoriteTitleSeed]
    var actors: [FavoritePersonSeed]
}

/// Сервер предпочтений. Каждый вызов работает только с вошедшим пользователем.
protocol PreferencesRemote: Sendable {
    /// `nil` — опросник ещё не показывали.
    func onboardingStatus(userID: UUID) async throws -> OnboardingStatus?
    func saveOnboarding(_ submission: OnboardingSubmission) async throws
    func currentFavorites(userID: UUID) async throws -> CurrentFavorites
    /// Повторная отправка того же события безопасна.
    func send(_ feedback: TitleFeedback) async throws
    func hidden(userID: UUID) async throws -> [TitleFeedback]
}
