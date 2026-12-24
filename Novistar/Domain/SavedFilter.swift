import Foundation

/// Фильтр «All Saved» и «Watched»: работает по тому, что сохранено в самой записи фильма.
struct SavedFilter: Equatable {
    /// Остаются фильмы, где есть все выбранные жанры (как в жанрах на странице подборки).
    var genres: Set<String> = []
    var yearFrom: Int?
    var yearTo: Int?
    /// Минимальная оценка TMDB (0 — любая).
    var minRating: Double = 0
    var maxRuntime: Int?
    /// Добавлены за последние N дней.
    var addedWithinDays: Int?

    var activeCount: Int {
        [!genres.isEmpty, yearFrom != nil || yearTo != nil, minRating > 0, maxRuntime != nil, addedWithinDays != nil]
            .filter { $0 }.count
    }

    var isActive: Bool { activeCount > 0 }

    /// Фильм без нужных данных (года, оценки, длительности) не проходит соответствующее условие.
    func matches(_ item: CollectionItem, now: Date = .now) -> Bool {
        if !genres.isEmpty, !genres.isSubset(of: Set(item.genres.split(separator: "|").map(String.init))) { return false }
        if yearFrom != nil || yearTo != nil {
            guard let year = item.year.flatMap({ Int($0.prefix(4)) }) else { return false }
            if let yearFrom, year < yearFrom { return false }
            if let yearTo, year > yearTo { return false }
        }
        if minRating > 0, (item.rating ?? 0) < minRating { return false }
        if let maxRuntime {
            guard let runtime = item.runtime, runtime > 0, runtime <= maxRuntime else { return false }
        }
        if let addedWithinDays, item.addedAt < now.addingTimeInterval(-Double(addedWithinDays) * 86_400) { return false }
        return true
    }
}

/// Дозагружает жанры и длительность: фильмы, добавленные из ленты и поиска, хранят только название и постер.
@MainActor
func backfillDetails(of items: [CollectionItem], catalog: any MovieCatalog, limit: Int) async {
    guard catalog.isConfigured else { return }
    let missing = Dictionary(grouping: items.filter { $0.genres.isEmpty && $0.runtime == nil }, by: \.movieID)
    var changed = false
    for (movieID, same) in missing.prefix(limit) {
        if Task.isCancelled { break }
        guard let movie = try? await catalog.details(id: movieID) else { continue }
        let names = (movie.genres ?? []).map(\.name).joined(separator: "|")
        for item in same where item.modelContext != nil {
            item.genres = names
            item.runtime = movie.runtime
            changed = true
        }
    }
    if changed { try? items.first { $0.modelContext != nil }?.modelContext?.save() }
}
