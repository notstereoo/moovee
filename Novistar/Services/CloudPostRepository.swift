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

    @ObservationIgnored private let directory: RemoteDirectory?

    init(client: SupabaseClient, local: LocalPostRepository? = nil, directory: RemoteDirectory? = nil) {
        self.client = client
        self.local = local
        self.directory = directory
    }

    // MARK: Чтение

    private struct Payload: Codable {
        var collection: CollectionSnapshot?
        var review: ReviewSnapshot?
        var movie: MovieSnapshot?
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
        let posts = try await serverFeed(mode, following: following, for: user)
        // Профили и подборки авторов копируются на устройство: из поста можно перейти к ним.
        for id in Set(posts.map(\.authorID)) where id != user.id {
            _ = try? await directory?.sync(userID: id)
        }
        return posts
    }

    private func serverFeed(_ mode: FeedMode, following: Set<UUID>, for user: UserAccount) async throws -> [FeedPost] {
        do {
            let base = client.from("posts").select("*, profiles!posts_author_id_fkey(username, display_name)")
            let rows: [Row]
            switch mode {
            case .following:
                let ids = following.union([user.id])
                rows = try await base.in("author_id", values: Array(ids))
                    .order("created_at", ascending: false).limit(PostRules.feedLimit).execute().value
            case .discover:
                let all: [Row] = try await base.neq("author_id", value: user.id)
                    .order("created_at", ascending: false).limit(PostRules.feedLimit * 3).execute().value
                rows = Array(all.filter { !following.contains($0.authorID) }.prefix(PostRules.feedLimit))
            }
            return try await decorate(rows, for: user)
        } catch { throw Self.map(error) }
    }

    func posts(by authorID: UUID, for viewer: UserAccount) async throws -> [FeedPost] {
        do {
            let rows: [Row] = try await client.from("posts").select("*, profiles!posts_author_id_fkey(username, display_name)")
                .eq("author_id", value: authorID).order("created_at", ascending: false).limit(PostRules.feedLimit)
                .execute().value
            return try await decorate(rows, for: viewer)
        } catch { throw Self.map(error) }
    }

    /// Добавляет к строкам лайки и число комментариев.
    private func decorate(_ rows: [Row], for user: UserAccount) async throws -> [FeedPost] {
            guard !rows.isEmpty else { return [] }
            let likes: [LikeRow] = try await client.from("post_likes").select("user_id, post_id")
                .in("post_id", values: rows.map(\.id)).execute().value
            let counts = Dictionary(grouping: likes, by: \.postID).mapValues(\.count)
            let mine = Set(likes.filter { $0.userID == user.id }.map(\.postID))
            // Пока на сервере нет таблицы комментариев (миграция 0008), лента всё равно должна открываться.
            let commented: [CommentRef] = (try? await client.from("post_comments").select("post_id")
                .in("post_id", values: rows.map(\.id)).execute().value) ?? []
            let commentCounts = Dictionary(grouping: commented, by: \.postID).mapValues(\.count)
            return rows.compactMap { r in
                guard let kind = PostKind(rawValue: r.kind),
                    r.payload.collection != nil || r.payload.review != nil || r.payload.movie != nil
                else { return nil }
                let name = r.profiles?.displayName ?? ""
                let username = r.profiles?.username ?? "user"
                return FeedPost(
                    id: r.id, authorID: r.authorID, authorUsername: username, authorName: name.isEmpty ? username : name,
                    kind: kind, caption: r.caption, createdAt: r.createdAt, collection: r.payload.collection,
                    review: r.payload.review, topic: r.payload.movie, likeCount: counts[r.id] ?? 0, isLiked: mine.contains(r.id),
                    commentCount: commentCounts[r.id] ?? 0)
            }
    }

    // MARK: Комментарии и жалобы

    private struct CommentRef: Decodable {
        let postID: UUID
        enum CodingKeys: String, CodingKey { case postID = "post_id" }
    }

    private struct CommentRow: Decodable {
        let id: UUID
        let authorID: UUID
        let body: String
        let createdAt: Date
        let profiles: Row.Author?
        enum CodingKeys: String, CodingKey {
            case id, body, profiles
            case authorID = "author_id", createdAt = "created_at"
        }
    }

    func comments(for post: FeedPost, as user: UserAccount) async throws -> [PostComment] {
        do {
            let rows: [CommentRow] = try await client.from("post_comments")
                .select("*, profiles!post_comments_author_id_fkey(username, display_name)")
                .eq("post_id", value: post.id).order("created_at", ascending: true).limit(500).execute().value
            return rows.map { r in
                let username = r.profiles?.username ?? "user"
                let name = r.profiles?.displayName ?? ""
                return PostComment(
                    id: r.id, postID: post.id, authorID: r.authorID, authorUsername: username,
                    authorName: name.isEmpty ? username : name, text: r.body, createdAt: r.createdAt)
            }
        } catch { throw Self.mapSocial(error) }
    }

    func addComment(_ text: String, to post: FeedPost, as user: UserAccount) async throws {
        struct NewComment: Encodable {
            let postID: UUID
            let authorID: UUID
            let body: String
            enum CodingKeys: String, CodingKey { case body, postID = "post_id", authorID = "author_id" }
        }
        let body = try PostRules.cleanComment(text)
        do {
            try await client.from("post_comments").insert(NewComment(postID: post.id, authorID: user.id, body: body)).execute()
            revision += 1
        } catch { throw Self.mapSocial(error) }
    }

    func delete(comment: PostComment, on post: FeedPost, as user: UserAccount) async throws {
        do {
            // Права (свой комментарий или свой пост) проверяет сервер.
            try await client.from("post_comments").delete().eq("id", value: comment.id).execute()
            revision += 1
        } catch { throw Self.mapSocial(error) }
    }

    func report(post: FeedPost, reason: ReportReason, as user: UserAccount) async throws {
        struct Report: Encodable {
            let reporterID: UUID
            let targetType = "post"
            let targetID: UUID
            let reason: String
            enum CodingKeys: String, CodingKey {
                case reason, reporterID = "reporter_id", targetType = "target_type", targetID = "target_id"
            }
        }
        do {
            try await client.from("reports")
                .insert(Report(reporterID: user.id, targetID: post.id, reason: reason.rawValue), returning: .minimal)
                .execute()
        } catch { throw Self.mapSocial(error) }
    }

    private static func mapSocial(_ error: Error) -> Error {
        error is URLError ? PostError.offline : PostError.unavailable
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
        guard collection.owner?.id == user.id else { throw CollectionError.notOwner }
        guard collection.isPublic || collection.isSystem else { throw PostError.notPublic }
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

    func publish(topic movie: Movie, text: String, as user: UserAccount) async throws {
        try await upsert(
            NewPost(
                authorID: user.id, kind: PostKind.topic.rawValue, refID: UUID(), caption: try PostRules.cleanTopicText(text),
                payload: Payload(movie: MovieSnapshot(movie)), createdAt: .now))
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
