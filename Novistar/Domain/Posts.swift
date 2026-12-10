import Foundation

/// Тип поста в социальной ленте.
enum PostKind: String, Codable, Sendable {
    case collection, review
    /// Обычный пост про фильм или сериал (без оценки).
    case topic
}

/// Фильм или сериал, о котором пост.
struct MovieSnapshot: Codable, Hashable, Sendable {
    var movieID: Int
    var title: String
    var year: String?
    var posterPath: String?

    init(_ movie: Movie) {
        self.init(movieID: movie.id, title: movie.title, year: movie.year, posterPath: movie.posterPath)
    }

    init(movieID: Int, title: String, year: String?, posterPath: String?) {
        self.movieID = movieID
        self.title = title
        self.year = year
        self.posterPath = posterPath
    }

    var movie: Movie {
        Movie(
            id: movieID, title: title, overview: nil, posterPath: posterPath, backdropPath: nil,
            releaseDate: year, voteAverage: nil, runtime: nil, genres: nil)
    }
}

/// Снимок подборки на момент публикации: пост не зависит от того, что автор потом изменит у себя.
struct CollectionSnapshot: Codable, Hashable, Sendable {
    var collectionID: UUID
    var title: String
    var details: String
    var themeID: String
    var posterPaths: [String]
    var filmCount: Int
}

/// Снимок отзыва: оценка 1–10 и текст.
struct ReviewSnapshot: Codable, Hashable, Sendable {
    var reviewID: UUID
    var movieID: Int
    var title: String
    var year: String?
    var posterPath: String?
    var rating: Int
    var text: String

    var movie: Movie {
        Movie(
            id: movieID, title: title, overview: nil, posterPath: posterPath, backdropPath: nil,
            releaseDate: year, voteAverage: nil, runtime: nil, genres: nil)
    }
}

/// Пост в ленте. Автор хранится снимком (имя и никнейм), чтобы лента показывалась без отдельных запросов.
struct FeedPost: Identifiable, Hashable, Sendable {
    let id: UUID
    let authorID: UUID
    var authorUsername: String
    var authorName: String
    var kind: PostKind
    var caption: String
    var createdAt: Date
    var collection: CollectionSnapshot?
    var review: ReviewSnapshot?
    /// Фильм поста-темы (у оценок фильм лежит внутри `review`).
    var topic: MovieSnapshot? = nil
    var likeCount: Int
    var isLiked: Bool
    var commentCount: Int = 0
}

/// Комментарий под постом.
struct PostComment: Identifiable, Hashable, Sendable {
    let id: UUID
    let postID: UUID
    let authorID: UUID
    var authorUsername: String
    var authorName: String
    var text: String
    var createdAt: Date
}

/// Причина жалобы. Значения совпадают с ограничением таблицы `reports` на сервере.
enum ReportReason: String, CaseIterable, Identifiable, Sendable {
    case spam, abuse, spoiler, inappropriate, other
    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .spam: "Spam"
        case .abuse: "Harassment or hate"
        case .spoiler: "Spoiler"
        case .inappropriate: "Inappropriate content"
        case .other: "Something else"
        }
    }
}

/// Какую ленту показываем: «Following» — подписки (и свои посты), «Discover» — все остальные.
enum FeedMode: String, CaseIterable, Identifiable {
    case following, discover
    var id: String { rawValue }
}

enum PostRules {
    /// Текст поста про фильм: не пустой и не длиннее лимита.
    static func cleanTopicText(_ text: String) throws -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw PostError.emptyPost }
        guard clean.count <= maxCaptionLength else { throw PostError.tooLong }
        return clean
    }

    /// «2 hr ago»; для только что созданного — «now» вместо «in 0 sec».
    static func ageText(of date: Date, now: Date = .now) -> String {
        guard now.timeIntervalSince(date) >= 60 else { return String(localized: "now") }
        return date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))
    }

    static let maxCaptionLength = 280
    static let feedLimit = 60
    static let maxCommentLength = 500

    static func cleanComment(_ text: String) throws -> String {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw PostError.emptyComment }
        guard clean.count <= maxCommentLength else { throw PostError.commentTooLong }
        return clean
    }
}

