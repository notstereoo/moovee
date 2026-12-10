import Foundation
import SwiftData

enum PeopleError: LocalizedError {
    case saveFailed, actorsLimitReached, directorsLimitReached

    var errorDescription: String? {
        switch self {
        case .saveFailed: String(localized: "Could not save changes. Please try again.")
        case .actorsLimitReached:
            String(localized: "You can have at most \(FavoritesRules.limit) favorite actors. Remove one to add a new one.")
        case .directorsLimitReached:
            String(localized: "You can have at most \(FavoritesRules.limit) favorite directors. Remove one to add a new one.")
        }
    }
}

@MainActor @Observable
final class LocalPeopleRepository: PeopleRepository {
    private(set) var revision = 0
    @ObservationIgnored private let context: ModelContext

    init(context: ModelContext) { self.context = context }

    private func rows(of user: UserAccount) -> [PersonPreference] {
        let id = user.id
        return (try? context.fetch(FetchDescriptor<PersonPreference>(predicate: #Predicate { $0.userID == id }))) ?? []
    }

    private func flag(_ row: PersonPreference, _ role: PersonRole) -> Bool {
        role == .actor ? row.isFavorite : row.isFavoriteDirector
    }

    func favoritePeople(of user: UserAccount, role: PersonRole) -> [PersonRef] {
        rows(of: user).filter { flag($0, role) }.sorted { $0.addedAt > $1.addedAt }.map(\.ref)
    }

    func isFavorite(personID: Int, role: PersonRole, of user: UserAccount) -> Bool {
        rows(of: user).contains { $0.personID == personID && flag($0, role) }
    }

    func isFollowing(personID: Int, of user: UserAccount) -> Bool {
        rows(of: user).contains { $0.personID == personID && $0.isFollowing }
    }

    func followedPeople(of user: UserAccount) -> [PersonRef] {
        rows(of: user).filter(\.isFollowing).sorted { $0.addedAt > $1.addedAt }.map(\.ref)
    }

    func setFavorite(_ value: Bool, _ person: PersonRef, role: PersonRole, as user: UserAccount) throws {
        if value, !isFavorite(personID: person.id, role: role, of: user),
            rows(of: user).filter({ flag($0, role) }).count >= FavoritesRules.limit
        {
            throw role == .actor ? PeopleError.actorsLimitReached : PeopleError.directorsLimitReached
        }
        try update(person, as: user) { row in
            if flag(row, role) != value { row.addedAt = .now }
            if role == .actor { row.isFavorite = value } else { row.isFavoriteDirector = value }
        }
    }

    func moveFavoritePeople(role: PersonRole, from source: IndexSet, to destination: Int, as user: UserAccount) throws {
        let current = rows(of: user).filter { flag($0, role) }.sorted { $0.addedAt > $1.addedAt }
        let list = reordered(current, from: source, to: destination)
        // Порядок хранится в датах добавления (новые сверху): раздаём их заново по убыванию.
        let base = Date.now
        for (index, row) in list.enumerated() { row.addedAt = base.addingTimeInterval(-Double(index)) }
        do {
            try context.save()
            revision += 1
        } catch {
            context.rollback()
            throw PeopleError.saveFailed
        }
    }

    func setFollowing(_ value: Bool, _ person: PersonRef, as user: UserAccount) throws {
        try update(person, as: user) { $0.isFollowing = value }
    }

    private func update(_ person: PersonRef, as user: UserAccount, _ change: (PersonPreference) -> Void) throws {
        let existing = rows(of: user).first { $0.personID == person.id }
        let row = existing ?? PersonPreference(userID: user.id, person: person)
        if existing == nil { context.insert(row) }
        change(row)
        if !row.isFavorite && !row.isFavoriteDirector && !row.isFollowing { context.delete(row) }
        do {
            try context.save()
            revision += 1
        } catch {
            context.rollback()
            throw PeopleError.saveFailed
        }
    }
}
