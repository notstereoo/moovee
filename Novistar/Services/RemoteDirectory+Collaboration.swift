import Foundation
import SwiftData
import Supabase

/// Соавторы и копии сохранённых подборок. Все запросы к таблицам миграции 0016 мягкие:
/// пока она не выполнена, остальное приложение работает как раньше.
extension RemoteDirectory {
    struct CollaboratorRow: Decodable {
        let collectionID: UUID
        let userID: UUID
        let pinPosition: Int
        enum CodingKeys: String, CodingKey {
            case collectionID = "collection_id", userID = "user_id", pinPosition = "pin_position"
        }
    }

    /// `nil` — узнать не удалось (нет сети или таблицы).
    func collaboratorRows(of ids: [UUID]) async -> [CollaboratorRow]? {
        var result: [CollaboratorRow] = []
        for start in stride(from: 0, to: ids.count, by: 100) {
            let chunk = Array(ids[start..<min(start + 100, ids.count)])
            guard let rows: [CollaboratorRow] = try? await client.from("collection_collaborators")
                .select("collection_id, user_id, pin_position").in("collection_id", values: chunk)
                .order("added_at").execute().value
            else { return nil }
            result += rows
        }
        return result
    }

    /// Записывает соавторов в локальные подборки; свою позицию закрепления соавтор берёт из своей строки.
    func applyCoauthors(_ ids: [UUID]) async {
        guard !ids.isEmpty, let rows = await collaboratorRows(of: ids) else { return }
        try? await mirrorProfiles(Set(rows.map(\.userID)))
        let byCollection = Dictionary(grouping: rows, by: \.collectionID)
        for id in ids {
            guard let c = collection(id: id) else { continue }
            let members = byCollection[id] ?? []
            c.coauthorIDs = members.map(\.userID.uuidString).joined(separator: ",")
            if let mine = members.first(where: { $0.userID == myID }) { c.pinPosition = mine.pinPosition }
        }
    }

    func isSharedWithMe(_ c: MovieCollection) -> Bool {
        guard let myID else { return false }
        return c.isCoauthor(myID)
    }

    private struct CollectionID: Decodable {
        let collectionID: UUID
        enum CodingKeys: String, CodingKey { case collectionID = "collection_id" }
    }

    /// Открытые подборки, где другой человек — соавтор: показываются и в его профиле.
    func mirrorCoauthored(by userID: UUID) async {
        guard let ids: [CollectionID] = try? await client.from("collection_collaborators").select("collection_id")
            .eq("user_id", value: userID).execute().value, !ids.isEmpty
        else { return }
        try? await mirrorOthers(ids.map(\.collectionID), publicOnly: true)
    }

