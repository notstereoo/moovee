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

    init(directory: RemoteDirectory?, collections: any CollectionRepository, social: any SocialRepository) {
        self.directory = directory
        self.repository = collections
        self.social = social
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
        do {
            let ranked: [(id: UUID, likes: Int)]
            if let directory {
                ranked = try await directory.popularCollections()
            } else {
                ranked = localPublic().map { (id: $0.id, likes: social.saveCount(of: $0)) }.sorted { $0.likes > $1.likes }
            }
            likes = Dictionary(ranked.map { ($0.id, $0.likes) }, uniquingKeysWith: { a, _ in a })
            rankedIDs = ranked.map(\.id)
            lastRefresh = .now
            // Уже открытое число подборок сохраняем, чтобы список не схлопывался под пальцем.
            let count = max(shownIDs.count, pageSize)
            let page = Array(rankedIDs.prefix(count))
            try await directory?.mirrorCollections(page)
            shownIDs = page
            nextIndex = page.count
        } catch {
            // Нет сети: остаётся то, что уже показано.
        }
        isLoading = false
    }

    func loadMore() async {
        guard !isLoading, nextIndex < rankedIDs.count else { return }
        isLoading = true
        let page = Array(rankedIDs.dropFirst(nextIndex).prefix(pageSize))
        do {
            try await directory?.mirrorCollections(page)
            shownIDs += page
            nextIndex += page.count
        } catch {
            // Повторим, когда конец списка снова появится на экране.
        }
        isLoading = false
    }

    private func localPublic() -> [MovieCollection] {
        repository.publicCollections(excluding: nil).filter { $0.editorialKey.isEmpty && !$0.items.isEmpty }
    }
}
