import Foundation

/// Что пользователь хочет опубликовать из ленты.
enum ComposerKind: String, Identifiable, Sendable {
    case collection, post, review
    var id: String { rawValue }
}

/// Публикация из ленты: подборка, пост про фильм или оценка (с отзывом или без).
@MainActor @Observable
final class PostComposerViewModel {
    let kind: ComposerKind
    var errorMessage: String?
    private(set) var isBusy = false
    private let collections: any CollectionRepository
    private let reviews: any ReviewRepository
    private let posts: any PostRepository
    private let session: AppSession

    init(
        kind: ComposerKind, collections: any CollectionRepository, reviews: any ReviewRepository,
        posts: any PostRepository, session: AppSession
    ) {
        self.kind = kind
        self.collections = collections
        self.reviews = reviews
        self.posts = posts
        self.session = session
    }

    var watchLater: MovieCollection? {
        _ = collections.revision
        return session.currentUser.flatMap { collections.existingWatchLater(of: $0) }
    }

    var watched: MovieCollection? {
        _ = collections.revision
        return session.currentUser.flatMap { collections.existingWatched(of: $0) }
    }

    /// Свои подборки без системных (они показываются отдельно сверху).
    var mine: [MovieCollection] {
        _ = collections.revision
        guard let me = session.currentUser else { return [] }
        return collections.collections(ownedBy: me).filter { !$0.isSystem }
    }

    /// Прошлая оценка этого фильма: открывается в окне, чтобы её можно было поправить.
    func existingReview(movieID: Int) -> Review? {
        session.currentUser.flatMap { reviews.review(by: $0, movieID: movieID) }
    }

    func publish(collection: MovieCollection, caption: String) async -> Bool {
        await run { me in
            if !collection.isPublic && !collection.isSystem {
                try self.collections.update(
                    collection, title: collection.title, details: collection.details, isPublic: true, as: me)
            }
            try await self.posts.publish(collection: collection, caption: caption, as: me)
            ToastCenter.shared.show(String(localized: "Collection published"))
        }
    }

    func publish(topic movie: Movie, text: String) async -> Bool {
        await run { me in
            try await self.posts.publish(topic: movie, text: text, as: me)
            ToastCenter.shared.show(String(localized: "Post published"))
        }
    }

    func publish(review movie: Movie, rating: Int, text: String) async -> Bool {
        guard ReviewRules.ratingRange.contains(rating), text.count <= ReviewRules.maxTextLength else { return false }
        return await run { me in
            let review = try self.reviews.save(movie: movie, rating: rating, text: text, as: me)
            try await self.posts.publish(review: review, caption: "", as: me)
            ToastCenter.shared.show(String(localized: "Review published"))
        }
    }

    private func run(_ work: (UserAccount) async throws -> Void) async -> Bool {
        guard let me = session.currentUser, !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            try await work(me)
            return true
        } catch {
            errorMessage = userMessage(for: error)
            return false
        }
    }
}
