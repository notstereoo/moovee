import Foundation

/// Комната: совместный выбор фильма. Правила и этапы — на сервере (`supabase/migrations/0014_rooms.sql`).
enum RoomRules {
    static let maxMembers = 10
    static let maxPicks = 50
    static let codeLength = 6
}

struct RoomMovie: Codable, Hashable, Identifiable, Sendable {
    let mediaType: String
    let tmdbID: Int
    let title: String
    let year: String?
    let posterPath: String?
    /// Кто «за»: добавил фильм или свайпнул вправо. Приходит только в итогах.
    var supporters: [UUID]?

    enum CodingKeys: String, CodingKey {
        case title, year, supporters
        case mediaType = "media_type", tmdbID = "tmdb_id", posterPath = "poster_path"
    }

    /// Как в приложении: у сериала отрицательный id.
    var id: Int { mediaType == "tv" ? -tmdbID : tmdbID }

    var movie: Movie {
        Movie(
            id: id, title: title, overview: nil, posterPath: posterPath, backdropPath: nil, releaseDate: year,
            voteAverage: nil, runtime: nil, genres: nil)
    }

    init(_ movie: Movie) {
        mediaType = movie.isSeries ? "tv" : "movie"
        tmdbID = abs(movie.id)
        title = movie.title
        year = movie.year
        posterPath = movie.posterPath
    }
}

struct RoomMember: Decodable, Hashable, Identifiable, Sendable {
    let id: UUID
    let username: String
    let displayName: String
    let avatarPath: String?
    let ready: Bool
    let left: Bool
    /// Сколько фильмов ещё осталось пролистать.
    let remaining: Int

    enum CodingKeys: String, CodingKey {
        case id, username, ready, left, remaining
        case displayName = "display_name", avatarPath = "avatar_path"
    }

    var name: String { displayName.isEmpty ? username : displayName }
}

struct RoomState: Decodable, Equatable, Sendable {
    enum Status: String, Decodable, Sendable { case lobby, picking, voting, finished }

    let id: UUID
    let code: String
    let status: Status
    let hostID: UUID
    let me: UUID
    let members: [RoomMember]
    let myPicks: [RoomMovie]
    let poolCount: Int
    let deckTotal: Int
    var deck: [RoomMovie]
    let results: [RoomMovie]

    enum CodingKeys: String, CodingKey {
        case id, code, status, me, members, deck, results
        case hostID = "host_id", myPicks = "my_picks", poolCount = "pool_count", deckTotal = "deck_total"
    }

    var isHost: Bool { hostID == me }
    var myMember: RoomMember? { members.first { $0.id == me } }
    var present: [RoomMember] { members.filter { !$0.left } }
}

struct RoomFriend: Decodable, Identifiable, Sendable {
    let id: UUID
    let username: String
    let displayName: String
    let avatarPath: String?
    var inRoom: Bool
    var invited: Bool

    enum CodingKeys: String, CodingKey {
        case id, username, invited
        case displayName = "display_name", avatarPath = "avatar_path", inRoom = "in_room"
    }

    var name: String { displayName.isEmpty ? username : displayName }
}

struct RoomInvite: Decodable, Identifiable, Sendable {
    let roomID: UUID
    let inviterID: UUID
    let username: String
    let displayName: String
    let avatarPath: String?

    enum CodingKeys: String, CodingKey {
        case username
        case roomID = "room_id", inviterID = "inviter_id", displayName = "display_name", avatarPath = "avatar_path"
    }

    var id: UUID { roomID }
    var name: String { displayName.isEmpty ? username : displayName }
}

/// Ответ на вход в комнату.
struct RoomJoinResult: Decodable, Sendable {
    let roomID: UUID?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case error
        case roomID = "room_id"
    }

    var message: String {
        switch error {
        case "full": String(localized: "This room is full (10 people).")
        case "started": String(localized: "Voting in this room has already started.")
        case "too_many": String(localized: "Too many wrong codes. Try again in 10 minutes.")
        default: String(localized: "Room not found. Check the code.")
        }
    }
}
