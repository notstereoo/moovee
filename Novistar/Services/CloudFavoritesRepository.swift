import Foundation
import Supabase

/// Строка справочника `media` (снимок названия для списков).
struct MediaRow: Encodable, Sendable {
    let mediaType: String
    let tmdbID: Int
    let title: String
    let year: String?
    let posterPath: String?
    let backdropPath: String?
    let runtime: Int?
    let genres: String

    enum CodingKeys: String, CodingKey {
        case mediaType = "media_type", tmdbID = "tmdb_id", title, year
        case posterPath = "poster_path", backdropPath = "backdrop_path", runtime, genres
    }

    init(_ movie: Movie) {
        mediaType = movie.isSeries ? "tv" : "movie"
        tmdbID = abs(movie.id)
        title = movie.title
        year = movie.year
        posterPath = movie.posterPath
        backdropPath = movie.backdropPath
        runtime = movie.runtime
        genres = (movie.genres ?? []).map(\.name).joined(separator: "|")
    }
}

/// Любимые фильмы и сериалы в Supabase (`favorite_movies`, `favorite_series`).
/// Данные не сохраняются на телефоне: список живёт в памяти, источник правды — сервер.
/// Список загружается при первом обращении; изменения применяются сразу и уходят на сервер,
/// а при ошибке сети откатываются перезагрузкой с сервера.
@MainActor @Observable
final class CloudFavoritesRepository: FavoritesRepository {
    private(set) var revision = 0
    @ObservationIgnored private let client: SupabaseClient
    @ObservationIgnored private var store: [UUID: [FavoriteMovie]] = [:]
    @ObservationIgnored private var loading: Set<UUID> = []

    init(client: SupabaseClient) { self.client = client }

    // MARK: Чтение

    func favorites(of user: UserAccount) -> [FavoriteMovie] {
        if store[user.id] == nil { Task { await load(user.id) } }
        return store[user.id] ?? []
    }

    func isFavorite(movieID: Int, of user: UserAccount) -> Bool {
        favorites(of: user).contains { $0.movieID == movieID }
    }

    func preload(for user: UserAccount) async { await load(user.id) }

    // MARK: Изменения

    func add(_ movie: Movie, as user: UserAccount) throws {
        let list = favorites(of: user)
        guard !list.contains(where: { $0.movieID == movie.id }) else { return }
        let position = list.filter { ($0.movieID < 0) == movie.isSeries }.count
        guard position < FavoritesRules.limit else {
            throw movie.isSeries ? FavoritesError.seriesLimitReached : FavoritesError.limitReached
        }
        let item = FavoriteMovie(movie: movie, position: position)
        store[user.id] = sorted(list + [item])
        revision += 1
        let table = Self.table(series: movie.isSeries), userID = user.id, client = client
        write(for: userID) {
            try await client.from("media").upsert(
                MediaRow(movie), onConflict: "media_type,tmdb_id", ignoreDuplicates: true
            ).execute()
            try await client.from(table).insert(NewRow(userID: userID, tmdbID: abs(movie.id), position: position)).execute()
        }
    }

    func remove(movieID: Int, as user: UserAccount) throws {
        let list = favorites(of: user)
        guard list.contains(where: { $0.movieID == movieID }) else { return }
        let remaining = list.filter { $0.movieID != movieID }
        let changed = renumber(remaining)
        store[user.id] = sorted(remaining)
        revision += 1
        let table = Self.table(series: movieID < 0), userID = user.id, client = client
        write(for: userID) {
            try await client.from(table).delete().eq("user_id", value: userID).eq("tmdb_id", value: abs(movieID)).execute()
            try await Self.pushPositions(changed, userID: userID, client: client)
        }
    }

    func move(from source: IndexSet, to destination: Int, as user: UserAccount) throws {
        let list = reordered(favorites(of: user), from: source, to: destination)
        let changed = renumber(list)
        store[user.id] = sorted(list)
        revision += 1
        let userID = user.id, client = client
        write(for: userID) { try await Self.pushPositions(changed, userID: userID, client: client) }
    }

    // MARK: Внутреннее

    private struct NewRow: Encodable {
        let userID: UUID
        let tmdbID: Int
        let position: Int
        enum CodingKeys: String, CodingKey { case userID = "user_id", tmdbID = "tmdb_id", position }
    }

    private struct FavRow: Decodable {
        struct Snapshot: Decodable {
            let title: String
            let year: String?
            let posterPath: String?
            enum CodingKeys: String, CodingKey { case title, year, posterPath = "poster_path" }
        }
        let tmdbID: Int
        let position: Int
        let media: Snapshot
        enum CodingKeys: String, CodingKey { case tmdbID = "tmdb_id", position, media }
    }

    private static func table(series: Bool) -> String { series ? "favorite_series" : "favorite_movies" }

    /// Фильмы по порядку, затем сериалы (в базе у каждого типа свой порядок).
    private func sorted(_ list: [FavoriteMovie]) -> [FavoriteMovie] {
        list.sorted { a, b in
            let sa = a.movieID < 0, sb = b.movieID < 0
            return sa != sb ? !sa : a.position < b.position
        }
    }

    /// Пересчитывает позиции внутри каждого типа; возвращает тех, у кого позиция изменилась.
    private func renumber(_ list: [FavoriteMovie]) -> [FavoriteMovie] {
        var changed: [FavoriteMovie] = []
        for series in [false, true] {
            let group = list.filter { ($0.movieID < 0) == series }
            for (index, item) in group.enumerated() where item.position != index {
                item.position = index
                changed.append(item)
            }
        }
        return changed
    }

    private nonisolated static func pushPositions(_ items: [FavoriteMovie], userID: UUID, client: SupabaseClient) async throws {
        let rows = await MainActor.run { items.map { (id: $0.movieID, position: $0.position) } }
        for row in rows {
            try await client.from(table(series: row.id < 0)).update(["position": row.position])
                .eq("user_id", value: userID).eq("tmdb_id", value: abs(row.id)).execute()
        }
    }

    /// Запись на сервер в фоне; при ошибке показываем тост и возвращаем список, как он на сервере.
    private func write(for userID: UUID, _ operation: @escaping @Sendable () async throws -> Void) {
        Task {
            do { try await operation() } catch {
                ToastCenter.shared.show(String(localized: "Could not save to the cloud. Check your connection."))
                store[userID] = nil
                await load(userID)
            }
        }
    }

    private func load(_ userID: UUID) async {
        guard !loading.contains(userID) else { return }
        loading.insert(userID)
        defer { loading.remove(userID) }
        do {
            let select = "tmdb_id, position, media(title, year, poster_path)"
            async let movies: [FavRow] = client.from("favorite_movies").select(select)
                .eq("user_id", value: userID).order("position").execute().value
            async let series: [FavRow] = client.from("favorite_series").select(select)
                .eq("user_id", value: userID).order("position").execute().value
            let items = try await movies.map { Self.item($0, series: false) } + series.map { Self.item($0, series: true) }
            store[userID] = sorted(items)
            revision += 1
        } catch {
            // Список остаётся незагруженным: следующее обращение попробует снова.
        }
    }

    private static func item(_ row: FavRow, series: Bool) -> FavoriteMovie {
        let movie = Movie(
            id: series ? -row.tmdbID : row.tmdbID, title: row.media.title, overview: nil, posterPath: row.media.posterPath,
            backdropPath: nil, releaseDate: row.media.year, voteAverage: nil, runtime: nil, genres: nil)
        return FavoriteMovie(movie: movie, position: row.position)
    }
}
