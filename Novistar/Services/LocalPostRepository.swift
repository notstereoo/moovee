import Foundation
import SwiftData

/// Посты в локальной базе: демо-режим и работа без ключей Supabase.
@MainActor @Observable
final class LocalPostRepository: PostRepository {
    private(set) var revision = 0
    @ObservationIgnored private let context: ModelContext

    init(context: ModelContext) { self.context = context }

    // MARK: Чтение

    func feed(_ mode: FeedMode, following: Set<UUID>, for user: UserAccount) async throws -> [FeedPost] {
        read(for: user) { authorID in
            let isMine = authorID == user.id
            switch mode {
            case .following: return isMine || following.contains(authorID)
            case .discover: return !isMine && !following.contains(authorID)
            }
        }
    }

    func posts(by authorID: UUID, for viewer: UserAccount) async throws -> [FeedPost] {
        read(for: viewer) { $0 == authorID }
    }

    private func read(for user: UserAccount, include: (UUID) -> Bool) -> [FeedPost] {
        var descriptor = FetchDescriptor<PostRecord>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 400
        let records = (try? context.fetch(descriptor)) ?? []
        let likes = (try? context.fetch(FetchDescriptor<PostLike>())) ?? []
        let likeCounts = Dictionary(grouping: likes, by: \.postID).mapValues(\.count)
        let mine = Set(likes.filter { $0.userID == user.id }.map(\.postID))
        let comments = (try? context.fetch(FetchDescriptor<PostCommentRecord>())) ?? []
        let commentCounts = Dictionary(grouping: comments, by: \.postID).mapValues(\.count)
        var result: [FeedPost] = []
        for r in records {
            guard include(r.authorID) else { continue }
            guard let author = author(id: r.authorID), author.isContentVisible(to: user) else { continue }
            guard var post = makePost(r, author: author, likes: likeCounts[r.id] ?? 0, liked: mine.contains(r.id)) else { continue }
            post.commentCount = commentCounts[r.id] ?? 0
            result.append(post)
            if result.count >= PostRules.feedLimit { break }
        }
        return result
    }

