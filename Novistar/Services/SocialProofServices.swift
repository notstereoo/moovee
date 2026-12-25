import Foundation
import Supabase

/// Отметки подписок с сервера: функция `title_social_proof` (миграция 0018).
struct CloudSocialProofService: SocialProofService {
    let client: SupabaseClient

    private struct Params: Encodable {
        let p_type: String
        let p_id: Int
    }

    private struct Row: Decodable {
        let userID: UUID
        let username: String
        let displayName: String
        let avatarPath: String?
        let rating: Int?
        let review: String?
        let hasSpoilers: Bool
        let favorite: Bool
        let watched: Bool
        let saved: Bool
        let lists: [String]
        let lastAt: Date?
        enum CodingKeys: String, CodingKey {
            case username, rating, review, favorite, watched, saved, lists
            case userID = "user_id", displayName = "display_name", avatarPath = "avatar_path"
            case hasSpoilers = "has_spoilers", lastAt = "last_at"
        }
    }

    func people(for movieID: Int) async throws -> [ProofPerson] {
        let rows: [Row] = try await client.rpc(
            "title_social_proof", params: Params(p_type: movieID < 0 ? "tv" : "movie", p_id: abs(movieID))
        ).execute().value
        return ProofPerson.ranked(rows.map { row in
            ProofPerson(
                id: row.userID, name: row.displayName.isEmpty ? row.username : row.displayName,
                avatarURL: row.avatarPath.flatMap { try? client.storage.from("avatars").getPublicURL(path: $0) },
                rating: row.rating, review: row.review, hasSpoilers: row.hasSpoilers, favorite: row.favorite,
                watched: row.watched, saved: row.saved, lists: row.lists, date: row.lastAt ?? .distantPast)
        })
    }
}

/// Локальный режим (без сервера): то же самое из базы на устройстве.
struct LocalSocialProofService: SocialProofService {
    let session: AppSession
    let social: any SocialRepository
    let reviews: any ReviewRepository
    let favorites: any FavoritesRepository

    func people(for movieID: Int) async throws -> [ProofPerson] {
        guard let me = session.currentUser else { return [] }
        let list: [ProofPerson] = social.following(of: me).compactMap { user in
            guard !user.isProfilePrivate else { return nil }
            var person = ProofPerson(id: user.id, name: user.shownName, avatarData: user.avatarData)
            if let review = reviews.review(by: user, movieID: movieID) {
                person.rating = review.rating
                person.review = review.text.isEmpty ? nil : review.text
                person.date = review.updatedAt
            }
            person.favorite = favorites.isFavorite(movieID: movieID, of: user)
            for collection in user.collections where collection.items.contains(where: { $0.movieID == movieID }) {
                if collection.isWatched {
                    person.watched = true
                } else if collection.isWatchLater {
                    person.saved = true
                } else if collection.isPublic {
                    person.saved = true
                    person.lists.append(collection.title)
                }
            }
            return person.rating != nil || person.favorite || person.watched || person.saved ? person : nil
        }
        return ProofPerson.ranked(list)
    }
}
