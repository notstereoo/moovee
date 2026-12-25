import Foundation
import SwiftData
import Supabase

/// Найденный пользователь в поиске.
struct UserHit: Identifiable, Hashable, Sendable {
    let id: UUID
    let username: String
    let name: String
    var avatarURL: URL? = nil
    var avatarData: Data? = nil
}

/// Чужие профили с сервера. Экраны приложения работают с SwiftData, поэтому открытые профили, их открытые
/// подборки, оценки, отзывы и подписки копируются в локальную базу (кэш; источник правды — сервер).
/// Свой аккаунт этим слоем не перезаписывается.
@MainActor @Observable
final class RemoteDirectory {
    var revision = 0
    @ObservationIgnored let client: SupabaseClient
    @ObservationIgnored let context: ModelContext
    @ObservationIgnored private var lastSync: [UUID: Date] = [:]

    init(client: SupabaseClient, context: ModelContext) {
        self.client = client
        self.context = context
    }

    var myID: UUID? { client.auth.currentUser?.id }

    // MARK: Поиск

    private struct HitRow: Decodable {
        let id: UUID
        let username: String
        let displayName: String
        let avatarPath: String?
        enum CodingKeys: String, CodingKey { case id, username, displayName = "display_name", avatarPath = "avatar_path" }
    }

    /// По имени и никнейму; запрос с «@» ищет только по никнейму.
    func search(_ text: String) async throws -> [UserHit] {
        let byUsername = text.hasPrefix("@")
        // Символы, ломающие синтаксис фильтра PostgREST, убираем.
        let q = String(text.drop { $0 == "@" }.filter { !",()*%\\\"".contains($0) })
            .trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var query = client.from("profiles").select("id, username, display_name, avatar_path")
        query = byUsername
            ? query.ilike("username", pattern: "%\(q)%")
            : query.or("username.ilike.*\(q)*,display_name.ilike.*\(q)*")
        let rows: [HitRow] = try await query.order("username").limit(20).execute().value
        return rows.filter { $0.id != myID }.map {
            UserHit(
                id: $0.id, username: $0.username, name: $0.displayName.isEmpty ? $0.username : $0.displayName,
                avatarURL: $0.avatarPath.flatMap { try? client.storage.from("avatars").getPublicURL(path: $0) })
        }
    }

    private struct OwnerRow: Decodable {
        let ownerID: UUID
        enum CodingKeys: String, CodingKey { case ownerID = "owner_id" }
    }

    private struct ItemOwnerRow: Decodable {
        let collections: OwnerRow
    }

    /// Авторы открытых подборок, где запрос есть в названии, описании, названии фильма или жанре.
    func collectionOwners(matching text: String) async throws -> [UUID] {
        let q = String(text.drop { $0 == "#" }.filter { !",()*%\\\"".contains($0) }).trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let direct: [OwnerRow] = try await client.from("collections").select("owner_id").eq("is_public", value: true)
            .or("title.ilike.*\(q)*,details.ilike.*\(q)*").limit(50).execute().value
        let byFilm: [ItemOwnerRow] = try await client.from("collection_items")
            .select("collections!inner(owner_id), media!inner(title)")
            .eq("collections.is_public", value: true)
            .or("title.ilike.*\(q)*,genres.ilike.*\(q)*", referencedTable: "media")
            .limit(200).execute().value
        var seen = Set<UUID>()
        return (direct.map(\.ownerID) + byFilm.map(\.collections.ownerID)).filter { $0 != myID && seen.insert($0).inserted }
    }

    // MARK: Профиль целиком

    struct MediaRow: Decodable {
        let title: String
        let year: String?
        let posterPath: String?
        let runtime: Int?
        let genres: String?
        enum CodingKeys: String, CodingKey { case title, year, runtime, genres, posterPath = "poster_path" }
    }

    struct ItemRow: Decodable {
        let id: UUID
        let mediaType: String
        let tmdbID: Int
        let addedAt: Date
        let position: Int
        let media: MediaRow
        /// Нет до миграции 0016.
        let addedBy: UUID?
        enum CodingKeys: String, CodingKey {
            case id, position, media
            case mediaType = "media_type", tmdbID = "tmdb_id", addedAt = "added_at", addedBy = "added_by"
        }
    }

