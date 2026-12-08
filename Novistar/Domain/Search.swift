import Foundation

/// Порядок результатов поиска подборок: чем меньше число, тем выше в списке.
enum CollectionSearch {
    /// Название подборки → жанр → название фильма → теги и слова в описании. `nil` — не подходит.
    static func rank(query: String, title: String, genres: [String], filmTitles: [String], details: String) -> Int? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // Тег можно искать и с решёткой, и без неё.
        let tag = q.hasPrefix("#") ? String(q.dropFirst()) : q
        guard !tag.isEmpty else { return nil }
        func has(_ text: String, _ needle: String) -> Bool { text.localizedCaseInsensitiveContains(needle) }
        if has(title, q) { return 0 }
        if genres.contains(where: { has($0, q) }) { return 1 }
        if filmTitles.contains(where: { has($0, q) }) { return 2 }
        if has(details, tag) { return 3 }
        return nil
    }
}

/// Открытое из поиска: фильм или сериал, актёр, пользователь.
struct RecentSearch: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case title, person, user }

    let kind: Kind
    /// Id каталога (у сериалов отрицательный) для фильмов и людей.
    var number: Int = 0
    var userID: UUID? = nil
    var name: String
    var detail: String? = nil
    var imagePath: String? = nil

    var id: String { "\(kind.rawValue)-\(number)-\(userID?.uuidString ?? "")" }

    static func title(_ movie: Movie) -> RecentSearch {
        RecentSearch(kind: .title, number: movie.id, name: movie.title, detail: movie.year, imagePath: movie.posterPath)
    }

    static func person(_ person: PersonRef) -> RecentSearch {
        RecentSearch(kind: .person, number: person.id, name: person.name, imagePath: person.profilePath)
    }

    static func user(id: UUID, username: String, name: String) -> RecentSearch {
        RecentSearch(kind: .user, userID: id, name: name, detail: username)
    }

    var movie: Movie {
        Movie(
            id: number, title: name, overview: nil, posterPath: imagePath, backdropPath: nil, releaseDate: detail,
            voteAverage: nil, runtime: nil, genres: nil)
    }
}

/// История поиска: своя у каждого аккаунта, новые сверху, не больше `limit`.
@MainActor @Observable
final class RecentSearchStore {
    static let limit = 20
    private(set) var items: [RecentSearch] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var key = ""

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load(for userID: UUID) {
        key = "recentSearches.\(userID.uuidString)"
        let data = defaults.data(forKey: key) ?? Data()
        items = (try? JSONDecoder().decode([RecentSearch].self, from: data)) ?? []
    }

    func record(_ item: RecentSearch) {
        items.removeAll { $0.id == item.id }
        items.insert(item, at: 0)
        items = Array(items.prefix(Self.limit))
        save()
    }

    func clear() {
        items = []
        save()
    }

    private func save() {
        guard !key.isEmpty else { return }
        defaults.set(try? JSONEncoder().encode(items), forKey: key)
    }
}
