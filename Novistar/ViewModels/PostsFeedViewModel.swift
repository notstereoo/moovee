import Foundation

/// Социальная лента: «Following» (подписки) и «Discover» (все остальные).
@MainActor @Observable
final class PostsFeedViewModel {
    enum Phase: Equatable { case loading, loaded, failed(String) }

    var mode: FeedMode = .following
    /// Если задан, показываются только посты этого человека (раздел Posts в профиле).
    var authorID: UUID?
    private(set) var posts: [FeedPost] = []
    private(set) var phase: Phase = .loading
    var errorMessage: String?
    private let repository: any PostRepository
    private let social: any SocialRepository
    private let session: AppSession

    init(posts: any PostRepository, social: any SocialRepository, session: AppSession) {
        self.repository = posts
        self.social = social
        self.session = session
    }

    var currentUserID: UUID? { session.currentUser?.id }

    /// Меняется при любом изменении постов или подписок — по нему лента перезагружается.
    var revisionKey: String { "\(mode.rawValue)|\(repository.revision)|\(social.revision)" }

    func load() async {
        guard let me = session.currentUser else { return }
        if posts.isEmpty { phase = .loading }
        let following = Set(social.following(of: me).map(\.id))
        let requested = mode
        do {
            let list: [FeedPost] =
                if let authorID {
                    try await repository.posts(by: authorID, for: me)
                } else {
                    try await repository.feed(requested, following: following, for: me)
                }
            guard requested == mode, !Task.isCancelled else { return }
            posts = list
            phase = .loaded
        } catch is CancellationError {
            return
        } catch {
            guard requested == mode else { return }
            phase = .failed(userMessage(for: error))
        }
    }

    func switchMode(to new: FeedMode) {
        guard new != mode else { return }
        mode = new
        posts = []
        phase = .loading
    }

    func toggleLike(_ post: FeedPost) {
        guard let me = session.currentUser, let index = posts.firstIndex(where: { $0.id == post.id }) else { return }
        let liked = !posts[index].isLiked
        posts[index].isLiked = liked
        posts[index].likeCount += liked ? 1 : -1
        Task {
            do {
                try await repository.setLiked(liked, post: post, as: me)
            } catch {
                errorMessage = userMessage(for: error)
                await load()
            }
        }
    }

    func report(_ post: FeedPost, reason: ReportReason) {
        guard let me = session.currentUser else { return }
        Task {
            do {
                try await repository.report(post: post, reason: reason, as: me)
                ToastCenter.shared.show(String(localized: "Thanks. Your report was sent."))
            } catch {
                errorMessage = userMessage(for: error)
            }
        }
    }

    func delete(_ post: FeedPost) {
        guard let me = session.currentUser else { return }
        posts.removeAll { $0.id == post.id }
        Task {
            do {
                try await repository.delete(post: post, as: me)
            } catch {
                errorMessage = userMessage(for: error)
                await load()
            }
        }
    }
}
