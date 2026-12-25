import Foundation
import Supabase

/// Строка списка уведомлений (функция `my_notifications`).
struct InboxNotification: Decodable, Identifiable, Sendable {
    let id: UUID
    let type: String
    let createdAt: Date
    var readAt: Date?
    var resolution: String?
    let actorID: UUID
    let username: String
    let displayName: String
    let avatarPath: String?
    let collectionID: UUID?
    let collectionTitle: String?
    let roomID: UUID?
    /// Приглашение ещё ждёт ответа.
    var pending: Bool

    enum CodingKeys: String, CodingKey {
        case id, type, resolution, username, pending
        case createdAt = "created_at", readAt = "read_at", actorID = "actor_id", displayName = "display_name"
        case avatarPath = "avatar_path", collectionID = "collection_id", collectionTitle = "collection_title"
        case roomID = "room_id"
    }

    var actorName: String { displayName.isEmpty ? username : displayName }
}

/// Друг на экране приглашения в соавторы.
struct CollabCandidate: Decodable, Identifiable, Sendable {
    enum State: String, Decodable { case friend, invited, member }

    let id: UUID
    let username: String
    let displayName: String
    let avatarPath: String?
    var state: State

    enum CodingKeys: String, CodingKey {
        case id = "user_id", username, state, displayName = "display_name", avatarPath = "avatar_path"
    }

    var name: String { displayName.isEmpty ? username : displayName }
}

/// Соавторы, уведомления и синхронизация сохранённых подборок. Есть только в облачном режиме.
@MainActor @Observable
final class CollaborationCenter {
    private(set) var notifications: [InboxNotification] = []
    private(set) var candidates: [CollabCandidate] = []
    private(set) var isLoadingCandidates = false
    var unreadCount: Int { notifications.count { $0.readAt == nil } }

    @ObservationIgnored private let client: SupabaseClient
    @ObservationIgnored private let collections: any CollectionRepository

    init(client: SupabaseClient, collections: any CollectionRepository) {
        self.client = client
        self.collections = collections
    }

    func avatarURL(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return try? client.storage.from("avatars").getPublicURL(path: path)
    }

    func reset() {
        notifications = []
        candidates = []
    }

    // MARK: Уведомления

    /// Пока миграция 0016 не выполнена или нет сети, остаётся прежний список.
    func refresh() async {
        guard let rows: [InboxNotification] = try? await client.rpc("my_notifications").execute().value else { return }
        notifications = rows
    }

    func watch(isActive: @MainActor () -> Bool) async {
        while !Task.isCancelled {
            if isActive() { await refresh() }
            try? await Task.sleep(for: .seconds(30))
        }
    }

    func markAllRead() async {
        guard unreadCount > 0 else { return }
        let now = Date()
        for i in notifications.indices where notifications[i].readAt == nil { notifications[i].readAt = now }
        _ = try? await client.from("notifications").update(["read_at": ISO8601DateFormatter().string(from: now)])
            .is("read_at", value: nil).execute()
    }

    func respond(to note: InboxNotification, accept: Bool, me: UserAccount) async {
        guard let id = note.collectionID else { return }
        await attempt {
            let _: Bool = try await client.rpc(
                "respond_collab_invite", params: InviteAnswer(collection: id, accept: accept)
            ).execute().value
            if accept { await collections.reload(for: me) }
        }
        await refresh()
    }

    // MARK: Соавторы

    /// Подборка должна уже быть на сервере, поэтому сначала отправляем свои изменения.
    func loadCandidates(of collectionID: UUID, me: UserAccount) async {
        candidates = []
        isLoadingCandidates = true
        defer { isLoadingCandidates = false }
        await collections.reload(for: me)
        await attempt {
            candidates = try await client.rpc("collab_candidates", params: ["p_collection": collectionID])
                .execute().value
        }
    }

    func invite(_ candidate: CollabCandidate, to collectionID: UUID) async {
        await change(candidate, to: .invited) {
            try await client.rpc("invite_collaborator", params: ["p_collection": collectionID, "p_user": candidate.id])
                .execute()
        }
    }

    func cancelInvite(_ candidate: CollabCandidate, of collectionID: UUID) async {
        await change(candidate, to: .friend) {
            try await client.rpc("cancel_collab_invite", params: ["p_collection": collectionID, "p_user": candidate.id])
                .execute()
        }
    }

    func remove(_ candidate: CollabCandidate, from collectionID: UUID, me: UserAccount) async {
        await change(candidate, to: .friend) {
            try await client.rpc("remove_collaborator", params: ["p_collection": collectionID, "p_user": candidate.id])
                .execute()
            await collections.reload(for: me)
        }
    }

    /// `true`, если получилось выйти из соавторов.
    func leave(_ collectionID: UUID, me: UserAccount) async -> Bool {
        await attempt {
            try await client.rpc("leave_collection", params: ["p_collection": collectionID]).execute()
            await collections.reload(for: me)
        }
    }

    // MARK: Синхронизация сохранённой

    func setSync(_ on: Bool, of collectionID: UUID, me: UserAccount) async {
        await attempt {
            try await client.rpc("set_saved_sync", params: SyncSwitch(collection: collectionID, on: on)).execute()
            await collections.reload(for: me)
        }
    }

    // MARK: Внутреннее

    private struct InviteAnswer: Encodable {
        let collection: UUID
        let accept: Bool
        enum CodingKeys: String, CodingKey { case collection = "p_collection", accept = "p_accept" }
    }

    private struct SyncSwitch: Encodable {
        let collection: UUID
        let on: Bool
        enum CodingKeys: String, CodingKey { case collection = "p_collection", on = "p_on" }
    }

    private func change(_ candidate: CollabCandidate, to state: CollabCandidate.State, _ operation: () async throws -> Void) async {
        guard await attempt(operation), let i = candidates.firstIndex(where: { $0.id == candidate.id }) else { return }
        candidates[i].state = state
    }

    @discardableResult
    private func attempt(_ operation: () async throws -> Void) async -> Bool {
        do {
            try await operation()
            return true
        } catch {
            NSLog("collaboration request failed: %@", String(describing: error))
            ToastCenter.shared.show(String(localized: "Something went wrong. Check your connection and try again."))
            return false
        }
    }
}
