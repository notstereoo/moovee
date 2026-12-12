import Foundation
import Supabase

/// История поиска в Supabase (`search_history`): одна и та же на всех устройствах аккаунта.
@MainActor
final class CloudRecentSearchRepository: RecentSearchRemote {
    private let client: SupabaseClient

    init(client: SupabaseClient) { self.client = client }

    private struct Row: Codable {
        var userID: UUID?
        let itemID: String
        let kind: RecentSearch.Kind
        let number: Int
        let refUserID: UUID?
        let name: String
        let detail: String?
        let imagePath: String?
        let searchedAt: Date

        enum CodingKeys: String, CodingKey {
            case userID = "user_id", itemID = "item_id", kind, number, refUserID = "ref_user_id", name, detail
            case imagePath = "image_path", searchedAt = "searched_at"
        }
    }

    func fetch() async throws -> [RecentSearch] {
        let rows: [Row] = try await client.from("search_history").select()
            .order("searched_at", ascending: false).limit(RecentSearchStore.limit).execute().value
        return rows.map {
            RecentSearch(
                kind: $0.kind, number: $0.number, userID: $0.refUserID, name: $0.name, detail: $0.detail,
                imagePath: $0.imagePath, at: $0.searchedAt)
        }
    }

    func upsert(_ item: RecentSearch) async throws {
        guard let me = client.auth.currentUser?.id else { return }
        let row = Row(
            userID: me, itemID: item.id, kind: item.kind, number: item.number, refUserID: item.userID,
            name: item.name, detail: item.detail, imagePath: item.imagePath, searchedAt: item.at ?? Date())
        try await client.from("search_history").upsert(row, onConflict: "user_id,item_id").execute()
    }

    func clear() async throws {
        guard let me = client.auth.currentUser?.id else { return }
        try await client.from("search_history").delete().eq("user_id", value: me).execute()
    }
}
