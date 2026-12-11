import Foundation
import Supabase

/// Что ещё не отправлено на сервер (по фильмам): переживает перезапуск и работу без сети. Свой набор у каждого аккаунта.
final class ReviewSyncState {
    private let defaults: UserDefaults
    private let userID: UUID

    init(defaults: UserDefaults, userID: UUID) {
        self.defaults = defaults
        self.userID = userID
    }

    private func key(_ name: String) -> String { "sync.reviews.\(name).\(userID.uuidString)" }

    /// Id фильмов (у сериалов отрицательный), оценку которых нужно отправить.
    var dirty: Set<Int> {
        get { Set((defaults.array(forKey: key("dirty")) as? [Int]) ?? []) }
        set { defaults.set(Array(newValue), forKey: key("dirty")) }
    }

    /// Оценки, удалённые на устройстве, но ещё не удалённые на сервере.
    var deleted: Set<Int> {
        get { Set((defaults.array(forKey: key("deleted")) as? [Int]) ?? []) }
        set { defaults.set(Array(newValue), forKey: key("deleted")) }
    }

    /// Прежние локальные оценки уже поставлены в очередь на выгрузку.
    var migrated: Bool {
        get { defaults.bool(forKey: key("migrated")) }
        set { defaults.set(newValue, forKey: key("migrated")) }
    }

}

/// Оценки и отзывы в Supabase (`ratings`, `reviews`). Экраны работают с локальной базой — это кэш: изменение
/// применяется сразу и уходит на сервер в фоне, а неотправленное повторяется при следующем запуске.
/// Общий рейтинг (`community_rating`) и отзывы других людей о фильме подтягиваются при первом обращении к фильму.
@MainActor @Observable
final class CloudReviewRepository: ReviewRepository {
    @ObservationIgnored private let client: SupabaseClient
    @ObservationIgnored private let local: LocalReviewRepository
    @ObservationIgnored private let directory: RemoteDirectory
    @ObservationIgnored private let defaults: UserDefaults
    private var bump = 0
    @ObservationIgnored private var community: [Int: CommunityRating] = [:]
    @ObservationIgnored private var requested: Set<Int> = []

    init(client: SupabaseClient, local: LocalReviewRepository, directory: RemoteDirectory, defaults: UserDefaults = .standard) {
        self.client = client
        self.local = local
        self.directory = directory
        self.defaults = defaults
    }

    var revision: Int { local.revision + directory.revision + bump }

    private func state(_ id: UUID) -> ReviewSyncState { ReviewSyncState(defaults: defaults, userID: id) }

    // MARK: Чтение

    func reviews(forMovie id: Int) -> [Review] {
        request(id)
        return local.reviews(forMovie: id)
    }

    func reviews(by user: UserAccount) -> [Review] { local.reviews(by: user) }
    func review(by user: UserAccount, movieID: Int) -> Review? { local.review(by: user, movieID: movieID) }

    func communityRating(forMovie id: Int) -> CommunityRating? {
        request(id)
        return community[id] ?? local.communityRating(forMovie: id)
    }

    private struct RatingStat: Decodable {
        let average: Double?
        let votes: Int
    }

    /// Один раз за запуск на фильм: общий рейтинг и отзывы других людей.
    private func request(_ id: Int) {
        guard requested.insert(id).inserted else { return }
        load(id)
    }

    private func load(_ id: Int) {
        let type = id < 0 ? "tv" : "movie", number = abs(id), client = client, directory = directory
        directory.enqueue { [self] in
            do {
                let rows: [RatingStat] = try await client.rpc("community_rating", params: ["p_type": type, "p_id": "\(number)"])
                    .execute().value
                if let row = rows.first, let average = row.average, row.votes > 0 {
                    community[id] = CommunityRating(average: average, count: row.votes)
                } else {
                    community[id] = nil
                }
                bump += 1
            } catch {
                requested.remove(id)  // Нет сети: попробуем при следующем обращении.
            }
            try? await directory.mirrorReviews(mediaType: type, tmdbID: number)
        }
    }

    // MARK: Изменения

