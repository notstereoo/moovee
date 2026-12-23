import Foundation

/// Подборка, на которую ведёт ссылка.
struct LinkedCollection: Identifiable, Hashable {
    let id: UUID
    let ownerID: UUID?
    /// Непусто у редакционных подборок Novistar.
    let editorialKey: String
}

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

    /// Ссылка на подборку. Владелец нужен, чтобы получатель мог подгрузить её с сервера; редакционные подборки
    /// есть в каждой установке и находятся по ключу.
    static func url(for link: LinkedCollection, base: URL?) -> URL {
        var url: URL
        if !link.editorialKey.isEmpty {
            url = URL(string: "\(scheme)://collection/editorial")!
            url.append(queryItems: [URLQueryItem(name: "key", value: link.editorialKey)])
            return url
        }
        url = base?.appending(path: "collections/\(link.id.uuidString.lowercased())")
            ?? URL(string: "\(scheme)://collection/\(link.id.uuidString.lowercased())")!
        if let owner = link.ownerID { url.append(queryItems: [URLQueryItem(name: "owner", value: owner.uuidString.lowercased())]) }
        return url
    }

    /// Подборка из ссылки; `nil`, если это не ссылка на подборку.
    static func collection(from url: URL) -> LinkedCollection? {
        let linkScheme = url.scheme?.lowercased()
        let isOwnScheme = linkScheme == scheme
        guard isOwnScheme || linkScheme == "https" else { return nil }
        let parts = (isOwnScheme ? [url.host() ?? ""] : []) + url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2, ["collection", "collections"].contains(parts[parts.count - 2]) else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if parts.last == "editorial" {
            return value("key").map { LinkedCollection(id: UUID(), ownerID: nil, editorialKey: $0) }
        }
        guard let id = UUID(uuidString: parts[parts.count - 1]) else { return nil }
        return LinkedCollection(id: id, ownerID: value("owner").flatMap(UUID.init(uuidString:)), editorialKey: "")
    }

    /// Адрес веб-версии из Info.plist (`WEB_BASE_URL`): по нему открываются приглашения в комнату.
    static var webBase: URL? {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "WebBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.flatMap { $0.hasPrefix("https://") ? URL(string: $0) : nil }
    }

    /// Приглашение в комнату: `https://…/room/123456`, без веб-адреса — `novistar://room/123456`.
    static func url(roomCode: String, base: URL?) -> URL {
        base?.appending(path: "room/\(roomCode)") ?? URL(string: "\(scheme)://room/\(roomCode)")!
    }

    static func roomCode(from url: URL) -> String? {
        let linkScheme = url.scheme?.lowercased()
        let isOwnScheme = linkScheme == scheme
        guard isOwnScheme || linkScheme == "https" else { return nil }
        let parts = (isOwnScheme ? [url.host() ?? ""] : []) + url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2, parts[parts.count - 2] == "room", let code = parts.last,
            code.count == RoomRules.codeLength, code.allSatisfy({ $0.isASCII && $0.isNumber })
        else { return nil }
        return code
    }

    static func shareText(roomCode: String, base: URL? = webBase) -> String {
        "Let’s pick a movie together on Novistar. Room code: \(roomCode)\n\(url(roomCode: roomCode, base: base).absoluteString)"
    }

    /// Ссылка на профиль: `novistar://user/<id>`.
    static func url(userID: UUID) -> URL {
        URL(string: "\(scheme)://user/\(userID.uuidString.lowercased())")!
    }

    /// `id` пользователя из ссылки; `nil`, если это не ссылка на профиль.
    static func userID(from url: URL) -> UUID? {
        guard url.scheme?.lowercased() == scheme, url.host()?.lowercased() == "user" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }

    /// Текст «Поделиться» для профиля.
    static func shareText(for user: UserAccount) -> String {
        "\(user.shownName) (@\(user.username)) — Novistar\n\(url(userID: user.id).absoluteString)"
    }

    /// Текст «Поделиться» для подборки: название, фильмы списком и ссылка (у приватной ссылки нет).
    static func shareText(collectionTitle: String, films: [String], link: LinkedCollection?, base: URL? = configuredBase) -> String {
        let limit = 20
        var lines = ["\(collectionTitle) — Novistar"]
        lines += films.prefix(limit).enumerated().map { "\($0.offset + 1). \($0.element)" }
        if films.count > limit { lines.append("…and \(films.count - limit) more") }
        if let link { lines.append(url(for: link, base: base).absoluteString) }
        return lines.joined(separator: "\n")
    }

    /// Текст «Поделиться» для человека: своей страницы по ссылке у него нет, поэтому ведём в каталог TMDB.
    static func shareText(personID: Int, name: String) -> String {
        "\(name) — Novistar\nhttps://www.themoviedb.org/person/\(personID)"
    }

    /// Текст для системного меню «Поделиться».
    static func shareText(for movie: Movie, base: URL? = configuredBase) -> String {
        let year = movie.year.map { " (\($0))" } ?? ""
        return "\(movie.title)\(year) — Novistar\n\(url(movieID: movie.id, base: base).absoluteString)"
    }
}
