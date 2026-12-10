import Foundation
import Supabase

/// Любимые актёры и подписки на людей в Supabase (`favorite_actors`, `person_follows`).
/// Как и `CloudFavoritesRepository`, держит данные в памяти; источник правды — сервер.
@MainActor @Observable
final class CloudPeopleRepository: PeopleRepository {
    private(set) var revision = 0
    @ObservationIgnored private let client: SupabaseClient

    private struct State {
        var actors: [PersonRef] = []  // новые сверху
        var directors: [PersonRef] = []
        var followed: [PersonRef] = []  // новые сверху
        var following: Set<Int> { Set(followed.map(\.id)) }

        func list(_ role: PersonRole) -> [PersonRef] { role == .actor ? actors : directors }
        mutating func set(_ list: [PersonRef], _ role: PersonRole) {
            if role == .actor { actors = list } else { directors = list }
        }
    }
    @ObservationIgnored private var store: [UUID: State] = [:]
    @ObservationIgnored private var loading: Set<UUID> = []

    init(client: SupabaseClient) { self.client = client }

    // MARK: Чтение

    private func state(of user: UserAccount) -> State? {
        if store[user.id] == nil { Task { await load(user.id) } }
        return store[user.id]
    }

    func favoritePeople(of user: UserAccount, role: PersonRole) -> [PersonRef] {
        return state(of: user)?.list(role) ?? []
    }

    func isFavorite(personID: Int, role: PersonRole, of user: UserAccount) -> Bool {
        state(of: user)?.list(role).contains { $0.id == personID } ?? false
    }

    func isFollowing(personID: Int, of user: UserAccount) -> Bool {
        state(of: user)?.following.contains(personID) ?? false
    }

    func followedPeople(of user: UserAccount) -> [PersonRef] { state(of: user)?.followed ?? [] }

    func preload(for user: UserAccount) async { await load(user.id) }

    // MARK: Изменения

    func setFavorite(_ value: Bool, _ person: PersonRef, role: PersonRole, as user: UserAccount) throws {
        var current = state(of: user) ?? State()
        var list = current.list(role)
        guard list.contains(where: { $0.id == person.id }) != value else { return }
        if value, list.count >= FavoritesRules.limit {
            throw role == .actor ? PeopleError.actorsLimitReached : PeopleError.directorsLimitReached
        }
        if value { list.insert(person, at: 0) } else { list.removeAll { $0.id == person.id } }
        current.set(list, role)
        store[user.id] = current
        revision += 1
        let userID = user.id, client = client, table = role.table, ids = list.map(\.id)
        write(for: userID) {
            if value {
                try await Self.ensurePerson(person, client: client)
                try await client.from(table).insert(
                    FavoriteRow(userID: userID, personID: person.id, position: 0)
                ).execute()
                // Новый человек встаёт наверх, остальные сдвигаются на одну позицию.
                try await Self.pushOrder(Array(ids.dropFirst()), startingAt: 1, table: table, userID: userID, client: client)
            } else {
                try await client.from(table).delete()
                    .eq("user_id", value: userID).eq("person_id", value: person.id).execute()
            }
        }
    }

    func moveFavoritePeople(role: PersonRole, from source: IndexSet, to destination: Int, as user: UserAccount) throws {
        var current = state(of: user) ?? State()
        let list = reordered(current.list(role), from: source, to: destination)
        current.set(list, role)
        store[user.id] = current
        revision += 1
        let userID = user.id, client = client, table = role.table, ids = list.map(\.id)
        write(for: userID) { try await Self.pushOrder(ids, startingAt: 0, table: table, userID: userID, client: client) }
    }

