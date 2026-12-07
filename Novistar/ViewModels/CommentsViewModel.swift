import Foundation

/// Комментарии одного поста.
@MainActor @Observable
final class CommentsViewModel {
    enum Phase: Equatable { case loading, loaded, failed(String) }

    let post: FeedPost
    private(set) var comments: [PostComment] = []
    private(set) var phase: Phase = .loading
    private(set) var isSending = false
    var draft = ""
    var errorMessage: String?
    private let repository: any PostRepository
    private let session: AppSession

    init(post: FeedPost, posts: any PostRepository, session: AppSession) {
        self.post = post
        self.repository = posts
        self.session = session
    }

    var canSend: Bool {
        !isSending && (try? PostRules.cleanComment(draft)) != nil
    }

    func canDelete(_ comment: PostComment) -> Bool {
        let me = session.currentUser?.id
        return comment.authorID == me || post.authorID == me
    }

    func load() async {
        guard let me = session.currentUser else { return }
        do {
            comments = try await repository.comments(for: post, as: me)
            phase = .loaded
        } catch is CancellationError {
        } catch {
            phase = .failed(userMessage(for: error))
        }
    }

    /// При ошибке набранный текст остаётся в поле.
    func send() async {
        guard let me = session.currentUser, canSend else { return }
        isSending = true
        defer { isSending = false }
        do {
            try await repository.addComment(draft, to: post, as: me)
            draft = ""
            await load()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }

    func delete(_ comment: PostComment) async {
        guard let me = session.currentUser else { return }
        do {
            try await repository.delete(comment: comment, on: post, as: me)
            await load()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
