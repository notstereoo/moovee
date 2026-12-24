import Foundation

@MainActor @Observable
final class FollowListViewModel {
    enum Kind: Hashable {
        case followers, following

        var title: LocalizedStringResource {
            switch self {
            case .followers: "Followers"
            case .following: "Following"
            }
        }
    }

    /// Раздел списка «Following»: пользователи, актёры или режиссёры.
    enum Group: String, CaseIterable, Identifiable {
        case users, actors, directors
        var id: String { rawValue }
    }

    let user: UserAccount
    let kind: Kind
    var group: Group = .users
    var errorMessage: String?
    private let social: any SocialRepository
    private let people: any PeopleRepository
    private let catalog: any MovieCatalog
    private let session: AppSession
    /// Профессия подписанных людей из каталога (`Directing` — режиссёр); подгружается по мере надобности.
    private var departments: [Int: String] = [:]

    init(
        user: UserAccount, kind: Kind, social: any SocialRepository, people: any PeopleRepository,
        catalog: any MovieCatalog, session: AppSession
    ) {
        self.user = user
        self.kind = kind
        self.social = social
        self.people = people
        self.catalog = catalog
        self.session = session
    }

    /// Мой id, если это мой список: тогда он обновляется с сервера, пока открыт.
    var ownID: UUID? { session.currentUser?.id == user.id ? user.id : nil }

    var users: [UserAccount] {
        _ = social.revision
        switch kind {
        case .followers: return social.followers(of: user)
        case .following: return social.following(of: user)
        }
    }

    /// Подписками на людей и пользователей управляет только владелец списка.
    var canManage: Bool { kind == .following && session.currentUser?.id == user.id }

    /// Подписки на людей есть только у себя: чужие в приложении не показываются.
    var showsGroups: Bool { canManage }

    private var followedPeople: [PersonRef] {
        _ = people.revision
        return people.followedPeople(of: user)
    }

    func people(in group: Group) -> [PersonRef] {
        let isDirector: (PersonRef) -> Bool = { self.departments[$0.id] == "Directing" }
        switch group {
        case .users: return []
        case .actors: return followedPeople.filter { !isDirector($0) }
        case .directors: return followedPeople.filter(isDirector)
        }
    }

    /// Узнаёт профессии ещё не определённых людей (каталог кэшируется).
    func loadDepartments() async {
        for person in followedPeople where departments[person.id] == nil {
            if let info = try? await catalog.person(id: person.id) {
                departments[person.id] = info.knownForDepartment ?? ""
            }
        }
    }

    func unfollow(_ other: UserAccount) {
        guard let me = session.currentUser else { return }
        do { try social.unfollow(other, as: me) } catch { errorMessage = userMessage(for: error) }
    }

    func unfollow(_ person: PersonRef) {
        guard let me = session.currentUser else { return }
        do { try people.setFollowing(false, person, as: me) } catch { errorMessage = userMessage(for: error) }
    }
}
