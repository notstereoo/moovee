import Foundation

/// Способ показа фильмов внутри подборки.
enum CollectionSort: String, CaseIterable, Identifiable {
    case added, title, year, rating, manual

    var id: String { rawValue }

    var title: String {
        switch self {
        case .added: String(localized: "Newest first")
        case .title: String(localized: "By title")
        case .year: String(localized: "By year")
        case .rating: String(localized: "By rating")
        case .manual: String(localized: "Author's order")
        }
    }

    var systemImage: String {
        switch self {
        case .added: "clock"
        case .title: "textformat"
        case .year: "calendar"
        case .rating: "star"
        case .manual: "hand.draw"
        }
    }
}

extension MovieCollection {
    /// Фильмы переставляли вручную: позиции идут не в том порядке, в каком фильмы добавляли.
    var isRearranged: Bool {
        let added = items.sorted { $0.position < $1.position }.map(\.addedAt)
        return zip(added, added.dropFirst()).contains { $0 > $1 }
    }

    func items(sortedBy sort: CollectionSort) -> [CollectionItem] {
        switch sort {
        case .added:
            return items.sorted { $0.addedAt > $1.addedAt }
        case .title:
            return items.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .year:
            return items.sorted { Self.descending($0.year, $1.year, tie: ($0, $1)) }
        case .rating:
            return items.sorted { Self.descending($0.rating, $1.rating, tie: ($0, $1)) }
        case .manual:
            return items.sorted { ($0.position, $1.addedAt) < ($1.position, $0.addedAt) }
        }
    }

    /// Убывание; значения `nil` — в конце; при равенстве — новые добавленные выше.
    private static func descending<T: Comparable>(
        _ a: T?, _ b: T?, tie: (CollectionItem, CollectionItem)
    ) -> Bool {
        switch (a, b) {
        case let (a?, b?) where a != b: return a > b
        case (_?, nil): return true
        case (nil, _?): return false
        default: return tie.0.addedAt > tie.1.addedAt
        }
    }
}

/// Встроенные личные подборки, закреплённые над остальными.
enum SystemList: Hashable, CaseIterable {
    case saved, watched

    var title: String {
        switch self {
        case .saved: String(localized: "All Saved")
        case .watched: String(localized: "Watched")
        }
    }

    /// Ключ, под которым запоминается порядок.
    var sortKey: String { self == .saved ? "allSavedSort" : "watchedSort" }
}

/// Что показывать в «All Saved» и «Watched».
enum SavedKind: String, CaseIterable, Identifiable {
    case all, movies, series
    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .movies: String(localized: "Movies")
        case .series: String(localized: "Series")
        }
    }
}

/// Порядок в «All Saved».
enum SavedSort: String, CaseIterable, Identifiable {
    case newest, oldest, title, year, rating
    var id: String { rawValue }

    var title: String {
        switch self {
        case .newest: String(localized: "Recently added")
        case .oldest: String(localized: "Added first")
        case .title: String(localized: "By title")
        case .year: String(localized: "By year")
        case .rating: String(localized: "By rating")
        }
    }
}

func savedItems(
    _ items: [CollectionItem], kind: SavedKind, sort: SavedSort, query: String, filter: SavedFilter = SavedFilter()
) -> [CollectionItem] {
    let text = query.trimmingCharacters(in: .whitespaces)
    let list = items.filter { item in
        // У сериалов id отрицательный.
        (kind == .all || (kind == .series) == (item.movieID < 0))
            && (text.isEmpty || item.title.localizedStandardContains(text))
            && filter.matches(item)
    }
    let newest = list.sorted { $0.addedAt > $1.addedAt }
    switch sort {
    case .newest: return newest
    case .oldest: return newest.reversed()
    case .title: return newest.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    case .year: return newest.sorted { ($0.year.map { "\($0)" } ?? "") > ($1.year.map { "\($0)" } ?? "") }
    case .rating: return newest.sorted { ($0.rating ?? 0) > ($1.rating ?? 0) }
    }
}

/// Перемещение элементов списка в духе `onMove` (без зависимости от SwiftUI).
func reordered<T>(_ list: [T], from source: IndexSet, to destination: Int) -> [T] {
    var result = list
    let moving = source.sorted().map { list[$0] }
    let insertAt = destination - source.filter { $0 < destination }.count
    for index in source.sorted(by: >) { result.remove(at: index) }
    result.insert(contentsOf: moving, at: min(max(insertAt, 0), result.count))
    return result
}