    /// Подборки, где соавтор — я. Удаляет локальные права там, где меня убрали.
    func mirrorSharedCollections(me: UserAccount, protecting: () -> Set<UUID>) async throws -> MirrorResult {
        let memberships: [CollaboratorRow] = try await client.from("collection_collaborators")
            .select("collection_id, user_id, pin_position").eq("user_id", value: me.id).execute().value
        let ids = memberships.map(\.collectionID)
        let rows = ids.isEmpty ? [] : try await collectionRows(ids)
        try await mirrorProfiles(Set(rows.map(\.ownerID)))
        let pins = Dictionary(memberships.map { ($0.collectionID, $0.pinPosition) }, uniquingKeysWith: { a, _ in a })
        let protected = protecting()
        var result = MirrorResult()
        for row in rows where row.ownerID != me.id {
            let existing = collection(id: row.id)
            guard let owner = user(row.ownerID) else { continue }
            if !protected.contains(row.id) {
                upsert(row, owner: owner, existing: existing, merge: false)
                result.bases[row.id] = Self.base(row, pin: pins[row.id] ?? -1)
            }
        }
        await applyCoauthors(rows.map(\.id))

        let mine = me.id.uuidString
        let marked = (try? context.fetch(
            FetchDescriptor<MovieCollection>(predicate: #Predicate { $0.coauthorIDs.contains(mine) }))) ?? []
        let have = Set(rows.map(\.id))
        for c in marked where !have.contains(c.id) && c.owner?.id != me.id {
            result.lost.insert(c.id)
            c.coauthorIDs = c.coauthors.filter { $0 != me.id }.map(\.uuidString).joined(separator: ",")
            c.pinPosition = -1
            if !c.isPublic { context.delete(c) }
        }
        try context.save()
        revision += 1
        return result
    }

    // MARK: Сохранённые

    private struct SavedEntry: Decodable {
        struct Snapshot: Decodable {
            struct Media: Decodable {
                let title: String
                let year: String?
                let posterPath: String?
                let runtime: Int?
                let genres: String?
                enum CodingKeys: String, CodingKey { case title, year, runtime, genres, posterPath = "poster_path" }
            }
            struct Item: Decodable {
                let mediaType: String
                let tmdbID: Int
                let media: Media
                enum CodingKeys: String, CodingKey { case media, mediaType = "media_type", tmdbID = "tmdb_id" }
            }
            let title: String
            let details: String
            let themeID: String
            let coverPosterPath: String?
            let items: [Item]
            enum CodingKeys: String, CodingKey {
                case title, details, items, themeID = "theme_id", coverPosterPath = "cover_poster_path"
            }
        }

        let collectionID: UUID
        let savedAt: Date
        let autoSync: Bool
        let authorDeleted: Bool
        let authorID: UUID?
        let visible: Bool
        let hasUpdates: Bool
        let snapshot: Snapshot?
        enum CodingKeys: String, CodingKey {
            case visible, snapshot
            case collectionID = "collection_id", savedAt = "saved_at", autoSync = "auto_sync"
            case authorDeleted = "author_deleted", authorID = "author_id", hasUpdates = "has_updates"
        }
    }

    /// Чужие подборки, которые я сохранил. У каждой своя копия на устройстве: при выключенной синхронизации
    /// это снимок с сервера, при включённой — повторение оригинала.
    func syncSavedCollections(me: UUID) async {
        guard let entries: [SavedEntry] = try? await client.rpc("my_saved_collections").execute().value else {
            await syncSavedReferences(me: me)
            return
        }
        do {
            try await mirrorProfiles(Set(entries.compactMap(\.authorID)))
            let following = entries.filter { $0.visible && !$0.authorDeleted }.map(\.collectionID)
            try await mirrorOthers(following, publicOnly: false)

            let mine = me.uuidString
            let copies = (try? context.fetch(
                FetchDescriptor<MovieCollection>(predicate: #Predicate { $0.frozenFor == mine }))) ?? []
            var copyByID = Dictionary(copies.map { ($0.sourceID, $0) }, uniquingKeysWith: { a, _ in a })
            let rows = (try? context.fetch(FetchDescriptor<SavedCollection>(predicate: #Predicate { $0.userID == me }))) ?? []
            var rowByID = Dictionary(rows.map { ($0.collectionID, $0) }, uniquingKeysWith: { a, _ in a })

            for entry in entries {
                let row = rowByID.removeValue(forKey: entry.collectionID) ?? {
                    let new = SavedCollection(userID: me, collectionID: entry.collectionID)
                    context.insert(new)
                    return new
                }()
                row.savedAt = entry.savedAt
                row.autoSync = entry.autoSync
                row.authorDeleted = entry.authorDeleted
                row.hasUpdates = entry.hasUpdates

                let existing = copyByID.removeValue(forKey: entry.collectionID)
                let original = collection(id: entry.collectionID)
                let content: CopyContent?
                if !entry.visible {
                    content = nil
                    // Автор закрыл подборку: на устройстве не остаётся ни копии, ни оригинала.
                    if let original, !original.isPublic, !isSharedWithMe(original), original.owner?.id != me {
                        context.delete(original)
                    }
                } else if let snapshot = entry.snapshot {
                    content = CopyContent(snapshot)
                } else {
                    content = original.map(CopyContent.init)
                }
                guard let content else {
                    if let existing, !entry.visible { context.delete(existing) }
                    continue
                }
                let copy = existing ?? {
                    let new = MovieCollection(title: content.title, details: content.details, isPublic: true)
                    new.frozenFor = mine
                    new.originalID = entry.collectionID.uuidString
                    context.insert(new)
                    return new
                }()
                copy.createdAt = entry.savedAt
                copy.owner = entry.authorDeleted ? nil : entry.authorID.flatMap { user($0) }
                copy.coauthorIDs = entry.authorDeleted ? "" : original?.coauthorIDs ?? ""
                apply(content, to: copy)
            }

            // Убранные из сохранённых (на другом устройстве).
            for (id, row) in rowByID where collection(id: id)?.editorialKey.isEmpty != false { context.delete(row) }
            copyByID.values.forEach(context.delete)
            try context.save()
            revision += 1
        } catch {
            // Нет сети: остаётся то, что уже на устройстве.
        }
    }

    private struct CopyContent {
        let title: String
        let details: String
        let themeID: String
        let cover: String?
        let movies: [Movie]

        init(_ s: SavedEntry.Snapshot) {
            title = s.title
            details = s.details
            themeID = s.themeID
            cover = s.coverPosterPath
            movies = s.items.map { item in
                let genres = (item.media.genres ?? "").split(separator: "|").map { Movie.Genre(id: 0, name: String($0)) }
                return Movie(
                    id: item.mediaType == "tv" ? -item.tmdbID : item.tmdbID, title: item.media.title, overview: nil,
                    posterPath: item.media.posterPath, backdropPath: nil, releaseDate: item.media.year,
                    voteAverage: nil, runtime: item.media.runtime, genres: genres.isEmpty ? nil : genres)
            }
        }

        init(_ c: MovieCollection) {
            title = c.title
            details = c.details
            themeID = c.themeID
            cover = c.coverPosterPath
            movies = c.items(sortedBy: .manual).map(Movie.init(item:))
        }
    }

    private func apply(_ content: CopyContent, to copy: MovieCollection) {
        copy.title = content.title
        copy.details = content.details
        copy.themeID = content.themeID
        copy.coverPosterPath = content.cover
        var have = Dictionary(copy.items.map { ($0.movieID, $0) }, uniquingKeysWith: { a, _ in a })
        for (position, movie) in content.movies.enumerated() {
            if let item = have.removeValue(forKey: movie.id) {
                item.position = position
            } else {
                let item = CollectionItem(movie: movie)
                item.position = position
                context.insert(item)
                item.collection = copy
            }
        }
        have.values.forEach(context.delete)
    }
}
