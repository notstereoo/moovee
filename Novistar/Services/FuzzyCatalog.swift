import Foundation

/// Умный поиск поверх каталога: если по запросу как есть нет ничего похожего, спрашивает другие написания,
/// добавляет самое популярное и отбирает то, что похоже на слух. Остальные запросы идут без изменений.
struct FuzzyCatalog: MovieCatalog {
    let base: any MovieCatalog

    private static let limit = 20
    /// Короче — слишком много случайных совпадений.
    private static let minimumLength = 4

    func search(query: String, page: Int) async throws -> MoviePage {
        let direct = try await base.search(query: query, page: page)
        guard let found = await rescue(
            query: query, page: page, direct: direct.results, name: \.title, weight: { $0.popularity ?? 0 },
            fetch: { try await base.search(query: $0, page: 1).results },
            popular: { number in
                var filter = DiscoverFilter()
                filter.minVotes = 1500
                return try await base.discover(filter, page: number).results
            })
        else { return direct }
        var result = MoviePage(page: direct.page, results: found, totalPages: max(1, direct.totalPages))
        result.isFromCache = direct.isFromCache
        return result
    }

    func searchSeries(query: String, page: Int) async throws -> MoviePage {
        let direct = try await base.searchSeries(query: query, page: page)
        guard let found = await rescue(
            query: query, page: page, direct: direct.results, name: \.title, weight: { $0.popularity ?? 0 },
            fetch: { try await base.searchSeries(query: $0, page: 1).results },
            popular: { number in
                var filter = DiscoverFilter(series: true)
                filter.minVotes = 300
                return try await base.discover(filter, page: number).results
            })
        else { return direct }
        var result = MoviePage(page: direct.page, results: found, totalPages: max(1, direct.totalPages))
        result.isFromCache = direct.isFromCache
        return result
    }

    func searchPeople(query: String, page: Int) async throws -> PersonPage {
        let direct = try await base.searchPeople(query: query, page: page)
        guard let found = await rescue(
            query: query, page: page, direct: direct.results, name: \.name, weight: { $0.popularity ?? 0 },
            fetch: { try await base.searchPeople(query: $0, page: 1).results },
            popular: { try await base.popularPeople(page: $0).results })
        else { return direct }
        return PersonPage(page: direct.page, results: found, totalPages: max(1, direct.totalPages))
    }

    /// `nil` — обычный ответ годится или похожего не нашлось.
    private func rescue<Item: Sendable & Identifiable>(
        query: String, page: Int, direct: [Item], name: @escaping (Item) -> String, weight: (Item) -> Double,
        fetch: @escaping @Sendable (String) async throws -> [Item],
        popular: @escaping @Sendable (Int) async throws -> [Item]
    ) async -> [Item]? where Item.ID == Int {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard page == 1, text.count >= Self.minimumLength else { return nil }
        let best = direct.map { FuzzyMatch.score(text, name($0)) }.max() ?? 0
        guard best < FuzzyMatch.good else { return nil }

        let candidates = await withTaskGroup(of: [Item].self) { group in
            for variant in FuzzyMatch.variants(of: text) {
                group.addTask { (try? await fetch(variant)) ?? [] }
            }
            for number in 1...8 {
                group.addTask { (try? await popular(number)) ?? [] }
            }
            var all: [Item] = []
            for await items in group { all += items }
            return all
        }

        var seen: Set<Int> = []
        let matches = candidates.filter { seen.insert($0.id).inserted }
            .map { (score: FuzzyMatch.score(text, name($0)), weight: weight($0), item: $0) }
            .filter { $0.score >= FuzzyMatch.threshold }
            // Сначала по похожести (ступенями по 0,05), внутри ступени — по популярности.
            .sorted {
                let a = Int($0.score * 20), b = Int($1.score * 20)
                return a != b ? a > b : ($0.weight, $1.item.id) > ($1.weight, $0.item.id)
            }
        guard let top = matches.first else { return nil }

        // Каталог ищет и по другим названиям (например, русским): такие ответы выше, если догадка не явно лучше.
        let guessesFirst = direct.isEmpty || top.score >= best + 0.15
        let guesses = matches.prefix(Self.limit).map(\.item)
        var used: Set<Int> = []
        return (guessesFirst ? guesses + direct : direct + guesses).filter { used.insert($0.id).inserted }
    }

    // MARK: Без изменений

    var isConfigured: Bool { base.isConfigured }
    func trending(page: Int) async throws -> MoviePage { try await base.trending(page: page) }
    func details(id: Int) async throws -> Movie { try await base.details(id: id) }
    func person(id: Int) async throws -> Person { try await base.person(id: id) }
    func popularPeople(page: Int) async throws -> PersonPage { try await base.popularPeople(page: page) }
    func trendingSeries(page: Int) async throws -> MoviePage { try await base.trendingSeries(page: page) }
    func discover(_ filter: DiscoverFilter, page: Int) async throws -> MoviePage {
        try await base.discover(filter, page: page)
    }
    func extras(id: Int, region: String) async throws -> TitleExtras { try await base.extras(id: id, region: region) }
    func season(tvID: Int, number: Int) async throws -> SeasonDetail { try await base.season(tvID: tvID, number: number) }
    func franchise(id: Int) async throws -> Franchise { try await base.franchise(id: id) }
    func hero(id: Int) async throws -> HeroArt { try await base.hero(id: id) }
}
