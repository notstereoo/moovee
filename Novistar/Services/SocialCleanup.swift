import Foundation
import SwiftData

/// Связи (подписки, сохранения) хранятся по идентификаторам, поэтому при удалении
/// пользователя или подборки их нужно убирать вручную.
@MainActor
enum SocialCleanup {
    /// Всё, что связано с пользователем: его подписки и подписчики, его сохранения,
    /// а также сохранения его подборок другими.
    static func removeData(of user: UserAccount, in context: ModelContext) {
        let id = user.id
        let collectionIDs = user.collections.map(\.id)
        try? context.delete(model: Follow.self, where: #Predicate { $0.followerID == id || $0.followeeID == id })
        try? context.delete(model: PersonPreference.self, where: #Predicate { $0.userID == id })
        try? context.delete(model: PostLike.self, where: #Predicate { $0.userID == id })
        let postIDs = ((try? context.fetch(FetchDescriptor<PostRecord>(predicate: #Predicate { $0.authorID == id }))) ?? [])
            .map(\.id)
        try? context.delete(
            model: PostCommentRecord.self, where: #Predicate { $0.authorID == id || postIDs.contains($0.postID) })
        try? context.delete(model: PostReport.self, where: #Predicate { $0.reporterID == id })
        try? context.delete(model: PostRecord.self, where: #Predicate { $0.authorID == id })
        try? context.delete(
            model: SavedCollection.self,
            where: #Predicate { $0.userID == id || collectionIDs.contains($0.collectionID) })
    }

    static func removeData(ofCollection collectionID: UUID, in context: ModelContext) {
        try? context.delete(model: SavedCollection.self, where: #Predicate { $0.collectionID == collectionID })
    }
}