    func save(movie: Movie, rating: Int, text: String, as user: UserAccount) throws -> Review {
        let review = try local.save(movie: movie, rating: rating, text: text, as: user)
        let st = state(user.id)
        st.dirty.insert(movie.id)
        st.deleted.remove(movie.id)
        push(user)
        return review
    }

    func delete(_ review: Review, as user: UserAccount) throws {
        let id = review.movieID
        try local.delete(review, as: user)
        let st = state(user.id)
        st.dirty.remove(id)
        st.deleted.insert(id)
        push(user)
    }

    // MARK: Синхронизация

    func preload(for user: UserAccount) async {
        let st = state(user.id)
        if !st.migrated {
            // Оценки, поставленные до перехода на сервер: отправляем все.
            st.dirty.formUnion(local.reviews(by: user).map(\.movieID))
            st.migrated = true
        }
        await refresh(for: user)
    }

    func refresh(for user: UserAccount) async {
        let st = state(user.id)
        await directory.syncMyReviews(me: user, keeping: st.dirty.union(st.deleted))
        await push(user).value
    }

    private struct MediaRow: Encodable {
        let mediaType: String
        let tmdbID: Int
        let title: String
        let year: String?
        let posterPath: String?
        enum CodingKeys: String, CodingKey {
            case title, year, mediaType = "media_type", tmdbID = "tmdb_id", posterPath = "poster_path"
        }
    }

    private struct RatingRow: Encodable {
        let userID: UUID
        let mediaType: String
        let tmdbID: Int
        let rating: Int
        enum CodingKeys: String, CodingKey { case rating, userID = "user_id", mediaType = "media_type", tmdbID = "tmdb_id" }
    }

    private struct ReviewRow: Encodable {
        let id: UUID
        let authorID: UUID
        let mediaType: String
        let tmdbID: Int
        let body: String
        enum CodingKeys: String, CodingKey {
            case id, body, authorID = "author_id", mediaType = "media_type", tmdbID = "tmdb_id"
        }
    }

    /// Отправляет всё неотправленное по очереди; при ошибке остаётся в очереди до следующего запуска.
    @discardableResult
    private func push(_ user: UserAccount) -> Task<Void, Never> {
        directory.enqueue { [self] in
            let st = state(user.id)
            for movieID in st.dirty.sorted() {
                guard let review = local.review(by: user, movieID: movieID) else {
                    st.dirty.remove(movieID)
                    continue
                }
                let type = movieID < 0 ? "tv" : "movie", number = abs(movieID)
                let media = MediaRow(
                    mediaType: type, tmdbID: number, title: review.movieTitle, year: review.year, posterPath: review.posterPath)
                let rating = RatingRow(userID: user.id, mediaType: type, tmdbID: number, rating: review.rating)
                let body = review.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let row = ReviewRow(id: review.id, authorID: user.id, mediaType: type, tmdbID: number, body: body)
                do {
                    try await client.from("media").upsert(media, onConflict: "media_type,tmdb_id", ignoreDuplicates: true)
                        .execute()
                    try await client.from("ratings").upsert(rating, onConflict: "user_id,media_type,tmdb_id").execute()
                    if body.isEmpty {
                        try await client.from("reviews").delete().eq("author_id", value: user.id)
                            .eq("media_type", value: type).eq("tmdb_id", value: number).execute()
                    } else {
                        try await client.from("reviews").upsert(row, onConflict: "author_id,media_type,tmdb_id").execute()
                    }
                    st.dirty.remove(movieID)
                    requested.remove(movieID)
                } catch {
                    ToastCenter.shared.show(String(localized: "Could not save to the cloud. Check your connection."))
                    return
                }
            }
            for movieID in st.deleted.sorted() {
                let type = movieID < 0 ? "tv" : "movie", number = abs(movieID)
                do {
                    try await client.from("reviews").delete().eq("author_id", value: user.id)
                        .eq("media_type", value: type).eq("tmdb_id", value: number).execute()
                    try await client.from("ratings").delete().eq("user_id", value: user.id)
                        .eq("media_type", value: type).eq("tmdb_id", value: number).execute()
                    st.deleted.remove(movieID)
                    requested.remove(movieID)
                } catch {
                    return
                }
            }
            bump += 1
        }
    }
}