enum PostError: LocalizedError {
    case notPublic, tooLong, offline, emptyComment, commentTooLong, unavailable, emptyPost

    var errorDescription: String? {
        switch self {
        case .notPublic: String(localized: "Only public collections can be published.")
        case .tooLong: String(localized: "The caption is too long.")
        case .offline: String(localized: "Could not reach the server. Check your connection and try again.")
        case .emptyComment: String(localized: "Write something first.")
        case .commentTooLong: String(localized: "The comment is too long.")
        case .emptyPost: String(localized: "Write something first.")
        case .unavailable: String(localized: "The server could not complete this. Please try again later.")
        }
    }
}

/// Посты друзей и всех остальных. Методы асинхронные: в облачном режиме это запросы к серверу.
@MainActor
protocol PostRepository: AnyObject {
    /// Растёт при каждом изменении постов — по нему лента обновляется.
    var revision: Int { get }

    /// Посты новые сверху. `following` — id людей, на которых подписан `user`.
    func feed(_ mode: FeedMode, following: Set<UUID>, for user: UserAccount) async throws -> [FeedPost]
    /// Посты одного человека, новые сверху (для его профиля).
    func posts(by authorID: UUID, for viewer: UserAccount) async throws -> [FeedPost]
    func publish(collection: MovieCollection, caption: String, as user: UserAccount) async throws
    func publish(review: Review, caption: String, as user: UserAccount) async throws
    /// Пост про фильм или сериал: каждый вызов создаёт новый пост.
    func publish(topic movie: Movie, text: String, as user: UserAccount) async throws
    func setLiked(_ liked: Bool, post: FeedPost, as user: UserAccount) async throws
    func delete(post: FeedPost, as user: UserAccount) async throws
    /// Комментарии под постом, старые сверху.
    func comments(for post: FeedPost, as user: UserAccount) async throws -> [PostComment]
    func addComment(_ text: String, to post: FeedPost, as user: UserAccount) async throws
    /// Удалить может автор комментария или автор поста.
    func delete(comment: PostComment, on post: FeedPost, as user: UserAccount) async throws
    func report(post: FeedPost, reason: ReportReason, as user: UserAccount) async throws
    /// Подготовка после входа (в локальном режиме — демо-подписка, чтобы в ленте было что смотреть).
    func preload(for user: UserAccount) async
    /// Локальные копии для перехода из поста (если автор или подборка есть на этом устройстве).
    func author(id: UUID) -> UserAccount?
    func collection(id: UUID) -> MovieCollection?
}

extension PostRepository {
    func preload(for user: UserAccount) async {}
    func author(id: UUID) -> UserAccount? { nil }
    func collection(id: UUID) -> MovieCollection? { nil }
}

extension CollectionSnapshot {
    @MainActor init(_ c: MovieCollection) {
        var paths: [String] = []
        if let cover = c.coverPath { paths.append(cover) }
        for item in c.sortedItems {
            guard paths.count < 5, let p = item.posterPath, !paths.contains(p) else { continue }
            paths.append(p)
        }
        self.init(
            collectionID: c.id, title: c.title, details: c.details, themeID: c.themeID, posterPaths: paths,
            filmCount: c.items.count)
    }
}

extension ReviewSnapshot {
    @MainActor init(_ r: Review) {
        self.init(
            reviewID: r.id, movieID: r.movieID, title: r.movieTitle, year: r.year, posterPath: r.posterPath,
            rating: r.rating, text: r.text)
    }
}

extension CollectionTheme {
    /// Тема по сохранённому коду; если не задана — стабильный цвет по названию (как у самой подборки).
    static func resolve(themeID: String, title: String) -> CollectionTheme {
        if let colors = parseCustom(themeID), isCustom(themeID) { return custom(top: colors.top, bottom: colors.bottom) }
        if let chosen = theme(withID: themeID) { return chosen }
        let seed = title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 9973 }
        return all[abs(seed) % all.count]
    }
}
