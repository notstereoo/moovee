import Foundation

/// Что человек, на которого я подписан, сделал с этим фильмом или сериалом.
struct ProofPerson: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    var avatarURL: URL? = nil
    var avatarData: Data? = nil
    var rating: Int? = nil
    var review: String? = nil
    var hasSpoilers = false
    var favorite = false
    var watched = false
    var saved = false
    /// Названия открытых подборок, где лежит тайтл.
    var lists: [String] = []
    var date: Date = .distantPast

    /// Чем сильнее отметка, тем раньше человек в списке и на плашке.
    var strength: Int {
        if favorite { return 5 }
        if review != nil { return 4 }
        if rating != nil { return 3 }
        return watched ? 2 : 1
    }

    static func ranked(_ people: [ProofPerson]) -> [ProofPerson] {
        people.sorted { $0.strength != $1.strength ? $0.strength > $1.strength : $0.date > $1.date }
    }
}

/// Текст плашки: главное событие и, строкой ниже, остальное в цифрах.
struct ProofSummary: Equatable {
    let title: String
    let detail: String?

    /// `people` — уже упорядоченные `ProofPerson.ranked`.
    init?(_ people: [ProofPerson]) {
        guard let lead = people.first else { return nil }
        let name = lead.name
        let favorites = people.filter(\.favorite).count
        let watched = people.filter { $0.watched || $0.rating != nil || $0.favorite }.count
        let reviews = people.filter { $0.review != nil }.count
        let wanting = people.filter { $0.saved && !$0.watched && $0.rating == nil && !$0.favorite }.count

        if lead.favorite {
            title = favorites == 1
                ? String(localized: "\(name)’s favorite")
                : String(localized: "Favorite of \(name) +\(favorites - 1)")
        } else if lead.review != nil {
            title = lead.rating.map { String(localized: "\(name) reviewed it · ★ \($0)") }
                ?? String(localized: "\(name) reviewed it")
        } else if let rating = lead.rating {
            title = String(localized: "\(name) rated it \(rating)")
        } else if lead.watched {
            title = watched == 1
                ? String(localized: "\(name) watched it")
                : String(localized: "\(watched) people you follow watched it")
        } else {
            title = wanting == 1
                ? String(localized: "\(name) wants to watch it")
                : String(localized: "\(wanting) people you follow want to watch")
        }

        // Одного человека плашка уже описала; дальше нужны только цифры по всем.
        guard people.count > 1 else {
            detail = nil
            return
        }
        var parts: [String] = []
        if watched > 0, lead.strength != 2 { parts.append(String(localized: "\(watched) watched")) }
        if reviews > 0, !(lead.strength == 4 && reviews == 1) {
            parts.append(reviews == 1 ? String(localized: "1 review") : String(localized: "\(reviews) reviews"))
        }
        if wanting > 0, lead.strength != 1 { parts.append(String(localized: "\(wanting) want to watch")) }
        detail = parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

@MainActor
protocol SocialProofService {
    /// Пусто, если никто из подписок не отмечал этот тайтл.
    func people(for movieID: Int) async throws -> [ProofPerson]
}
