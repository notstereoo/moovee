import Foundation

/// Ссылки на фильмы и сериалы: `novistar://movie/603`, `novistar://tv/1396`,
/// а с настроенным веб-адресом — `https://…/movie/603`. Сериалы внутри приложения имеют отрицательный `id`.
enum TitleLink {
    static let scheme = "novistar"

    /// Веб-адрес из Info.plist (`SHARE_LINK_BASE_URL`); пусто — делимся ссылкой со своей схемой.
    static var configuredBase: URL? {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "ShareLinkBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil }
    }

    static func url(movieID: Int, base: URL?) -> URL {
        let path = "\(movieID < 0 ? "tv" : "movie")/\(abs(movieID))"
        if let base { return base.appending(path: path) }
        return URL(string: "\(scheme)://\(path)")!
    }

    /// `id` фильма из ссылки; `nil`, если это не ссылка на фильм или сериал.
    static func movieID(from url: URL) -> Int? {
        let linkScheme = url.scheme?.lowercased()
        let isOwnScheme = linkScheme == scheme
        guard isOwnScheme || linkScheme == "https" else { return nil }
        // В `novistar://movie/603` слово «movie» разбирается как host.
        let parts = (isOwnScheme ? [url.host() ?? ""] : []) + url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2, let id = Int(parts[parts.count - 1]), id > 0 else { return nil }
        switch parts[parts.count - 2] {
        case "movie": return id
        case "tv": return -id
        default: return nil
        }
    }

    /// Текст для системного меню «Поделиться».
    static func shareText(for movie: Movie, base: URL? = configuredBase) -> String {
        let year = movie.year.map { " (\($0))" } ?? ""
        return "\(movie.title)\(year) — Novistar\n\(url(movieID: movie.id, base: base).absoluteString)"
    }
}
