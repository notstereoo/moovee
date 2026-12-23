import Foundation
import Supabase

/// Лайки и комментарии подборок в Supabase (`collection_likes`, `collection_comments`).
@MainActor @Observable
final class CloudEngagementRepository: EngagementRepository {
    private(set) var revision = 0
    @ObservationIgnored private let client: SupabaseClient
    @ObservationIgnored private var cache: [EngagementTarget: EngagementSummary] = [:]
    @ObservationIgnored private var loading: Set<EngagementTarget> = []
    @ObservationIgnored private var likesByID: [UUID: Int] = [:]
    /// Растёт при каждом лайке: ответ запроса, начатого раньше, отбрасывается.
    @ObservationIgnored private var writes: [EngagementTarget: Int] = [:]
    @ObservationIgnored private var cacheOwner: UUID?

    init(client: SupabaseClient) { self.client = client }

    private struct Names {
        let likes: String
        let comments: String
        let column: String
    }

    private func names(_ t: EngagementTarget) -> Names {
        switch t {
        case .collection: Names(likes: "collection_likes", comments: "collection_comments", column: "collection_id")
        }
    }

    // MARK: Сводка

    func summary(for target: EngagementTarget, viewer: UserAccount?) -> EngagementSummary {
        if let cached = cache[target] { return cached }
        load(target)
        return EngagementSummary()
    }

    func reload(_ target: EngagementTarget) {
        // Другой аккаунт на этом устройстве: чужое «лайкнуто мной» не показываем.
        let me = client.auth.currentUser?.id
        if me != cacheOwner {
            cacheOwner = me
            cache = [:]
            likesByID = [:]
            revision += 1
        }
        load(target)
    }

    func knownLikes(_ id: UUID) -> Int? {
        _ = revision
        return likesByID[id]
    }

    private struct UserRef: Decodable {
        let userID: UUID
        enum CodingKeys: String, CodingKey { case userID = "user_id" }
    }
    private struct IDRef: Decodable { let id: UUID }

    /// Лайки и комментарии читаются независимо: ошибка в одном запросе не обнуляет другой.
    private func load(_ target: EngagementTarget) {
        guard loading.insert(target).inserted else { return }
        let n = names(target), client = client
        let me = client.auth.currentUser?.id
        Task { [self] in
            defer { loading.remove(target) }
            let started = writes[target, default: 0]
            async let likeRows: [UserRef]? = try? client.from(n.likes).select("user_id")
                .eq(n.column, value: target.id).execute().value
            async let commentRows: [IDRef]? = try? client.from(n.comments).select("id")
                .eq(n.column, value: target.id).execute().value
            let (likes, comments) = await (likeRows, commentRows)
            // Пока шёл запрос, пользователь нажал лайк: ответ мог устареть, его перечитает сам `setLiked`.
            guard writes[target, default: 0] == started, client.auth.currentUser?.id == me else { return }
            var current = cache[target] ?? EngagementSummary()
            if let likes {
                current.likes = likes.count
                current.isLiked = likes.contains { $0.userID == me }
                likesByID[target.id] = likes.count
            }
            if let comments { current.comments = comments.count }
            // Нет сети: счётчики появятся при следующем показе.
            guard likes != nil || comments != nil else { return }
            cache[target] = current
            revision += 1
        }
    }

    // MARK: Лайки профиля

    private struct Counted: Decodable {}

    /// Лайки под подборками автора: запрос только со счётом, без строк.
    func totalLikes(ofUser id: UUID) async -> Int {
        let response = try? await client.from("collection_likes")
            .select("collection_id, collections!inner(owner_id)", head: true, count: .exact)
            .eq("collections.owner_id", value: id).execute()
        return response?.count ?? 0
    }

    // MARK: Лайки