    struct CollectionRow: Decodable {
        let id: UUID
        let ownerID: UUID
        let isPublic: Bool
        let isWatchLater: Bool
        let isWatched: Bool
        let title: String
        let details: String
        let coverPosterPath: String?
        let themeID: String
        let pinPosition: Int
        let createdAt: Date
        let items: [ItemRow]
        enum CodingKeys: String, CodingKey {
            case id, title, details, items = "collection_items"
            case ownerID = "owner_id", isPublic = "is_public"
            case isWatchLater = "is_watch_later", isWatched = "is_watched"
            case coverPosterPath = "cover_poster_path", themeID = "theme_id"
            case pinPosition = "pin_position", createdAt = "created_at"
        }
    }

    private struct RatingRow: Decodable {
        let mediaType: String
        let tmdbID: Int
        let rating: Int
        let createdAt: Date
        let media: MediaRow
        enum CodingKeys: String, CodingKey {
            case rating, media
            case mediaType = "media_type", tmdbID = "tmdb_id", createdAt = "created_at"
        }
    }

    private struct ReviewRow: Decodable {
        let id: UUID
        let mediaType: String
        let tmdbID: Int
        let body: String
        enum CodingKeys: String, CodingKey { case id, body, mediaType = "media_type", tmdbID = "tmdb_id" }
    }

    private struct FollowRow: Decodable {
        let followerID: UUID
        let followeeID: UUID
        enum CodingKeys: String, CodingKey { case followerID = "follower_id", followeeID = "followee_id" }
    }

    /// Копирует чужой профиль в локальную базу. Повторы чаще чем раз в 30 секунд пропускаются.
    @discardableResult
    func sync(userID: UUID) async throws -> UserAccount? {
        if userID == myID { return user(userID) }
        if let last = lastSync[userID], Date().timeIntervalSince(last) < 30 { return user(userID) }
        let profile: CloudProfile = try await client.from("profiles").select().eq("id", value: userID).single()
            .execute().value
        let collections: [CollectionRow] = try await client.from("collections")
            .select(Self.collectionSelect).eq("owner_id", value: userID).eq("is_public", value: true).execute().value
        let ratings: [RatingRow] = try await client.from("ratings")
            .select("media_type, tmdb_id, rating, created_at, media(title, year, poster_path, runtime, genres)")
            .eq("user_id", value: userID).execute().value
        let reviews: [ReviewRow] = try await client.from("reviews").select("id, media_type, tmdb_id, body")
            .eq("author_id", value: userID).execute().value
        let follows: [FollowRow] = try await client.from("follows").select("follower_id, followee_id")
            .or("follower_id.eq.\(userID.uuidString),followee_id.eq.\(userID.uuidString)").execute().value
        let avatar: Data? = if let path = profile.avatarPath {
            try? await client.storage.from("avatars").download(path: path)
        } else { nil }

        let account = upsert(profile)
        if profile.avatarPath == nil { account.avatarData = nil } else if let avatar { account.avatarData = avatar }
        apply(collections, to: account)
        await mirrorCoauthored(by: userID)
        await applyCoauthors(collections.map(\.id))
        apply(ratings, reviews: reviews, to: account)
        try await mirrorProfiles(Set(follows.flatMap { [$0.followerID, $0.followeeID] }))
        replaceFollows(follows, where: { $0.followerID == userID || $0.followeeID == userID })
        try context.save()
        lastSync[userID] = .now
        revision += 1
        return account
    }

    /// Растёт при каждой моей подписке и отписке: ответ, запрошенный до неё, не должен её отменить.
    @ObservationIgnored var followWrites = 0

    /// Мои подписки и подписчики с сервера. `allProfiles` — заодно обновить имена и аватарки всех в списках,
    /// иначе профили грузятся только для тех, кого на устройстве ещё нет.
    func syncMyFollows(me: UUID, allProfiles: Bool = true) async {
        let writes = followWrites
        do {
            let follows: [FollowRow] = try await client.from("follows").select("follower_id, followee_id")
                .or("follower_id.eq.\(me.uuidString),followee_id.eq.\(me.uuidString)").execute().value
            var others = Set(follows.flatMap { [$0.followerID, $0.followeeID] })
            others.remove(me)
            if !allProfiles { others = others.filter { user($0) == nil } }
            try await mirrorProfiles(others)
            guard writes == followWrites else { return }
            let changed = replaceFollows(follows, where: { $0.followerID == me || $0.followeeID == me })
            guard changed || allProfiles else { return }
            try context.save()
            revision += 1
        } catch {
            // Нет сети: остаются прежние подписки.
        }
    }

