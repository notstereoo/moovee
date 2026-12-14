import Foundation

// MARK: - Съёмочная группа фильма

struct Credits: Codable, Hashable, Sendable {
    var cast: [CastMember] = []
    var crew: [CrewMember] = []
}

struct CastMember: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let character: String?
    let profilePath: String?
    let order: Int?
    /// Идентификатор записи об участии (у одного человека бывает несколько ролей).
    let creditId: String?

    var ref: PersonRef { PersonRef(id: id, name: name, profilePath: profilePath) }
    var listID: String { creditId ?? "\(id)-\(character ?? "")" }
}

struct CrewMember: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let job: String?
    let department: String?
    let profilePath: String?
    let creditId: String?

    var ref: PersonRef { PersonRef(id: id, name: name, profilePath: profilePath) }
    var listID: String { creditId ?? "\(id)-\(job ?? "")" }
}

extension Credits {
    /// Актёры в порядке «важности» из каталога (главные первыми).
    var orderedCast: [CastMember] { cast.sorted { ($0.order ?? .max) < ($1.order ?? .max) } }

    private static let keyJobs = [
        "Director", "Screenplay", "Writer", "Story", "Producer", "Executive Producer", "Original Music Composer",
        "Director of Photography", "Editor", "Production Design", "Costume Design",
    ]

    /// Ключевая команда: по одному человеку на должность, режиссёр и сценарист первыми (до `limit` человек).
    func keyCrew(limit: Int = 5) -> [CrewMember] {
        var result: [CrewMember] = []
        var seen = Set<Int>()
        for job in Self.keyJobs {
            for member in crew where member.job == job && seen.insert(member.id).inserted {
                result.append(member)
                if result.count == limit { return result }
            }
        }
        return result
    }

    /// Вся команда, сгруппированная по отделам (самые заметные отделы первыми).
    func crewByDepartment() -> [(department: String, members: [CrewMember])] {
        let order = ["Directing", "Writing", "Production", "Camera", "Editing", "Sound", "Art", "Costume & Make-Up", "Visual Effects"]
        let groups = Dictionary(grouping: crew) { $0.department ?? "Other" }
        return groups.keys.sorted {
            let a = order.firstIndex(of: $0) ?? order.count
            let b = order.firstIndex(of: $1) ?? order.count
            return a != b ? a < b : $0 < $1
        }.map { ($0, groups[$0] ?? []) }
    }
}

// MARK: - Человек

/// Лёгкая ссылка на человека — для навигации и результатов поиска.
struct PersonRef: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let profilePath: String?
}

struct PersonSummary: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let profilePath: String?
    let knownForDepartment: String?
    var popularity: Double? = nil
    /// Самые известные работы (приходят в поиске и списке популярных).
    var knownFor: [Work]? = nil

    struct Work: Codable, Hashable, Sendable {
        var title: String?
        var name: String?
    }

    var knownForText: String { (knownFor ?? []).compactMap { $0.title ?? $0.name }.prefix(2).joined(separator: ", ") }

    var ref: PersonRef { PersonRef(id: id, name: name, profilePath: profilePath) }
}

struct PersonPage: Codable, Sendable {
    let page: Int
    let results: [PersonSummary]
    let totalPages: Int
    var isFromCache = false

    private enum CodingKeys: String, CodingKey { case page, results, totalPages }
}

struct Person: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let biography: String?
    let birthday: String?
    let deathday: String?
    let placeOfBirth: String?
    let profilePath: String?
    let knownForDepartment: String?
    var movieCredits: PersonCredits?

    var ref: PersonRef { PersonRef(id: id, name: name, profilePath: profilePath) }
}

struct PersonCredits: Codable, Hashable, Sendable {
    var cast: [PersonMovieCredit] = []
    var crew: [PersonMovieCredit] = []
}

/// Участие человека в фильме: роль (для актёров) или должность (для команды).
struct PersonMovieCredit: Codable, Hashable, Identifiable, Sendable {
    let id: Int
    let title: String
    let character: String?
    let job: String?
    let posterPath: String?
    let releaseDate: String?
    let voteAverage: Double?
    let popularity: Double?
    let creditId: String?

    var listID: String { creditId ?? "\(id)-\(character ?? job ?? "")" }

    var movie: Movie {
        Movie(
            id: id, title: title, overview: nil, posterPath: posterPath, backdropPath: nil, releaseDate: releaseDate,
            voteAverage: voteAverage, runtime: nil, genres: nil)
    }

    var year: String? {
        guard let d = releaseDate, d.count >= 4 else { return nil }
        return String(d.prefix(4))
    }
}

extension Person {
    /// Фильмография актёра: сначала самые популярные, без «кадров из передач» без постера и даты.
    var actingCredits: [PersonMovieCredit] { Self.rank(movieCredits?.cast ?? []) }

    /// Работа за кадром (режиссёр, сценарист и т. д.): по одной записи на фильм, самые популярные первыми.
    var crewCredits: [PersonMovieCredit] {
        var seen = Set<Int>()
        return Self.rank(movieCredits?.crew ?? []).filter { seen.insert($0.id).inserted }
    }

    private static func rank(_ list: [PersonMovieCredit]) -> [PersonMovieCredit] {
        list.filter { $0.posterPath != nil || $0.releaseDate?.isEmpty == false }
            .sorted { ($0.popularity ?? 0) > ($1.popularity ?? 0) }
    }

    var lifeSpan: String? {
        guard let birthday, !birthday.isEmpty else { return nil }
        if let deathday, !deathday.isEmpty { return "\(birthday) — \(deathday)" }
        return birthday
    }
}
