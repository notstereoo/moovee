import Foundation
import Supabase

/// Посты в Supabase (`posts`, `post_likes`): общая лента всех людей. Источник правды — сервер.
/// Подборки и отзывы пока лежат на устройстве, поэтому пост хранит их снимок (`payload`).
@MainActor @Observable
final class CloudPostRepository: PostRepository {
    private(set) var revision = 0
    @ObservationIgnored private let client: SupabaseClient
    /// Локальная копия нужна только для переходов (профиль автора, своя подборка), если они есть на устройстве.
    @ObservationIgnored private let local: LocalPostRepository?

    init(client: SupabaseClient, local: LocalPostRepository? = nil) {
        self.client = client
        self.local = local
    }

    // MARK: Чтение

    private struct Payload: Codable {
        var collection: CollectionSnapshot?
        var review: ReviewSnapshot?
    }

    private struct Row: Decodable {
        struct Author: Decodable {
            let username: String
            let displayName: String
            enum CodingKeys: String, CodingKey { case username, displayName = "display_name" }
        }
        let id: UUID
        let authorID: UUID
        let kind: String
        let caption: String
        let payload: Payload
        let createdAt: Date
        let profiles: Author?
        enum CodingKeys: String, CodingKey {
            case id, kind, caption, payload, profiles
            case authorID = "author_id", createdAt = "created_at"
        }
    }

    private struct LikeRow: Decodable {
        let userID: UUID
        let postID: UUID
        enum CodingKeys: String, CodingKey { case userID = "user_id", postID = "post_id" }
    }

    func feed(_ mode: FeedMode, following: Set<UUID>, for user: UserAccount) async throws -> [FeedPost] {
        do {
            let base = client.from("posts").select("*, profiles(username, display_name)")
            let rows: [Row]
            switch mode {
            case .following:
                let ids = Array(following.union([user.id]))
                rows = try await base.in("author_id", values: ids)
                    .order("created_at", ascending: false).limit(PostRules.feedLimit).execute().value
            case .discover:
                let all: [Row] = try await base.neq("author_id", value: user.id)
                    .order("created_at", ascending: false).limit(PostRules.feedLimit * 3).execute().value
                rows = Array(all.filter { !following.contains($0.authorID) }.prefix(PostRules.feedLimit))
            }
            guard !rows.isEmpty else { return [] }
            let likes: [LikeRow] = try await client.from("post_likes").select("user_id, post_id")
                .in("post_id", values: rows.map(\.id)).execute().value
            let counts = Dictionary(grouping: likes, by: \.postID).mapValues(\.count)
            let mine = Set(likes.filter { $0.userID == user.id }.map(\.postID))
            return rows.compactMap { r in
                guard let kind = PostKind(rawValue: r.kind),
                    r.payload.collection != nil || r.payload.review != nil
                else { return nil }
                let name = r.profiles?.displayName ?? ""
                let username = r.profiles?.username ?? "user"
                return FeedPost(
                    id: r.id, authorID: r.authorID, authorUsername: username, authorName: name.isEmpty ? username : name,
                    kind: kind, caption: r.caption, createdAt: r.createdAt, collection: r.payload.collection,
                    review: r.payload.review, likeCount: counts[r.id] ?? 0, isLiked: mine.contains(r.id))
            }
        } catch { throw Self.map(error) }
    }

    func author(id: UUID) -> UserAccount? { local?.author(id: id) }
    func collection(id: UUID) -> MovieCollection? { local?.collection(id: id) }

    // MARK: Изменения

    private struct NewPost: Encodable {
        let authorID: UUID
        let kind: String
        let refID: UUID
        let caption: String
        let payload: Payload
        let createdAt: Date
        enum CodingKeys: String, CodingKey {
            case kind, caption, payload
            case authorID = "author_id", refID = "ref_id", createdAt = "created_at"
        }
    }

    func publish(collection: MovieCollection, caption: String, as user: UserAccount) async throws {
        guard collection.owner?.id == user.id, !collection.isSystem else { throw CollectionError.notOwner }
        guard collection.isPublic else { throw PostError.notPublic }
        try await upsert(
            NewPost(
                authorID: user.id, kind: PostKind.collection.rawValue, refID: collection.id, caption: try Self.clean(caption),
                payload: Payload(collection: CollectionSnapshot(collection)), createdAt: .now))
    }

    func publish(review: Review, caption: String, as user: UserAccount) async throws {
        guard review.author?.id == user.id else { throw CollectionError.notOwner }
        try await upsert(
            NewPost(
                authorID: user.id, kind: PostKind.review.rawValue, refID: review.id, caption: try Self.clean(caption),
                payload: Payload(review: ReviewSnapshot(review)), createdAt: .now))
    }

    func setLiked(_ liked: Bool, post: FeedPost, as user: UserAccount) async throws {
        struct Like: Encodable {
            let userID: UUID
            let postID: UUID
            enum CodingKeys: String, CodingKey { case userID = "user_id", postID = "post_id" }
        }
        do {
            if liked {
                try await client.from("post_likes").upsert(Like(userID: user.id, postID: post.id), ignoreDuplicates: true).execute()
            } else {
                try await client.from("post_likes").delete().eq("user_id", value: user.id).eq("post_id", value: post.id).execute()
            }
            revision += 1
        } catch { throw Self.map(error) }
    }

    func delete(post: FeedPost, as user: UserAccount) async throws {
        do {
            try await client.from("posts").delete().eq("id", value: post.id).eq("author_id", value: user.id).execute()
            revision += 1
        } catch { throw Self.map(error) }
    }

    private func upsert(_ row: NewPost) async throws {
        do {
            try await client.from("posts").upsert(row, onConflict: "author_id,kind,ref_id").execute()
            revision += 1
        } catch { throw Self.map(error) }
    }

    private static func clean(_ caption: String) throws -> String {
        let text = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= PostRules.maxCaptionLength else { throw PostError.tooLong }
        return text
    }

    private static func map(_ error: Error) -> Error {
        if error is URLError { return PostError.offline }
        return error
    }
}
