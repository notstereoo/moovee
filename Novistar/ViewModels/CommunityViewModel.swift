import Foundation
import Observation

/// Подборки пользователей по популярности (числу лайков), порциями.
@MainActor @Observable
final class CommunityViewModel {
    private(set) var isLoading = false
    /// Лайки по id подборки.
    private(set) var likes: [UUID: Int] = [:]
    /// Уже загруженные подборки по порядку. Храним id, а не объекты: копию на устройстве могут удалить.
    private var shownIDs: [UUID] = []

    @ObservationIgnored private var rankedIDs: [UUID] = []
    @ObservationIgnored private var nextIndex = 0
    @ObservationIgnored private var lastRefresh: Date?
    @ObservationIgnored private let directory: RemoteDirectory?
    @ObservationIgnored private let repository: any CollectionRepository
    @ObservationIgnored private let social: any SocialRepository
    private let pageSize = 10
    /// Свой порядок (например, «по вкусу»); `nil` — по популярности.
    @ObservationIgnored private let ranking: (() async throws -> [(id: UUID, likes: Int)])?

    init(
        directory: RemoteDirectory?, collections: any CollectionRepository, social: any SocialRepository,
        ranking: (() async throws -> [(id: UUID, likes: Int)])? = nil
    ) {
        self.directory = directory
        self.repository = collections
        self.social = social
        self.ranking = ranking
    }

    @ObservationIgnored private var generation = 0

    /// Забыть загруженное: другой пользователь или другие предпочтения.
    func reset() {
        generation += 1
        isLoading = false
        shownIDs = []
        rankedIDs = []
        likes = [:]
        nextIndex = 0
        lastRefresh = nil
    }

    var collections: [MovieCollection] {
        _ = repository.revision
        if let directory {
            _ = directory.revision
            return shownIDs.compactMap { directory.collection(id: $0) }
        }
        let local = Dictionary(localPublic().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return shownIDs.compactMap { local[$0] }
    }

    /// Рейтинг перечитываем не чаще раза в минуту.
    func refreshIfStale() async {
        if let lastRefresh, Date().timeIntervalSince(lastRefresh) < 60 { return }
        guard !isLoading else { return }
        isLoading = true
        let started = generation
        do {
            let ranked: [(id: UUID, likes: Int)]
            if let ranking {
                ranked = try await ranking()
            } else if let directory {
                ranked = try await directory.popularCollections()
            } else {
                ranked = localPublic().map { (id: $0.id, likes: social.saveCount(of: $0)) }.sorted { $0.likes > $1.likes }
            }
            guard started == generation else { return }
            likes = Dictionary(ranked.map { ($0.id, $0.likes) }, uniquingKeysWith: { a, _ in a })
            rankedIDs = ranked.map(\.id)
            lastRefresh = .now
            // Уже открытое число подборок сохраняем, чтобы список не схлопывался под пальцем.
            let count = max(shownIDs.count, pageSize)
            let page = Array(rankedIDs.prefix(count))
            try await directory?.mirrorCollections(page)
            guard started == generation else { return }
            shownIDs = page
            nextIndex = page.count
        } catch {
            // Нет сети: остаётся то, что уже показано.
        }
        if started == generation { isLoading = false }
    }

    func loadMore() async {
        guard !isLoading, nextIndex < rankedIDs.count else { return }
        isLoading = true
        let page = Array(rankedIDs.dropFirst(nextIndex).prefix(pageSize))
        let started = generation
        do {
            try await directory?.mirrorCollections(page)
            guard started == generation else { return }
            shownIDs += page
            nextIndex += page.count
        } catch {
            // Повторим, когда конец списка снова появится на экране.
        }
        if started == generation { isLoading = false }
    }

    private func localPublic() -> [MovieCollection] {
        repository.publicCollections(excluding: nil).filter { $0.editorialKey.isEmpty && !$0.items.isEmpty }
    }
}
