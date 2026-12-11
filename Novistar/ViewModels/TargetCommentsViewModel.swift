import Foundation

/// Комментарии под отзывом или подборкой.
@MainActor @Observable
final class TargetCommentsViewModel {
    enum Phase: Equatable { case loading, loaded, failed(String) }

    let target: EngagementTarget
    private(set) var comments: [PostComment] = []
    private(set) var phase: Phase = .loading
    private(set) var isSending = false
    var draft = ""
    var errorMessage: String?
    private let engagement: any EngagementRepository
    private let session: AppSession

    init(target: EngagementTarget, engagement: any EngagementRepository, session: AppSession) {
        self.target = target
        self.engagement = engagement
        self.session = session
    }

    var canSend: Bool { !isSending && (try? PostRules.cleanComment(draft)) != nil }

    func canDelete(_ comment: PostComment) -> Bool {
        let me = session.currentUser?.id
        return comment.authorID == me || target.ownerID == me
    }

    func load() async {
        guard let me = session.currentUser else { return }
        do {
            comments = try await engagement.comments(for: target, as: me)
            phase = .loaded
        } catch is CancellationError {
        } catch {
            phase = .failed(userMessage(for: error))
        }
    }

    func send() async {
        guard let me = session.currentUser, canSend else { return }
        isSending = true
        defer { isSending = false }
        do {
            try await engagement.addComment(draft, to: target, as: me)
            draft = ""
            await load()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }

    func delete(_ comment: PostComment) async {
        guard let me = session.currentUser else { return }
        do {
            try await engagement.delete(comment: comment, on: target, as: me)
            await load()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