    func setFollowing(_ value: Bool, _ person: PersonRef, as user: UserAccount) throws {
        var current = state(of: user) ?? State()
        guard current.following.contains(person.id) != value else { return }
        if value { current.followed.insert(person, at: 0) } else { current.followed.removeAll { $0.id == person.id } }
        store[user.id] = current
        revision += 1
        let userID = user.id, client = client
        write(for: userID) {
            if value {
                try await Self.ensurePerson(person, client: client)
                try await client.from("person_follows").insert(FollowRow(userID: userID, personID: person.id)).execute()
            } else {
                try await client.from("person_follows").delete()
                    .eq("user_id", value: userID).eq("person_id", value: person.id).execute()
            }
        }
    }

    // MARK: Внутреннее

    private struct FavoriteRow: Encodable {
        let userID: UUID
        let personID: Int
        let position: Int
        enum CodingKeys: String, CodingKey { case userID = "user_id", personID = "person_id", position }
    }

    private struct FollowRow: Encodable {
        let userID: UUID
        let personID: Int
        enum CodingKeys: String, CodingKey { case userID = "user_id", personID = "person_id" }
    }

    private struct PersonRow: Encodable {
        let personID: Int
        let name: String
        let profilePath: String?
        enum CodingKeys: String, CodingKey { case personID = "person_id", name, profilePath = "profile_path" }
    }

    private struct FavoriteResult: Decodable {
        struct Snapshot: Decodable {
            let name: String
            let profilePath: String?
            enum CodingKeys: String, CodingKey { case name, profilePath = "profile_path" }
        }
        let personID: Int
        let people: Snapshot
        enum CodingKeys: String, CodingKey { case personID = "person_id", people }
    }

    private struct FollowResult: Decodable {
        let personID: Int
        let people: FavoriteResult.Snapshot
        enum CodingKeys: String, CodingKey { case personID = "person_id", people }
    }

    /// Записывает порядок: человек с индексом i получает позицию `startingAt + i`.
    private nonisolated static func pushOrder(
        _ ids: [Int], startingAt: Int, table: String, userID: UUID, client: SupabaseClient
    ) async throws {
        for (index, id) in ids.enumerated() {
            try await client.from(table).update(["position": startingAt + index])
                .eq("user_id", value: userID).eq("person_id", value: id).execute()
        }
    }

    private nonisolated static func ensurePerson(_ person: PersonRef, client: SupabaseClient) async throws {
        try await client.from("people").upsert(
            PersonRow(personID: person.id, name: person.name, profilePath: person.profilePath),
            onConflict: "person_id", ignoreDuplicates: true
        ).execute()
    }

    private func write(for userID: UUID, _ operation: @escaping @Sendable () async throws -> Void) {
        Task {
            do { try await operation() } catch {
                ToastCenter.shared.show(String(localized: "Could not save to the cloud. Check your connection."))
                store[userID] = nil
                await load(userID)
            }
        }
    }

    private func load(_ userID: UUID) async {
        guard !loading.contains(userID) else { return }
        loading.insert(userID)
        defer { loading.remove(userID) }
        do {
            async let actors: [FavoriteResult] = client.from("favorite_actors")
                .select("person_id, people(name, profile_path)")
                .eq("user_id", value: userID).order("position").order("added_at", ascending: false).execute().value
            async let directors: [FavoriteResult] = client.from("favorite_directors")
                .select("person_id, people(name, profile_path)")
                .eq("user_id", value: userID).order("position").order("added_at", ascending: false).execute().value
            async let follows: [FollowResult] = client.from("person_follows")
                .select("person_id, people(name, profile_path)").eq("user_id", value: userID)
                .order("created_at", ascending: false).execute().value
            func refs(_ rows: [FavoriteResult]) -> [PersonRef] {
                rows.map { PersonRef(id: $0.personID, name: $0.people.name, profilePath: $0.people.profilePath) }
            }
            store[userID] = State(
                actors: refs(try await actors), directors: refs(try await directors),
                followed: try await follows.map {
                    PersonRef(id: $0.personID, name: $0.people.name, profilePath: $0.people.profilePath)
                })
            revision += 1
        } catch {
            // Останется незагруженным: следующее обращение попробует снова.
        }
    }
}
