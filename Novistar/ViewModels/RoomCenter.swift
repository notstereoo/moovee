import Foundation
import Observation
import Supabase

/// Текущая комната и приглашения. Сервер опрашивается раз в пару секунд, пока приложение на экране:
/// комната маленькая (до 10 человек), а так не нужны ни realtime-подписки, ни права на чтение таблиц.
@MainActor @Observable
final class RoomCenter {
    private(set) var room: RoomState?
    private(set) var invites: [RoomInvite] = []
    private(set) var friends: [RoomFriend] = []
    private(set) var isBusy = false
    /// Растёт, когда нужно показать вкладку Discovery (вошли по ссылке или приглашению).
    private(set) var openTick = 0

    @ObservationIgnored private let client: SupabaseClient
    @ObservationIgnored private var roomID: UUID?
    /// Растёт при смене комнаты: запоздавший ответ про прежнюю комнату отбрасывается.
    @ObservationIgnored private var generation = 0
    /// Уже свайпнутые карточки: ответ сервера, отправленный раньше голоса, не должен вернуть их в колоду.
    @ObservationIgnored private var voted: Set<Int> = []
    @ObservationIgnored private var lastVote: Task<Void, Never>?

    init(client: SupabaseClient) { self.client = client }

    func avatarURL(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return try? client.storage.from("avatars").getPublicURL(path: path)
    }

    // MARK: Опрос

    /// Живёт, пока открыт главный экран; отмена задачи останавливает опрос.
    func watch(isActive: @escaping () -> Bool) async {
        var tick = 0
        while !Task.isCancelled {
            if isActive() {
                await refresh()
                if tick % 3 == 0 { await refreshInvites() }
                tick += 1
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    /// Вышли из аккаунта.
    func reset() {
        setRoom(nil)
        invites = []
        friends = []
    }

    private func setRoom(_ id: UUID?) {
        generation += 1
        roomID = id
        room = nil
        voted = []
        friends = []
    }

    func refresh() async {
        let current = generation
        do {
            if roomID == nil {
                let id: UUID? = try await client.rpc("my_active_room").execute().value
                guard current == generation, let id else { return }
                roomID = id
            }
            guard let roomID else { return }
            let state: RoomState? = try await client.rpc("room_state", params: ["p_room": roomID]).execute().value
            guard current == generation else { return }
            guard var state else {
                let wasShown = room != nil
                setRoom(nil)
                if wasShown { ToastCenter.shared.show(String(localized: "The room was closed.")) }
                return
            }
            state.deck.removeAll { voted.contains($0.id) }
            if room != state { room = state }
        } catch {
            // Нет сети: оставляем то, что на экране, и пробуем снова.
        }
    }

    private func refreshInvites() async {
        guard let rows: [RoomInvite] = try? await client.rpc("my_room_invites").execute().value else { return }
        invites = rows.filter { $0.roomID != roomID }
    }

    func refreshFriends() async {
        guard let roomID else { return }
        guard let rows: [RoomFriend] = try? await client.rpc("room_friends", params: ["p_room": roomID]).execute().value
        else { return }
        friends = rows
    }

    // MARK: Действия

    private func attempt(_ work: () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do { try await work() } catch {
            NSLog("room request failed: %@", String(describing: error))
            ToastCenter.shared.show(String(localized: "Could not reach the room. Check your connection."))
        }
    }

    func create() async {
        await attempt {
            let id: UUID = try await client.rpc("create_room").execute().value
            setRoom(id)
            openTick += 1
            await refresh()
        }
    }

    /// `false` — войти не вышло, причина уже показана.
    @discardableResult
    func join(code: String) async -> Bool {
        var joined = false
        await attempt {
            let result: RoomJoinResult = try await client.rpc("join_room", params: ["p_code": code]).execute().value
            joined = await enter(result)
        }
        return joined
    }

    func accept(_ invite: RoomInvite) async {
        invites.removeAll { $0.id == invite.id }
        await attempt {
            let result: RoomJoinResult = try await client.rpc("accept_room_invite", params: ["p_room": invite.roomID])
                .execute().value
            await enter(result)
        }
    }

    @discardableResult
    private func enter(_ result: RoomJoinResult) async -> Bool {
        guard let id = result.roomID else {
            ToastCenter.shared.show(result.message)
            return false
        }
        if id != roomID { setRoom(id) }
        openTick += 1
        await refresh()
        return true
    }

    func decline(_ invite: RoomInvite) async {
        invites.removeAll { $0.id == invite.id }
        _ = try? await client.rpc("decline_room_invite", params: ["p_room": invite.roomID]).execute()
    }

    func invite(_ friend: RoomFriend) async {
        guard let roomID else { return }
        if let i = friends.firstIndex(where: { $0.id == friend.id }) { friends[i].invited = true }
        await attempt {
            try await client.rpc("invite_to_room", params: ["p_room": roomID, "p_user": friend.id]).execute()
        }
    }

    func leave() async { await exit("leave_room") }
    func close() async { await exit("close_room") }

    private func exit(_ function: String) async {
        guard let roomID else { return }
        await attempt {
            try await client.rpc(function, params: ["p_room": roomID]).execute()
            setRoom(nil)
        }
    }

    func advance() async {
        guard let roomID else { return }
        await attempt {
            try await client.rpc("advance_room", params: ["p_room": roomID]).execute()
            await refresh()
        }
    }

    private struct PicksParams: Encodable {
        let room: UUID
        let movies: [RoomMovie]
        enum CodingKeys: String, CodingKey { case room = "p_room", movies = "p_movies" }
    }

    func submit(picks: [Movie]) async {
        guard let roomID else { return }
        await attempt {
            try await client.rpc(
                "set_room_picks", params: PicksParams(room: roomID, movies: picks.map(RoomMovie.init))
            ).execute()
            await refresh()
        }
    }

    private struct VoteParams: Encodable {
        let room: UUID
        let type: String
        let id: Int
        let liked: Bool
        enum CodingKeys: String, CodingKey { case room = "p_room", type = "p_type", id = "p_id", liked = "p_liked" }
    }

    /// Карточка уходит сразу, голоса отправляются по очереди.
    func vote(_ movie: RoomMovie, liked: Bool) {
        guard let roomID else { return }
        voted.insert(movie.id)
        room?.deck.removeAll { $0.id == movie.id }
        let previous = lastVote, client = client
        let params = VoteParams(room: roomID, type: movie.mediaType, id: movie.tmdbID, liked: liked)
        lastVote = Task { [weak self] in
            await previous?.value
            do {
                try await client.rpc("vote_room", params: params).execute()
            } catch {
                self?.voted.remove(movie.id)
                ToastCenter.shared.show(String(localized: "Your vote wasn’t sent. Swipe again."))
            }
            await self?.refresh()
        }
    }
}