    /// То же, но после уже отправляемых на сервер изменений.
    func refreshMyFollows(me: UUID, allProfiles: Bool) async {
        await enqueue { [self] in await syncMyFollows(me: me, allProfiles: allProfiles) }.value
    }

    // MARK: Подборки: свои и сохранённые

    @ObservationIgnored private var queueTail: Task<Void, Never>?

    /// Серверные операции с подборками идут строго по очереди: запись не обгоняет чтение и наоборот.
    @discardableResult
    func enqueue(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = queueTail
        let task = Task { @MainActor in
            await previous?.value
            await operation()
        }
        queueTail = task
        return task
    }

    struct MirrorResult {
        /// Подборки, которые есть на сервере.
        var serverIDs: Set<UUID> = []
        /// Личные списки («Watch later», «Watched»), которые на устройстве получили серверный id: их фильмы
        /// нужно отправить обратно, чтобы на сервере остались и серверные, и локальные.
        var adopted: [UUID] = []
        /// Серверное состояние обновлённых подборок — для отправки только разницы.
        var bases: [UUID: CollectionSyncBase] = [:]
        /// Подборки, где меня больше нет среди соавторов.
        var lost: Set<UUID> = []
    }

    static func base(_ row: CollectionRow, pin: Int) -> CollectionSyncBase {
        CollectionSyncBase(
            title: row.title, details: row.details, isPublic: row.isPublic, cover: row.coverPosterPath,
            themeID: row.themeID, pin: pin,
            items: Dictionary(row.items.map { ($0.id, $0.position) }, uniquingKeysWith: { a, _ in a }))
    }

    /// На сервере может оказаться несколько «Watch later» и «Watched» (раньше каждая новая установка создавала свои).
    /// Берём по одному списку каждого вида, самый наполненный; остальные не трогаем, но и не подставляем на устройство:
    /// иначе фильмы из одного списка отправлялись в другой и сервер отклонял повтор.
    nonisolated static func duplicateSystemIDs(
        _ rows: [(id: UUID, isWatchLater: Bool, isWatched: Bool, count: Int)]
    ) -> Set<UUID> {
        var result: Set<UUID> = []
        for group in [rows.filter(\.isWatchLater), rows.filter(\.isWatched)] {
            let ordered = group.sorted { $0.count != $1.count ? $0.count > $1.count : $0.id.uuidString < $1.id.uuidString }
            result.formUnion(ordered.dropFirst().map(\.id))
        }
        return result
    }

    private static let collectionSelect =
        "*, collection_items(*, media(title, year, poster_path, runtime, genres))"