    private struct LikeRow: Encodable {
        let userID: UUID
        let targetID: UUID
        let column: String
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: DynamicKey.self)
            try c.encode(userID, forKey: DynamicKey("user_id"))
            try c.encode(targetID, forKey: DynamicKey(column))
        }
    }

    private struct DynamicKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(_ value: String) { stringValue = value }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    func setLiked(_ liked: Bool, _ target: EngagementTarget, as user: UserAccount) async throws {
        var current = cache[target] ?? EngagementSummary()
        guard current.isLiked != liked else { return }
        current.isLiked = liked
        current.likes = max(0, current.likes + (liked ? 1 : -1))
        cache[target] = current
        likesByID[target.id] = current.likes
        writes[target, default: 0] += 1
        revision += 1
        let n = names(target)
        do {
            if liked {
                try await client.from(n.likes).upsert(
                    LikeRow(userID: user.id, targetID: target.id, column: n.column), ignoreDuplicates: true
                ).execute()
            } else {
                try await client.from(n.likes).delete().eq("user_id", value: user.id).eq(n.column, value: target.id).execute()
            }
            // Чужие лайки, поставленные за это время, тоже должны быть видны.
            writes[target, default: 0] += 1
            load(target)
        } catch {
            writes[target, default: 0] += 1
            load(target)
            throw Self.map(error)
        }
    }

    // MARK: Комментарии

    private struct CommentRow: Decodable {
        struct Author: Decodable {
            let username: String
            let displayName: String
            let avatarPath: String?
            enum CodingKeys: String, CodingKey { case username, displayName = "display_name", avatarPath = "avatar_path" }
        }
        let id: UUID
        let authorID: UUID
        let body: String
        let createdAt: Date
        let profiles: Author?
        enum CodingKeys: String, CodingKey {
            case id, body, profiles
            case authorID = "author_id", createdAt = "created_at"
        }
    }

    func comments(for target: EngagementTarget, as user: UserAccount) async throws -> [PostComment] {
        let n = names(target)
        do {
            let rows: [CommentRow] = try await client.from(n.comments)
                .select("*, profiles!\(n.comments)_author_id_fkey(username, display_name, avatar_path)")
                .eq(n.column, value: target.id).order("created_at", ascending: true).limit(500).execute().value
            return rows.map { r in
                let username = r.profiles?.username ?? "user"
                let name = r.profiles?.displayName ?? ""
                return PostComment(
                    id: r.id, postID: target.id, authorID: r.authorID, authorUsername: username,
                    authorName: name.isEmpty ? username : name, text: r.body, createdAt: r.createdAt,
                    avatarURL: r.profiles?.avatarPath.flatMap { try? client.storage.from("avatars").getPublicURL(path: $0) })
            }
        } catch { throw Self.map(error) }
    }

    func addComment(_ text: String, to target: EngagementTarget, as user: UserAccount) async throws {
        let clean = try PostRules.cleanComment(text)
        let n = names(target)
        struct Row: Encodable {
            let author: UUID
            let target: UUID
            let column: String
            let body: String
            func encode(to encoder: Encoder) throws {
                var c = encoder.container(keyedBy: DynamicKey.self)
                try c.encode(author, forKey: DynamicKey("author_id"))
                try c.encode(target, forKey: DynamicKey(column))
                try c.encode(body, forKey: DynamicKey("body"))
            }
        }
        do {
            try await client.from(n.comments).insert(Row(author: user.id, target: target.id, column: n.column, body: clean))
                .execute()
            var current = cache[target] ?? EngagementSummary()
            current.comments += 1
            cache[target] = current
            revision += 1
        } catch { throw Self.map(error) }
    }

    func delete(comment: PostComment, on target: EngagementTarget, as user: UserAccount) async throws {
        let n = names(target)
        do {
            try await client.from(n.comments).delete().eq("id", value: comment.id).execute()
            var current = cache[target] ?? EngagementSummary()
            current.comments = max(0, current.comments - 1)
            cache[target] = current
            revision += 1
        } catch { throw Self.map(error) }
    }

    private static func map(_ error: Error) -> Error {
        error is URLError ? PostError.offline : error
    }
}
