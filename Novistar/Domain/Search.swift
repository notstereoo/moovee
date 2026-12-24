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
    /// Когда открыли; по нему сливаются истории с разных устройств.
    var at: Date? = nil

    var id: String { "\(kind.rawValue)-\(number)-\(userID?.uuidString ?? "")" }

    static func title(_ movie: Movie) -> RecentSearch {
        RecentSearch(kind: .title, number: movie.id, name: movie.title, detail: movie.year, imagePath: movie.posterPath)
    }

    static func person(_ person: PersonRef) -> RecentSearch {
        RecentSearch(kind: .person, number: person.id, name: person.name, imagePath: person.profilePath)
    }

    /// `imagePath` у пользователя — полная ссылка на аватарку.
    static func user(id: UUID, username: String, name: String, avatar: URL? = nil) -> RecentSearch {
        RecentSearch(kind: .user, userID: id, name: name, detail: username, imagePath: avatar?.absoluteString)
    }

    var movie: Movie {
        Movie(
            id: number, title: name, overview: nil, posterPath: imagePath, backdropPath: nil, releaseDate: detail,
            voteAverage: nil, runtime: nil, genres: nil)
    }
}

/// Серверное хранилище истории поиска: чтобы она была одинаковой на всех устройствах аккаунта.
@MainActor
protocol RecentSearchRemote: AnyObject {
    func fetch() async throws -> [RecentSearch]
    func upsert(_ item: RecentSearch) async throws
    func clear() async throws
}

/// История поиска: своя у каждого аккаунта, новые сверху, не больше `limit`.
/// Локальная копия показывается сразу, затем сливается с серверной.
@MainActor @Observable
final class RecentSearchStore {
    static let limit = 20
    private(set) var items: [RecentSearch] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let remote: (any RecentSearchRemote)?
    @ObservationIgnored private var key = ""
    @ObservationIgnored private var syncing: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, remote: (any RecentSearchRemote)? = nil) {
        self.defaults = defaults
        self.remote = remote
    }

    func load(for userID: UUID) {
        let newKey = "recentSearches.\(userID.uuidString)"
        guard newKey != key else { sync(); return }
        key = newKey
        let data = defaults.data(forKey: key) ?? Data()
        items = (try? JSONDecoder().decode([RecentSearch].self, from: data)) ?? []
        sync()
    }

    func record(_ item: RecentSearch) {
        var item = item
        item.at = Date()
        items.removeAll { $0.id == item.id }
        items.insert(item, at: 0)
        items = Array(items.prefix(Self.limit))
        save()
        guard let remote else { return }
        Task { try? await remote.upsert(item) }
    }

    func clear() {
        items = []
        save()
        guard let remote else { return }
        Task { try? await remote.clear() }
    }

    /// Подтягивает серверную историю и объединяет с локальной; то, чего нет на сервере, отправляет туда.
    func sync() {
        guard let remote, !key.isEmpty else { return }
        let owner = key
        syncing?.cancel()
        syncing = Task { [weak self] in
            guard let fetched = try? await remote.fetch(), let self, !Task.isCancelled, self.key == owner else { return }
            let serverIDs = Set(fetched.map(\.id))
            var byID: [String: RecentSearch] = [:]
            for item in fetched + self.items {
                if let old = byID[item.id], (old.at ?? .distantPast) >= (item.at ?? .distantPast) { continue }
                byID[item.id] = item
            }
            let merged = byID.values.sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) }
            self.items = Array(merged.prefix(Self.limit))
            self.save()
            for item in self.items where !serverIDs.contains(item.id) { try? await remote.upsert(item) }
        }
    }

    private func save() {
        guard !key.isEmpty else { return }
        defaults.set(try? JSONEncoder().encode(items), forKey: key)
    }
}
