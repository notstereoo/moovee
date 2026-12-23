import Foundation

/// То, под чем можно ставить лайки и писать комментарии: подборка. Владелец нужен для прав.
enum EngagementTarget: Hashable, Sendable {
    case collection(id: UUID, ownerID: UUID)

    var id: UUID {
        switch self {
        case .collection(let id, _): id
        }
    }

    var ownerID: UUID {
        switch self {
        case .collection(_, let owner): owner
        }
    }
}

/// Сводка под подборкой.
struct EngagementSummary: Equatable, Sendable {
    var likes = 0
    var isLiked = false
    var comments = 0
}

/// Лайки и комментарии подборок. Сводка читается мгновенно из кэша,
/// а недостающее подгружается в фоне (после загрузки растёт `revision`).
@MainActor
protocol EngagementRepository: AnyObject {
    var revision: Int { get }

    func summary(for target: EngagementTarget, viewer: UserAccount?) -> EngagementSummary
    func setLiked(_ liked: Bool, _ target: EngagementTarget, as user: UserAccount) async throws
    func comments(for target: EngagementTarget, as user: UserAccount) async throws -> [PostComment]
    func addComment(_ text: String, to target: EngagementTarget, as user: UserAccount) async throws
    /// Удалить может автор комментария или владелец подборки.
    func delete(comment: PostComment, on target: EngagementTarget, as user: UserAccount) async throws
    /// Сводка устарела: перечитать с сервера.
    func reload(_ target: EngagementTarget)
    /// Свежее число лайков подборки, если оно уже известно: карточки в списках не отстают от страницы подборки.
    func knownLikes(_ id: UUID) -> Int?
    /// Сколько лайков набрали подборки пользователя (для профиля).
    func totalLikes(ofUser id: UUID) async -> Int
}

/// Хранение в памяти: для сборки без сервера и тестов.
@MainActor @Observable
final class LocalEngagementRepository: EngagementRepository {
    private(set) var revision = 0
    @ObservationIgnored private var likes: [UUID: Set<UUID>] = [:]
    @ObservationIgnored private var thread: [UUID: [PostComment]] = [:]

    func summary(for target: EngagementTarget, viewer: UserAccount?) -> EngagementSummary {
        let set = likes[target.id] ?? []
        return EngagementSummary(
            likes: set.count, isLiked: viewer.map { set.contains($0.id) } ?? false, comments: thread[target.id]?.count ?? 0)
    }

    func setLiked(_ liked: Bool, _ target: EngagementTarget, as user: UserAccount) async throws {
        if liked { likes[target.id, default: []].insert(user.id) } else { likes[target.id]?.remove(user.id) }
        revision += 1
    }

    func comments(for target: EngagementTarget, as user: UserAccount) async throws -> [PostComment] {
        thread[target.id] ?? []
    }

    func addComment(_ text: String, to target: EngagementTarget, as user: UserAccount) async throws {
        let clean = try PostRules.cleanComment(text)
        thread[target.id, default: []].append(
            PostComment(
                id: UUID(), postID: target.id, authorID: user.id, authorUsername: user.username,
                authorName: user.shownName, text: clean, createdAt: .now, avatarData: user.avatarData))
        revision += 1
    }

    func delete(comment: PostComment, on target: EngagementTarget, as user: UserAccount) async throws {
        thread[target.id]?.removeAll { $0.id == comment.id }
        revision += 1
    }

    func reload(_ target: EngagementTarget) {}

    func knownLikes(_ id: UUID) -> Int? { likes[id]?.count }

    func totalLikes(ofUser id: UUID) async -> Int { 0 }
}