    func collection(id: UUID) -> MovieCollection? {
        (try? context.fetch(FetchDescriptor<MovieCollection>(predicate: #Predicate { $0.id == id })))?.first
    }

    /// Мои подборки с сервера → локальная копия. `protecting` — подборки с ещё не отправленными правками:
    /// их не трогаем (id берётся после загрузки, чтобы учесть правки, сделанные за время запроса).
    func mirrorMyCollections(me: UserAccount, protecting: () -> Set<UUID>) async throws -> MirrorResult {
        let rows: [CollectionRow] = try await client.from("collections").select(Self.collectionSelect)
            .eq("owner_id", value: me.id).execute().value
        let protected = protecting()
        var result = MirrorResult(serverIDs: Set(rows.map(\.id)))
        // Удалённые на сервере (с другого устройства или из веба).
        for old in Array(me.collections)
        where !old.isSystem && old.editorialKey.isEmpty && !result.serverIDs.contains(old.id) && !protected.contains(old.id) {
            SocialCleanup.removeData(ofCollection: old.id, in: context)
            context.delete(old)
        }
        let duplicates = Self.duplicateSystemIDs(
            rows.map { (id: $0.id, isWatchLater: $0.isWatchLater, isWatched: $0.isWatched, count: $0.items.count) })
        for row in rows where !protected.contains(row.id) && !duplicates.contains(row.id) {
            var local = collection(id: row.id)
            var merge = false
            if local == nil, row.isWatchLater || row.isWatched,
                let system = me.collections.first(where: { row.isWatchLater ? $0.isWatchLater : $0.isWatched })
            {
                system.id = row.id
                local = system
                merge = true
                result.adopted.append(row.id)
            }
            upsert(row, owner: me, existing: local, merge: merge)
            result.bases[row.id] = Self.base(row, pin: row.pinPosition)
        }
        await applyCoauthors(rows.map(\.id))
        try context.save()
        revision += 1
        return result
    }

    private struct SavedRow: Decodable {
        let collectionID: UUID
        let savedAt: Date
        enum CodingKeys: String, CodingKey { case collectionID = "collection_id", savedAt = "saved_at" }
    }

    /// До миграции 0016: сохранённая подборка — ссылка на актуальное содержимое владельца. Редакционные подборки приложения
    /// живут только на устройстве и не затрагиваются.
    func syncSavedReferences(me: UUID) async {
        do {
            let saved: [SavedRow] = try await client.from("saved_collections").select("collection_id, saved_at")
                .eq("user_id", value: me).execute().value
            let ids = saved.map(\.collectionID)
            let rows: [CollectionRow] = ids.isEmpty ? [] : try await client.from("collections")
                .select(Self.collectionSelect).in("id", values: ids).execute().value
            try await mirrorProfiles(Set(rows.map(\.ownerID)))

            let visible = Set(rows.map(\.id))
            for row in rows where row.ownerID != me {
                let existing = collection(id: row.id)
                guard let owner = user(row.ownerID), !(existing.map(isSharedWithMe) ?? false) else { continue }
                upsert(row, owner: owner, existing: existing, merge: false)
            }
            // Закрытые или удалённые владельцем: копия на устройстве больше не нужна.
            for id in ids where !visible.contains(id) {
                if let stale = collection(id: id), stale.owner?.id != me, stale.editorialKey.isEmpty {
                    context.delete(stale)
                }
            }
            let mine = (try? context.fetch(FetchDescriptor<SavedCollection>(predicate: #Predicate { $0.userID == me }))) ?? []
            let onServer = Set(ids)
            for row in mine where !onServer.contains(row.collectionID) {
                if collection(id: row.collectionID)?.editorialKey.isEmpty == false { continue }
                context.delete(row)
            }
            let have = Set(mine.map(\.collectionID))
            for entry in saved where !have.contains(entry.collectionID) {
                let row = SavedCollection(userID: me, collectionID: entry.collectionID)
                row.savedAt = entry.savedAt
                context.insert(row)
            }
            try context.save()
            revision += 1
        } catch {
            // Нет сети: остаётся то, что уже на устройстве.
        }
    }

    // MARK: Подборки сообщества

    private struct RankedRow: Decodable {
        struct Count: Decodable { let count: Int }
        let id: UUID
        let likes: [Count]
        let items: [Count]
        enum CodingKeys: String, CodingKey {
            case id, likes = "collection_likes", items = "collection_items"
        }
    }

    private struct TrendingRow: Decodable {
        let id: UUID
        let likes: Int
        let saves: Int
    }

    private struct TrendingParams: Encodable {
        let limit: Int
        let offset: Int
        enum CodingKeys: String, CodingKey { case limit = "p_limit", offset = "p_offset" }
    }

    /// Открытые непустые подборки всей сети по лайкам и сохранениям (функция `trending_collections`, до 500).
    /// Пока миграция 0013 не выполнена — прежний порядок по лайкам.
    func popularCollections() async throws -> [(id: UUID, likes: Int)] {
        do {
            var result: [(id: UUID, likes: Int)] = []
            for offset in stride(from: 0, to: 500, by: 100) {
                let rows: [TrendingRow] = try await client.rpc(
                    "trending_collections", params: TrendingParams(limit: 100, offset: offset)
                ).execute().value
                result += rows.map { (id: $0.id, likes: $0.likes) }
                if rows.count < 100 { break }
            }
            return result
        } catch {
            return try await likedCollections()
        }
    }

    /// Рейтинг только по лайкам, по 1000 последних подборок.
    private func likedCollections() async throws -> [(id: UUID, likes: Int)] {
        let rows: [RankedRow] = try await client.from("collections")
            .select("id, collection_likes(count), collection_items(count)")
            .eq("is_public", value: true).eq("is_watch_later", value: false).eq("is_watched", value: false)
            .order("created_at", ascending: false).limit(1000).execute().value
        return rows.filter { ($0.items.first?.count ?? 0) > 0 }
            .map { (id: $0.id, likes: $0.likes.first?.count ?? 0) }
            .enumerated()
            .sorted { $0.element.likes != $1.element.likes ? $0.element.likes > $1.element.likes : $0.offset < $1.offset }
            .map(\.element)
    }

    /// Скачивает подборки вместе с авторами в локальную копию. Свои не трогаем: там могут быть неотправленные правки.
    func mirrorCollections(_ ids: [UUID]) async throws {
        var failure: Error?
        await enqueue { [self] in
            do {
                let rows: [CollectionRow] = try await client.from("collections")
                    .select(Self.collectionSelect).in("id", values: ids).execute().value
                try await mirrorProfiles(Set(rows.map(\.ownerID)))
                for row in rows where row.ownerID != myID {
                    let existing = collection(id: row.id)
                    guard let owner = user(row.ownerID), !(existing.map(isSharedWithMe) ?? false) else { continue }
                    upsert(row, owner: owner, existing: existing, merge: false)
                }
                await applyCoauthors(rows.map(\.id))
                try context.save()
                revision += 1
            } catch { failure = error }
        }.value
        if let failure { throw failure }
    }

    func collectionRows(_ ids: [UUID]) async throws -> [CollectionRow] {
        try await client.from("collections").select(Self.collectionSelect).in("id", values: ids).execute().value
    }

    /// Чужие подборки по id вместе с авторами; общие со мной обновляются своей синхронизацией.
    func mirrorOthers(_ ids: [UUID], publicOnly: Bool) async throws {
        guard !ids.isEmpty else { return }
        let rows = try await collectionRows(ids).filter { $0.ownerID != myID && (!publicOnly || $0.isPublic) }
        try await mirrorProfiles(Set(rows.map(\.ownerID)))
        for row in rows {
            let existing = collection(id: row.id)
            guard let owner = user(row.ownerID), !(existing.map(isSharedWithMe) ?? false) else { continue }
            upsert(row, owner: owner, existing: existing, merge: false)
        }
        await applyCoauthors(rows.map(\.id))
    }

    // MARK: Внутреннее

    func user(_ id: UUID) -> UserAccount? {
        (try? context.fetch(FetchDescriptor<UserAccount>(predicate: #Predicate { $0.id == id })))?.first
    }

    /// Профили с аватарками — для списков подписок, авторов отзывов и подборок.
    func mirrorProfiles(_ ids: Set<UUID>) async throws {
        let wanted = Array(ids.filter { $0 != myID })
        var avatars: [(UUID, String)] = []
        for start in stride(from: 0, to: wanted.count, by: 100) {
            let chunk = Array(wanted[start..<min(start + 100, wanted.count)])
            let profiles: [CloudProfile] = try await client.from("profiles").select().in("id", values: chunk)
                .execute().value
            for profile in profiles {
                let account = upsert(profile)
                if let path = profile.avatarPath {
                    if account.avatarData == nil { avatars.append((profile.id, path)) }
                } else if account.avatarData != nil {
                    account.avatarData = nil
                }
            }
        }
        await downloadAvatars(avatars)
    }

    private func downloadAvatars(_ avatars: [(UUID, String)]) async {
        let client = client
        await withTaskGroup(of: (UUID, Data?).self) { group in
            for (id, path) in avatars {
                group.addTask { (id, try? await client.storage.from("avatars").download(path: path)) }
            }
            for await (id, data) in group {
                if let data { user(id)?.avatarData = data }
            }
        }
    }

    private func upsert(_ profile: CloudProfile) -> UserAccount {
        let name = profile.username.lowercased()
        let account: UserAccount
        if let existing = user(profile.id) {
            account = existing
        } else {
            // Никнейм на устройстве уникален: старый тёзка уступает имя.
            let clash = (try? context.fetch(FetchDescriptor<UserAccount>(predicate: #Predicate { $0.username == name })))?.first
            if let clash { clash.username = "\(name)_\(clash.id.uuidString.prefix(4).lowercased())" }
            account = UserAccount(username: name)
            account.id = profile.id
            context.insert(account)
        }
        account.username = name
        account.displayName = profile.displayName
        account.bio = profile.bio
        account.isProfilePrivate = profile.isPrivate
        account.favoritesThemeID = profile.favoritesThemeID
        if let type = profile.bannerMediaType, let tmdb = profile.bannerTmdbID {
            account.bannerMovieID = type == "tv" ? -tmdb : tmdb
        } else {
            account.bannerMovieID = 0
        }
        account.bannerBackdrop = profile.bannerBackdrop
        account.bannerPoster = profile.bannerPoster
        account.bannerTitle = profile.bannerTitle
        return account
    }

    private static func movie(type: String, tmdbID: Int, _ m: MediaRow) -> Movie {
        let genres = (m.genres ?? "").split(separator: "|").map { Movie.Genre(id: 0, name: String($0)) }
        return Movie(
            id: type == "tv" ? -tmdbID : tmdbID, title: m.title, overview: nil, posterPath: m.posterPath,
            backdropPath: nil, releaseDate: m.year, voteAverage: nil, runtime: m.runtime,
            genres: genres.isEmpty ? nil : genres)
    }

    private func apply(_ rows: [CollectionRow], to account: UserAccount) {
        let keep = Set(rows.map(\.id))
        for old in account.collections
        where !old.isSystem && !old.isCopy && !keep.contains(old.id) && !isSharedWithMe(old) {
            SocialCleanup.removeData(ofCollection: old.id, in: context)
            context.delete(old)
        }
        for row in rows {
            let id = row.id
            let found = (try? context.fetch(FetchDescriptor<MovieCollection>(predicate: #Predicate { $0.id == id })))?.first
            if let found, isSharedWithMe(found) { continue }  // обновляется своей синхронизацией
            upsert(row, owner: account, existing: found, merge: false)
        }
    }

    /// Создаёт или обновляет локальную копию подборки. `merge`: серверные фильмы добавляются к локальным,
    /// а локальные, которых нет на сервере, остаются (первое совпадение личных списков).
    func upsert(_ row: CollectionRow, owner: UserAccount, existing: MovieCollection?, merge: Bool) {
        let collection: MovieCollection
        if let existing {
            collection = existing
        } else {
            collection = MovieCollection(title: row.title, details: row.details, isPublic: row.isPublic)
            collection.id = row.id
            context.insert(collection)
            collection.owner = owner
        }
        collection.title = row.title
        collection.details = row.details
        collection.isPublic = row.isPublic
        collection.isWatchLater = row.isWatchLater
        collection.isWatched = row.isWatched
        collection.coverPosterPath = row.coverPosterPath
        collection.themeID = row.themeID
        collection.pinPosition = row.pinPosition
        collection.createdAt = collection.isSystem ? .distantPast : row.createdAt
        let byID = Dictionary(collection.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if !merge {
            let wanted = Set(row.items.map(\.id))
            for item in collection.items where !wanted.contains(item.id) { context.delete(item) }
        }
        let haveMovies = Set(collection.items.map(\.movieID))
        for entry in row.items {
            if let item = byID[entry.id] {
                item.position = entry.position
                item.addedByID = entry.addedBy?.uuidString ?? ""
                continue
            }
            let movie = Self.movie(type: entry.mediaType, tmdbID: entry.tmdbID, entry.media)
            if merge, haveMovies.contains(movie.id) { continue }
            let item = CollectionItem(movie: movie)
            item.id = entry.id
            item.addedAt = entry.addedAt
            item.position = entry.position
            item.addedByID = entry.addedBy?.uuidString ?? ""
            context.insert(item)
            item.collection = collection
        }
    }

    /// Оценки и отзывы с сервера → локальные `Review`. Существующие обновляются на месте (id не меняется),
    /// `keeping` — фильмы с ещё не отправленными правками: их не трогаем.
    private func apply(_ ratings: [RatingRow], reviews: [ReviewRow], to account: UserAccount, keeping: Set<Int> = []) {
        let texts = Dictionary(reviews.map { ("\($0.mediaType)-\($0.tmdbID)", $0) }, uniquingKeysWith: { a, _ in a })
        var onServer = Set<Int>()
        for row in ratings {
            let movie = Self.movie(type: row.mediaType, tmdbID: row.tmdbID, row.media)
            onServer.insert(movie.id)
            guard !keeping.contains(movie.id) else { continue }
            let written = texts["\(row.mediaType)-\(row.tmdbID)"]
            if let existing = account.reviews.first(where: { $0.movieID == movie.id }) {
                existing.rating = row.rating
                existing.text = written?.body ?? ""
                if let written { existing.id = written.id }
            } else {
                let review = Review(movie: movie, rating: row.rating, text: written?.body ?? "")
                if let written { review.id = written.id }
                review.createdAt = row.createdAt
                review.updatedAt = row.createdAt
                context.insert(review)
                review.author = account
            }
        }
        for old in Array(account.reviews) where !onServer.contains(old.movieID) && !keeping.contains(old.movieID) {
            context.delete(old)
        }
    }

    /// Мои оценки и отзывы с сервера (после входа и с другого устройства).
    func syncMyReviews(me: UserAccount, keeping: Set<Int>) async {
        do {
            let ratings: [RatingRow] = try await client.from("ratings")
                .select("media_type, tmdb_id, rating, created_at, media(title, year, poster_path, runtime, genres)")
                .eq("user_id", value: me.id).execute().value
            let reviews: [ReviewRow] = try await client.from("reviews").select("id, media_type, tmdb_id, body")
                .eq("author_id", value: me.id).execute().value
            apply(ratings, reviews: reviews, to: me, keeping: keeping)
            try context.save()
            revision += 1
        } catch {
            // Нет сети: остаётся то, что на устройстве.
        }
    }

    private struct MovieReviewRow: Decodable {
        let id: UUID
        let authorID: UUID
        let body: String
        let createdAt: Date
        let media: MediaRow
        enum CodingKeys: String, CodingKey { case id, body, media, authorID = "author_id", createdAt = "created_at" }
    }

    private struct UserRating: Decodable {
        let userID: UUID
        let rating: Int
        enum CodingKeys: String, CodingKey { case userID = "user_id", rating }
    }

    /// Отзывы других людей о фильме: копируются на устройство вместе с авторами (для страницы фильма).
    func mirrorReviews(mediaType: String, tmdbID: Int) async throws {
        let rows: [MovieReviewRow] = try await client.from("reviews")
            .select("id, author_id, body, created_at, media(title, year, poster_path, runtime, genres)")
            .eq("media_type", value: mediaType).eq("tmdb_id", value: tmdbID).order("created_at", ascending: false)
            .limit(50).execute().value
        let others = rows.filter { $0.authorID != myID }
        guard !others.isEmpty else { return }
        let authors = Set(others.map(\.authorID))
        let ratings: [UserRating] = try await client.from("ratings").select("user_id, rating")
            .eq("media_type", value: mediaType).eq("tmdb_id", value: tmdbID)
            .in("user_id", values: Array(authors)).execute().value
        let stars = Dictionary(ratings.map { ($0.userID, $0.rating) }, uniquingKeysWith: { a, _ in a })
        try await mirrorProfiles(authors)
        for row in others {
            guard let account = user(row.authorID), let rating = stars[row.authorID] else { continue }
            let movie = Self.movie(type: mediaType, tmdbID: tmdbID, row.media)
            if let existing = account.reviews.first(where: { $0.movieID == movie.id }) {
                existing.rating = rating
                existing.text = row.body
                existing.id = row.id
            } else {
                let review = Review(movie: movie, rating: rating, text: row.body)
                review.id = row.id
                review.createdAt = row.createdAt
                review.updatedAt = row.createdAt
                context.insert(review)
                review.author = account
            }
        }
        try context.save()
        revision += 1
    }

    /// Меняет только разницу: у оставшихся подписок сохраняется дата, и списки не перемешиваются.
    @discardableResult
    private func replaceFollows(_ rows: [FollowRow], where affected: (Follow) -> Bool) -> Bool {
        let local = (try? context.fetch(FetchDescriptor<Follow>())) ?? []
        var missing = Set(rows.map { [$0.followerID, $0.followeeID] })
        var changed = false
        for follow in local where affected(follow) {
            if missing.remove([follow.followerID, follow.followeeID]) == nil {
                context.delete(follow)
                changed = true
            }
        }
        for pair in missing {
            context.insert(Follow(followerID: pair[0], followeeID: pair[1]))
            changed = true
        }
        return changed
    }
}
