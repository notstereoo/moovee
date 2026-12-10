import Foundation

/// Вкладка «Подборки»: свои подборки и публичные подборки других.
@MainActor @Observable
final class CollectionsViewModel {
    enum Scope: String, CaseIterable, Identifiable {
        case mine, saved, watchLater, watched
        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .mine: "Mine"
            case .saved: "Saved"
            case .watchLater: "Watch later"
            case .watched: "Watched"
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
        return repository.collections(ownedBy: me)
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
        return social.savedCollections(of: me)
    }

    var watchLater: MovieCollection? {
        _ = repository.revision
        guard let me = session.currentUser else { return nil }
        return repository.existingWatchLater(of: me)
    }

    var watched: MovieCollection? {
        _ = repository.revision
        guard let me = session.currentUser else { return nil }
        return repository.existingWatched(of: me)
    }

    /// Фильмы выбранной системной подборки (новые сверху).
    var scopeMovies: [Movie] {
        let c = scope == .watchLater ? watchLater : watched
        return c?.sortedItems.map(Movie.init(item:)) ?? []
    }

    var visible: [MovieCollection] {
        switch scope {
        case .mine: mine
        case .saved: saved
        case .watchLater, .watched: []
        }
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
