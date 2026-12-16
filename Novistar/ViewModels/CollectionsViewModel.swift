import Foundation

/// Вкладка «Подборки»: свои подборки и публичные подборки других.
@MainActor @Observable
final class CollectionsViewModel {
    enum Scope: String, CaseIterable, Identifiable {
        case mine, savedCollections
        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .mine: "Created"
            case .savedCollections: "Added"
            }
        }
    }

    var scope: Scope = .mine
    private let repository: any CollectionRepository
    private let social: any SocialRepository
    private let session: AppSession

    init(repository: any CollectionRepository, social: any SocialRepository, session: AppSession) {
        self.repository = repository
        self.social = social
        self.session = session
    }

    var mine: [MovieCollection] {
        _ = repository.revision
        guard let me = session.currentUser else { return [] }
        return ordered(repository.collections(ownedBy: me), key: orderKey(me.id))
    }

    // MARK: Порядок подборок, своих и добавленных чужих (запоминается на этом устройстве)

    /// Меняется при перестановке, чтобы экран перерисовался.
    private var orderRevision = 0
    private func orderKey(_ user: UUID) -> String { "collectionsOrder.\(user.uuidString)" }
    private func savedOrderKey(_ user: UUID) -> String { "savedCollectionsOrder.\(user.uuidString)" }

    /// Расставленные вручную идут в сохранённом порядке, новые — сверху.
    private func ordered(_ list: [MovieCollection], key: String) -> [MovieCollection] {
        _ = orderRevision
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
        let rank = Dictionary(saved.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let fresh = list.filter { rank[$0.id.uuidString] == nil }
        let known = list.filter { rank[$0.id.uuidString] != nil }.sorted { rank[$0.id.uuidString]! < rank[$1.id.uuidString]! }
        return fresh + known
    }

    /// Перестановка в открытом разделе.
    func moveVisible(from: Int, to: Int) {
        guard let me = session.currentUser else { return }
        let ids = reordered(visible, from: IndexSet(integer: from), to: to).map(\.id.uuidString)
        UserDefaults.standard.set(ids, forKey: scope == .mine ? orderKey(me.id) : savedOrderKey(me.id))
        orderRevision += 1
    }

    var others: [MovieCollection] {
        _ = repository.revision
        return repository.publicCollections(excluding: session.currentUser)
    }

    /// Чужие подборки, сохранённые себе.
    var saved: [MovieCollection] {
        _ = social.revision
        _ = repository.revision
        guard let me = session.currentUser else { return [] }
        return ordered(social.savedCollections(of: me), key: savedOrderKey(me.id))
    }

    var watchLater: MovieCollection? {
        _ = repository.revision
        guard let me = session.currentUser else { return nil }
        return repository.existingWatchLater(of: me)
    }

    /// Записи «All Saved» с датой добавления.
    var savedItems: [CollectionItem] { watchLater?.items ?? [] }

    /// Фильмы «Saved» (новые сверху).
    var savedMovies: [Movie] { watchLater?.sortedItems.map(Movie.init(item:)) ?? [] }

    var watched: MovieCollection? {
        _ = repository.revision
        guard let me = session.currentUser else { return nil }
        return repository.existingWatched(of: me)
    }

    /// Записи встроенной подборки с датой добавления.
    func items(of list: SystemList) -> [CollectionItem] {
        switch list {
        case .saved: savedItems
        case .watched: watched?.items ?? []
        }
    }

    var visible: [MovieCollection] {
        switch scope {
        case .mine: mine
        case .savedCollections: saved
        }
    }

    /// Удаляет свою подборку (подтверждение спрашивает экран).
    func delete(_ c: MovieCollection) {
        guard let me = session.currentUser else { return }
        do { try repository.delete(c, as: me) } catch { errorMessage = userMessage(for: error) }
    }

    func saveCount(of c: MovieCollection) -> Int {
        _ = social.revision
        return social.saveCount(of: c)
    }

    func isSaved(_ c: MovieCollection) -> Bool {
        _ = social.revision
        guard let me = session.currentUser else { return false }
        return social.isSaved(c, by: me)
    }

    func toggleSave(_ c: MovieCollection) {
        guard let me = session.currentUser else { return }
        do { try social.setSaved(!social.isSaved(c, by: me), c, as: me) } catch { errorMessage = userMessage(for: error) }
    }

    var errorMessage: String?
    var currentUserID: UUID? { session.currentUser?.id }
}
