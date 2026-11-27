import Foundation
import SwiftData

/// Редакционные подборки CineBoard («Топ-10 фильмов всех времён», «Лучшие ужасы» и т. д.).
/// Это обычные публичные подборки служебного профиля `cineboard`: их можно открыть, сохранить себе и лайкать так же,
/// как подборки людей. Списки зафиксированы в `curated.json` (собираются скриптом `scripts/build_curated.py`).
@MainActor
enum EditorialSeeder {
    static let username = "cineboard"

    struct File: Decodable {
        let collections: [Entry]
    }

    struct Entry: Decodable {
        let id: String
        let kind: String
        let title: String
        let description: String
        let theme: String
        let items: [Item]
    }

    struct Item: Decodable {
        let id: Int
        let title: String
        let year: String?
        let poster: String?
        let rating: Double?
        let runtime: Int?
        let genres: [String]
    }

    static func loadEntries(from bundle: Bundle = .main) -> [Entry] {
        guard let url = bundle.url(forResource: "curated", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let file = try? JSONDecoder().decode(File.self, from: data)
        else { return [] }
        return file.collections
    }

    /// Добавляет недостающие редакционные подборки; повторный вызов ничего не дублирует.
    static func seedIfNeeded(_ context: ModelContext, entries: [Entry]? = nil) {
        let entries = entries ?? loadEntries()
        guard !entries.isEmpty else { return }
        let users = (try? context.fetch(FetchDescriptor<UserAccount>())) ?? []
        let editor: UserAccount
        if let existing = users.first(where: { $0.username == username }) {
            editor = existing
        } else {
            editor = UserAccount(
                username: username, bio: "Hand-picked collections from the CineBoard team.", isDemo: true)
            editor.displayName = "CineBoard"
            context.insert(editor)
        }
        let have = Set(editor.collections.map(\.editorialKey))
        let base = Date.now
        for entry in entries where !have.contains(entry.id) {
            let c = MovieCollection(title: entry.title, details: entry.description, isPublic: true)
            c.editorialKey = entry.id
            c.themeID = entry.theme
            context.insert(c)
            c.owner = editor
            for (rank, film) in entry.items.enumerated() {
                let movie = Movie(
                    id: film.id, title: film.title, overview: nil, posterPath: film.poster, backdropPath: nil,
                    releaseDate: film.year, voteAverage: film.rating, runtime: film.runtime,
                    genres: film.genres.map { Movie.Genre(id: 0, name: $0) })
                let item = CollectionItem(movie: movie)
                context.insert(item)
                item.collection = c
                item.position = rank
                // Первое место — самое «свежее», чтобы обложка и порядок по умолчанию совпадали.
                item.addedAt = base.addingTimeInterval(-Double(rank))
                item.refreshedAt = base
            }
        }
        try? context.save()
    }
}
