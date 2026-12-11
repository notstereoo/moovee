import Foundation
import Supabase

/// Лайки и комментарии отзывов и подборок в Supabase (`review_likes`, `review_comments`, `collection_likes`,
/// `collection_comments`).
@MainActor @Observable
final class CloudEngagementRepository: EngagementRepository {
    private(set) var revision = 0
    @ObservationIgnored private let client: SupabaseClient
    @ObservationIgnored private var cache: [EngagementTarget: EngagementSummary] = [:]
    @ObservationIgnored private var loading: Set<EngagementTarget> = []

    init(client: SupabaseClient) { self.client = client }

    private struct Names {
        let likes: String
        let comments: String
        let column: String
    }

    private func names(_ t: EngagementTarget) -> Names {
        switch t {
        case .review: Names(likes: "review_likes", comments: "review_comments", column: "review_id")
        case .collection: Names(likes: "collection_likes", comments: "collection_comments", column: "collection_id")
        }
    }

    // MARK: Сводка

    func summary(for target: EngagementTarget, viewer: UserAccount?) -> EngagementSummary {
        if let cached = cache[target] { return cached }
        load(target)
        return EngagementSummary()
    }

    func reload(_ target: EngagementTarget) { load(target) }

    private struct UserRef: Decodable {
        let userID: UUID
        enum CodingKeys: String, CodingKey { case userID = "user_id" }
    }
    private struct IDRef: Decodable { let id: UUID }

    private func load(_ target: EngagementTarget) {
        guard loading.insert(target).inserted else { return }
        let n = names(target), client = client
        let me = client.auth.currentUser?.id
        Task { [self] in
            defer { loading.remove(target) }
            do {
                let likes: [UserRef] = try await client.from(n.likes).select("user_id").eq(n.column, value: target.id)
                    .execute().value
                let comments: [IDRef] = try await client.from(n.comments).select("id").eq(n.column, value: target.id)
                    .execute().value
                cache[target] = EngagementSummary(
                    likes: likes.count, isLiked: likes.contains { $0.userID == me }, comments: comments.count)
                revision += 1
            } catch {
                // Нет сети: счётчики появятся при следующем показе.
            }
        }
    }

    // MARK: Лайки профиля

    private struct Counted: Decodable {}

    /// Лайки под подборками и отзывами автора: два запроса только со счётом, без строк.
    func totalLikes(ofUser id: UUID) async -> Int {
        let client = client
        async let collections = try? client.from("collection_likes")
            .select("collection_id, collections!inner(owner_id)", head: true, count: .exact)
            .eq("collections.owner_id", value: id).execute().count
        async let reviews = try? client.from("review_likes")
            .select("review_id, reviews!inner(author_id)", head: true, count: .exact)
            .eq("reviews.author_id", value: id).execute().count
        let (c, r) = await (collections, reviews)
        return (c ?? 0) + (r ?? 0)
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
        } catch {
            load(target)
            throw Self.map(error)
        }
    }

    // MARK: Комментарии

    private struct CommentRow: Decodable {
        struct Author: Decodable {
            let username: String
            let displayName: String
            enum CodingKeys: String, CodingKey { case username, displayName = "display_name" }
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
                .select("*, profiles!\(n.comments)_author_id_fkey(username, display_name)")
                .eq(n.column, value: target.id).order("created_at", ascending: true).limit(500).execute().value
            return rows.map { r in
                let username = r.profiles?.username ?? "user"
                let name = r.profiles?.displayName ?? ""
                return PostComment(
                    id: r.id, postID: target.id, authorID: r.authorID, authorUsername: username,
                    authorName: name.isEmpty ? username : name, text: r.body, createdAt: r.createdAt)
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
