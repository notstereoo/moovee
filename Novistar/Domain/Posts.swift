import Foundation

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

/// Комментарий под постом.
struct PostComment: Identifiable, Hashable, Sendable {
    let id: UUID
    let postID: UUID
    let authorID: UUID
    var authorUsername: String
    var authorName: String
    var text: String
    var createdAt: Date
    /// Фото автора: ссылка на сервере либо сами данные (локальное хранилище). Без фото — буква имени.
    var avatarURL: URL? = nil
    var avatarData: Data? = nil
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
