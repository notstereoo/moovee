import Foundation
import Supabase

/// Подписки между людьми уходят на сервер; локальная копия нужна экранам. Сохранённые подборки пока локальные.
@MainActor @Observable
final class CloudSocialRepository: SocialRepository {
    @ObservationIgnored private let client: SupabaseClient
    private let local: LocalSocialRepository
    private let directory: RemoteDirectory

    init(client: SupabaseClient, local: LocalSocialRepository, directory: RemoteDirectory) {
        self.client = client
        self.local = local
        self.directory = directory
    }

    var revision: Int { local.revision + directory.revision }

    func isFollowing(_ follower: UserAccount, _ followee: UserAccount) -> Bool { local.isFollowing(follower, followee) }
    func areFriends(_ a: UserAccount, _ b: UserAccount) -> Bool { local.areFriends(a, b) }
    func followersCount(of user: UserAccount) -> Int { local.followersCount(of: user) }
    func followingCount(of user: UserAccount) -> Int { local.followingCount(of: user) }
    func followers(of user: UserAccount) -> [UserAccount] { local.followers(of: user) }
    func following(of user: UserAccount) -> [UserAccount] { local.following(of: user) }

    private struct Row: Encodable {
        let followerID: UUID
        let followeeID: UUID
        enum CodingKeys: String, CodingKey { case followerID = "follower_id", followeeID = "followee_id" }
    }

    func follow(_ followee: UserAccount, as user: UserAccount) throws {
        try local.follow(followee, as: user)
        let row = Row(followerID: user.id, followeeID: followee.id), client = client
        push(me: user.id) {
            try await client.from("follows").upsert(row, ignoreDuplicates: true).execute()
        }
    }

    func unfollow(_ followee: UserAccount, as user: UserAccount) throws {
        try local.unfollow(followee, as: user)
        let me = user.id, other = followee.id, client = client
        push(me: me) {
            try await client.from("follows").delete().eq("follower_id", value: me).eq("followee_id", value: other).execute()
        }
    }

    private func push(me: UUID, _ operation: @escaping @Sendable () async throws -> Void) {
        Task {
            do { try await operation() } catch {
                ToastCenter.shared.show(String(localized: "Could not save to the cloud. Check your connection."))
                await directory.syncMyFollows(me: me)
            }
        }
    }

    func saveCount(of collection: MovieCollection) -> Int { local.saveCount(of: collection) }
    func totalSaves(ofOwner user: UserAccount) -> Int { local.totalSaves(ofOwner: user) }
    func isSaved(_ collection: MovieCollection, by user: UserAccount) -> Bool { local.isSaved(collection, by: user) }
    func setSaved(_ saved: Bool, _ collection: MovieCollection, as user: UserAccount) throws {
        try local.setSaved(saved, collection, as: user)
    }
    func savedCollections(of user: UserAccount) -> [MovieCollection] { local.savedCollections(of: user) }
}