    func author(id: UUID) -> UserAccount? {
        (try? context.fetch(FetchDescriptor<UserAccount>(predicate: #Predicate { $0.id == id })))?.first
    }

    func collection(id: UUID) -> MovieCollection? {
        (try? context.fetch(FetchDescriptor<MovieCollection>(predicate: #Predicate { $0.id == id })))?.first
    }

    private func makePost(_ r: PostRecord, author: UserAccount, likes: Int, liked: Bool) -> FeedPost? {
        guard let kind = PostKind(rawValue: r.kind) else { return nil }
        let decoder = JSONDecoder()
        var post = FeedPost(
            id: r.id, authorID: r.authorID, authorUsername: author.username, authorName: author.shownName, kind: kind,
            caption: r.caption, createdAt: r.createdAt, collection: nil, review: nil, likeCount: likes, isLiked: liked)
        switch kind {
        case .collection:
            post.collection = try? decoder.decode(CollectionSnapshot.self, from: r.payload)
            // На этом устройстве подборка есть целиком: берём свежие постеры (в снимке они могли быть ещё пустыми).
            if let id = post.collection?.collectionID, let live = collection(id: id) {
                let paths = CollectionSnapshot(live).posterPaths
                if !paths.isEmpty { post.collection?.posterPaths = paths }
            }
        case .topic:
            post.topic = try? decoder.decode(MovieSnapshot.self, from: r.payload)
        case .review:
            post.review = try? decoder.decode(ReviewSnapshot.self, from: r.payload)
            if post.review?.posterPath == nil, let id = post.review?.reviewID {
                let found = (try? context.fetch(FetchDescriptor<Review>(predicate: #Predicate { $0.id == id })))?.first
                post.review?.posterPath = found?.posterPath
            }
        }
        return post.collection == nil && post.review == nil && post.topic == nil ? nil : post
    }

    // MARK: Изменения

    func publish(collection: MovieCollection, caption: String, as user: UserAccount) async throws {
        guard collection.owner?.id == user.id else { throw CollectionError.notOwner }
        guard collection.isPublic || collection.isSystem else { throw PostError.notPublic }
        let text = try Self.clean(caption)
        let data = try JSONEncoder().encode(CollectionSnapshot(collection))
        try upsert(authorID: user.id, kind: .collection, refID: collection.id, caption: text, payload: data)
    }

    func publish(review: Review, caption: String, as user: UserAccount) async throws {
        guard review.author?.id == user.id else { throw CollectionError.notOwner }
        let text = try Self.clean(caption)
        let data = try JSONEncoder().encode(ReviewSnapshot(review))
        try upsert(authorID: user.id, kind: .review, refID: review.id, caption: text, payload: data)
    }

    func publish(topic movie: Movie, text: String, as user: UserAccount) async throws {
        let clean = try PostRules.cleanTopicText(text)
        let data = try JSONEncoder().encode(MovieSnapshot(movie))
        context.insert(PostRecord(authorID: user.id, kind: .topic, caption: clean, payload: data, refID: UUID()))
        try save()
    }

    func setLiked(_ liked: Bool, post: FeedPost, as user: UserAccount) async throws {
        let uid = user.id, pid = post.id
        let existing = (try? context.fetch(FetchDescriptor<PostLike>(predicate: #Predicate { $0.userID == uid && $0.postID == pid }))) ?? []
        if liked, existing.isEmpty { context.insert(PostLike(userID: uid, postID: pid)) }
        if !liked { existing.forEach(context.delete) }
        try save()
    }

    func delete(post: FeedPost, as user: UserAccount) async throws {
        let pid = post.id, uid = user.id
        let found = (try? context.fetch(FetchDescriptor<PostRecord>(predicate: #Predicate { $0.id == pid && $0.authorID == uid }))) ?? []
        found.forEach(context.delete)
        if !found.isEmpty {
            try? context.delete(model: PostLike.self, where: #Predicate { $0.postID == pid })
            try? context.delete(model: PostCommentRecord.self, where: #Predicate { $0.postID == pid })
        }
        try save()
    }

    // MARK: Комментарии и жалобы

    func comments(for post: FeedPost, as user: UserAccount) async throws -> [PostComment] {
        let pid = post.id
        let records = (try? context.fetch(FetchDescriptor<PostCommentRecord>(
            predicate: #Predicate { $0.postID == pid }, sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        return records.compactMap { r in
            guard let author = author(id: r.authorID) else { return nil }
            return PostComment(
                id: r.id, postID: pid, authorID: r.authorID, authorUsername: author.username, authorName: author.shownName,
                text: r.text, createdAt: r.createdAt)
        }
    }

    func addComment(_ text: String, to post: FeedPost, as user: UserAccount) async throws {
        context.insert(PostCommentRecord(postID: post.id, authorID: user.id, text: try PostRules.cleanComment(text)))
        try save()
    }

    func delete(comment: PostComment, on post: FeedPost, as user: UserAccount) async throws {
        guard comment.authorID == user.id || post.authorID == user.id else { throw CollectionError.notOwner }
        let cid = comment.id
        try? context.delete(model: PostCommentRecord.self, where: #Predicate { $0.id == cid })
        try save()
    }

    func report(post: FeedPost, reason: ReportReason, as user: UserAccount) async throws {
        context.insert(PostReport(reporterID: user.id, postID: post.id, reason: reason))
        try save()
    }

    /// Первый вход: подписываем на демо-пользователя, чтобы в «Following» сразу был тестовый пост друга.
    func preload(for user: UserAccount) async {
        let key = "posts.demoFollow.\(user.id.uuidString)"
        guard !user.isDemo, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        let me = user.id
        guard (try? context.fetchCount(FetchDescriptor<Follow>(predicate: #Predicate { $0.followerID == me }))) == 0,
            let friend = (try? context.fetch(
                FetchDescriptor<UserAccount>(predicate: #Predicate { $0.username == "anna_films" })))?.first
        else { return }
        context.insert(Follow(followerID: me, followeeID: friend.id))
        try? context.save()
        revision += 1
    }

    // MARK: Внутреннее

    private static func clean(_ caption: String) throws -> String {
        let text = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= PostRules.maxCaptionLength else { throw PostError.tooLong }
        return text
    }

    private func upsert(authorID: UUID, kind: PostKind, refID: UUID, caption: String, payload: Data) throws {
        let k = kind.rawValue
        let found = (try? context.fetch(FetchDescriptor<PostRecord>(
            predicate: #Predicate { $0.authorID == authorID && $0.kind == k && $0.refID == refID }))) ?? []
        if let old = found.first {
            old.caption = caption
            old.payload = payload
            old.createdAt = .now
        } else {
            context.insert(PostRecord(authorID: authorID, kind: kind, caption: caption, payload: payload, refID: refID))
        }
        try save()
    }

    private func save() throws {
        do {
            try context.save()
            revision += 1
        } catch {
            context.rollback()
            throw SocialError.saveFailed
        }
    }

    /// Демо-посты друзей (для первого запуска и тестов).
    static func seedDemoPosts(_ context: ModelContext) {
        guard ((try? context.fetchCount(FetchDescriptor<PostRecord>())) ?? 0) == 0 else { return }
        let users = (try? context.fetch(FetchDescriptor<UserAccount>(predicate: #Predicate { $0.isDemo == true }))) ?? []
        let encoder = JSONEncoder()
        func add(_ user: UserAccount, _ kind: PostKind, ref: UUID, caption: String, hoursAgo: Double, payload: some Encodable) {
            guard let data = try? encoder.encode(payload) else { return }
            let r = PostRecord(authorID: user.id, kind: kind, caption: caption, payload: data, refID: ref)
            r.createdAt = Date().addingTimeInterval(-hoursAgo * 3600)
            context.insert(r)
        }
        if let anna = users.first(where: { $0.username == "anna_films" }) {
            if let c = anna.collections.first(where: { $0.isPublic && !$0.isSystem }) {
                add(anna, .collection, ref: c.id, caption: "Rainy-night playlist in film form. Start with Drive.", hoursAgo: 2,
                    payload: CollectionSnapshot(c))
            }
            if let r = anna.reviews.first(where: { $0.movieID == 496243 }) {
                add(anna, .review, ref: r.id, caption: "", hoursAgo: 30, payload: ReviewSnapshot(r))
            }
        }
        if let max = users.first(where: { $0.username == "max_cinema" }) {
            if let c = max.collections.first(where: { $0.isPublic && !$0.isSystem }) {
                add(max, .collection, ref: c.id, caption: "Films worth arguing about. Tell me what I missed.", hoursAgo: 6,
                    payload: CollectionSnapshot(c))
            }
            if let r = max.reviews.first(where: { $0.movieID == 329865 }) {
                add(max, .review, ref: r.id, caption: "", hoursAgo: 52, payload: ReviewSnapshot(r))
            }
        }
        try? context.save()
    }
}
