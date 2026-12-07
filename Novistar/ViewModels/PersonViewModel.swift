import Foundation

@MainActor @Observable
final class PersonViewModel {
    enum Phase: Equatable { case loading, loaded, failed(String) }

    let ref: PersonRef
    private(set) var person: Person?
    private(set) var phase: Phase = .loading
    var errorMessage: String?
    private let catalog: any MovieCatalog
    private let people: any PeopleRepository
    private let session: AppSession

    init(ref: PersonRef, catalog: any MovieCatalog, people: any PeopleRepository, session: AppSession) {
        self.ref = ref
        self.catalog = catalog
        self.people = people
        self.session = session
    }

    var canSave: Bool { session.currentUser != nil }

    /// В какой список попадает новое сердечко: по профессии из каталога
    /// (режиссёры — в любимые режиссёры, остальные — в актёры).
    var targetRole: PersonRole { person?.knownForDepartment == "Directing" ? .director : .actor }

    private func inList(_ role: PersonRole) -> Bool {
        _ = people.revision
        guard let me = session.currentUser else { return false }
        return people.isFavorite(personID: ref.id, role: role, of: me)
    }

    /// Человек в любимых — в актёрах или в режиссёрах.
    var isFavorite: Bool { inList(.actor) || inList(.director) }

    var isFollowing: Bool {
        _ = people.revision
        guard let me = session.currentUser else { return false }
        return people.isFollowing(personID: ref.id, of: me)
    }

    /// Режиссёр, ошибочно попавший в актёры (так было раньше), переносится в режиссёры.
    func reconcileFavoriteList() {
        guard let me = session.currentUser, person != nil, targetRole == .director,
            inList(.actor), !inList(.director)
        else { return }
        try? people.setFavorite(false, shownRef, role: .actor, as: me)
        try? people.setFavorite(true, shownRef, role: .director, as: me)
    }

    /// Ссылка с самыми свежими именем и фото, если они уже загружены.
    private var shownRef: PersonRef {
        PersonRef(id: ref.id, name: person?.name ?? ref.name, profilePath: person?.profilePath ?? ref.profilePath)
    }

    func toggleFavorite() {
        guard let me = session.currentUser else { return }
        do {
            if isFavorite {
                for role in [PersonRole.actor, .director] where inList(role) {
                    try people.setFavorite(false, shownRef, role: role, as: me)
                }
            } else {
                try people.setFavorite(true, shownRef, role: targetRole, as: me)
            }
        } catch {
            errorMessage = userMessage(for: error)
        }
    }

    func toggleFollow() {
        guard let me = session.currentUser else { return }
        do { try people.setFollowing(!people.isFollowing(personID: ref.id, of: me), shownRef, as: me) } catch {
            errorMessage = userMessage(for: error)
        }
    }

    func load() async {
        guard person == nil else { return }
        phase = .loading
        do {
            person = try await catalog.person(id: ref.id)
            phase = .loaded
        } catch is CancellationError {
            return
        } catch {
            phase = .failed(userMessage(for: error))
        }
    }
}
