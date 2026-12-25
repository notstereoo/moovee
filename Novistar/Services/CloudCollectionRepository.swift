import Foundation
import Supabase

/// Что ещё не отправлено на сервер: переживает перезапуск приложения и работу без сети.
/// Хранится отдельно для каждого аккаунта.
final class CollectionSyncState {
    private let defaults: UserDefaults
    private let userID: UUID

    init(defaults: UserDefaults, userID: UUID) {
        self.defaults = defaults
        self.userID = userID
    }

    private func key(_ name: String) -> String { "sync.collections.\(name).\(userID.uuidString)" }

    private func ids(_ name: String) -> Set<UUID> {
        Set((defaults.stringArray(forKey: key(name)) ?? []).compactMap(UUID.init(uuidString:)))
    }

    private func setIDs(_ value: Set<UUID>, _ name: String) {
        defaults.set(value.map(\.uuidString), forKey: key(name))
    }

    /// Подборки, чьё локальное состояние нужно целиком отправить на сервер.
    var dirty: Set<UUID> {
        get { ids("dirty") }
        set { setIDs(newValue, "dirty") }
    }

    /// Удалённые на устройстве подборки, которые ещё не удалены на сервере.
    var deleted: Set<UUID> {
        get { ids("deleted") }
        set { setIDs(newValue, "deleted") }
    }

    func base(_ id: UUID) -> CollectionSyncBase? {
        defaults.data(forKey: key("base.\(id.uuidString)"))
            .flatMap { try? JSONDecoder().decode(CollectionSyncBase.self, from: $0) }
    }

    func setBase(_ base: CollectionSyncBase?, _ id: UUID) {
        defaults.set(base.flatMap { try? JSONEncoder().encode($0) }, forKey: key("base.\(id.uuidString)"))
    }

    /// Прежние локальные подборки уже поставлены в очередь на выгрузку.
    var migrated: Bool {
        get { defaults.bool(forKey: key("migrated")) }
        set { defaults.set(newValue, forKey: key("migrated")) }
    }
}

/// Подборки в Supabase. Экраны работают с локальной базой (SwiftData), которая здесь — кэш:
/// каждое изменение применяется сразу и помечает подборку «неотправленной»; фоновая очередь отправляет её
/// целиком (подборка + разница по фильмам). Чужие изменения подтягиваются при входе, при возврате в приложение
/// и при открытии вкладки «Подборки»: сервер — источник правды, кроме подборок с неотправленными правками.
/// Редакционные подборки приложения (`editorialKey`) остаются локальными.
@MainActor @Observable
final class CloudCollectionRepository: CollectionRepository {
    @ObservationIgnored private let client: SupabaseClient
    @ObservationIgnored private let local: LocalCollectionRepository
    @ObservationIgnored private let directory: RemoteDirectory
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var lastRefresh: Date?

    init(client: SupabaseClient, local: LocalCollectionRepository, directory: RemoteDirectory, defaults: UserDefaults = .standard) {
        self.client = client
        self.local = local
        self.directory = directory
        self.defaults = defaults
    }

    var revision: Int { local.revision + directory.revision }

    private func state(_ userID: UUID) -> CollectionSyncState { CollectionSyncState(defaults: defaults, userID: userID) }

    // MARK: Чтение (локальный кэш)

    func collections(ownedBy user: UserAccount) -> [MovieCollection] { local.collections(ownedBy: user) }
    func editorialCollections(series: Bool) -> [MovieCollection] { local.editorialCollections(series: series) }
    func isMovieSaved(_ movieID: Int, by user: UserAccount) -> Bool { local.isMovieSaved(movieID, by: user) }
    func existingWatchLater(of user: UserAccount) -> MovieCollection? { local.existingWatchLater(of: user) }
    func publicCollections(excluding user: UserAccount?) -> [MovieCollection] { local.publicCollections(excluding: user) }
    func ensureSystemCollections(for user: UserAccount) { local.createSystemCollections(for: user) }

    func watchLater(of user: UserAccount) -> MovieCollection {
        let existed = local.existingWatchLater(of: user) != nil
        let c = local.watchLater(of: user)
        if !existed { markDirty(c, user) }
        return c
    }

    func existingWatched(of user: UserAccount) -> MovieCollection? { local.existingWatched(of: user) }

    func watched(of user: UserAccount) -> MovieCollection {
        let existed = local.existingWatched(of: user) != nil
        let c = local.watched(of: user)
        if !existed { markDirty(c, user) }
        return c
    }

    // MARK: Изменения

    func create(title: String, details: String, isPublic: Bool, as user: UserAccount) throws -> MovieCollection {
        let c = try local.create(title: title, details: details, isPublic: isPublic, as: user)
        markDirty(c, user)
        return c
    }

    func update(_ c: MovieCollection, title: String, details: String, isPublic: Bool, as user: UserAccount) throws {
        try local.update(c, title: title, details: details, isPublic: isPublic, as: user)
        markDirty(c, user)
    }

    func delete(_ c: MovieCollection, as user: UserAccount) throws {
        let id = c.id, synced = isSyncable(c, user)
        try local.delete(c, as: user)
        guard synced else { return }
        let st = state(user.id)
        st.dirty.remove(id)
        st.deleted.insert(id)
        directory.enqueue { [self] in await pushDeletion(id, userID: user.id) }
    }

    func add(_ movie: Movie, to c: MovieCollection, as user: UserAccount) throws {
        try local.add(movie, to: c, as: user)
        markDirty(c, user)
        if !c.isSystem { markDirty(local.watchLater(of: user), user) }
    }

    func remove(movieID: Int, from c: MovieCollection, as user: UserAccount) throws {
        // Удаление из «Saved» затрагивает и другие подборки: запоминаем их до изменения.
        let others = c.isWatchLater
            ? local.collections(ownedBy: user).filter { $0.items.contains { $0.movieID == movieID } } : []
        try local.remove(movieID: movieID, from: c, as: user)
        for changed in [c] + others { markDirty(changed, user) }
    }

    func setCover(of c: MovieCollection, movieID: Int, as user: UserAccount) throws {
        try local.setCover(of: c, movieID: movieID, as: user)
        markDirty(c, user)
    }

    func setTheme(_ themeID: String, of c: MovieCollection, as user: UserAccount) throws {
        try local.setTheme(themeID, of: c, as: user)
        markDirty(c, user)
    }

    func moveItems(in c: MovieCollection, from source: IndexSet, to destination: Int, as user: UserAccount) throws {
        try local.moveItems(in: c, from: source, to: destination, as: user)
        markDirty(c, user)
    }

    func pin(_ c: MovieCollection, as user: UserAccount) throws {
        try trackingPins(of: user) { try local.pin(c, as: user) }
    }

    func unpin(_ c: MovieCollection, as user: UserAccount) throws {
        try trackingPins(of: user) { try local.unpin(c, as: user) }
    }

    func movePinned(from source: IndexSet, to destination: Int, as user: UserAccount) throws {
        try trackingPins(of: user) { try local.movePinned(from: source, to: destination, as: user) }
    }

    /// Закрепление меняет `pin_position` сразу у нескольких подборок: отправляем те, у кого изменилось.
    private func trackingPins(of user: UserAccount, _ change: () throws -> Void) throws {
        let before = Dictionary(local.collections(ownedBy: user).map { ($0.id, $0.pinPosition) }, uniquingKeysWith: { a, _ in a })
        try change()
        for c in local.collections(ownedBy: user) where before[c.id] != c.pinPosition { markDirty(c, user) }
    }

    // MARK: Синхронизация

    func preload(for user: UserAccount) async {
        await sync(user)
    }

    /// Не чаще раза в 20 секунд: вызывается при возврате в приложение и при открытии вкладки.
    func refresh(for user: UserAccount) async {
        if let last = lastRefresh, Date().timeIntervalSince(last) < 20 { return }
        await sync(user)
    }

    /// Без ограничения по частоте: после приглашений, выхода из соавторов и переключения синхронизации.
    func reload(for user: UserAccount) async {
        await sync(user)
    }

    private func sync(_ user: UserAccount) async {
        lastRefresh = .now
        await directory.enqueue { [self] in await runSync(user) }.value
    }

    private func runSync(_ user: UserAccount) async {
        let st = state(user.id)
        if !st.migrated {
            // Подборки, созданные до облака, есть только на устройстве: отправляем их все один раз.
            let own = Array(user.collections).filter { $0.editorialKey.isEmpty }
            st.dirty.formUnion(own.map(\.id))
            st.migrated = true
        }
        for id in st.deleted { await pushDeletion(id, userID: user.id) }
        // Личные списки отправляем только после чтения с сервера: там они уже могут быть, и новые были бы дублями.
        let system = Set(user.collections.filter(\.isSystem).map(\.id))
        for id in st.dirty where !system.contains(id) { await flush(id, userID: user.id) }
        do {
            let result = try await directory.mirrorMyCollections(me: user) { st.dirty.union(st.deleted) }
            // Личные списки, которые получили серверный id, и списки, которых на сервере ещё нет, отправляем.
            st.dirty.formUnion(result.adopted)
            for (id, base) in result.bases { st.setBase(base, id) }
            if let shared = try? await directory.mirrorSharedCollections(me: user, protecting: { st.dirty.union(st.deleted) }) {
                for (id, base) in shared.bases { st.setBase(base, id) }
                // Убрали из соавторов: неотправленные правки уже некуда слать.
                st.dirty.subtract(shared.lost)
            }
            let missing = Array(user.collections).filter {
                $0.isSystem && !result.serverIDs.contains($0.id) && !st.dirty.contains($0.id)
            }
            st.dirty.formUnion(missing.map(\.id))
            // Только после чтения с сервера: раньше здесь могло не быть ни подборок, ни самого «Saved».
            if local.backfillSaved(for: user) { st.dirty.insert(local.watchLater(of: user).id) }
            // Заодно отправляем личные списки, отложенные выше; у кого сменился id, `flush` просто пропустит.
            for id in st.dirty { await flush(id, userID: user.id) }
        } catch {
            // Нет сети: остаётся локальная копия, повторим при следующем обновлении.
        }
        await directory.syncSavedCollections(me: user.id)
    }

    private func isSyncable(_ c: MovieCollection, _ user: UserAccount) -> Bool {
        c.canEdit(user.id) && c.editorialKey.isEmpty
    }

    private func markDirty(_ c: MovieCollection, _ user: UserAccount) {
        guard isSyncable(c, user) else { return }
        let id = c.id, userID = user.id
        state(userID).dirty.insert(id)
        directory.enqueue { [self] in await flush(id, userID: userID) }
    }

    // MARK: Отправка

    private struct CollectionPush: Encodable {
        let id: UUID
        let ownerID: UUID
        let title: String
        let details: String
        let isPublic: Bool
        let coverPosterPath: String?
        let themeID: String
        let pinPosition: Int
        let isWatchLater: Bool
        let isWatched: Bool
        let createdAt: Date?

        enum CodingKeys: String, CodingKey {
            case id, title, details
            case ownerID = "owner_id", isPublic = "is_public", coverPosterPath = "cover_poster_path"
            case themeID = "theme_id", pinPosition = "pin_position"
            case isWatchLater = "is_watch_later", isWatched = "is_watched", createdAt = "created_at"
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .id)
            try c.encode(ownerID, forKey: .ownerID)
            try c.encode(title, forKey: .title)
            try c.encode(details, forKey: .details)
            try c.encode(isPublic, forKey: .isPublic)
            // null нужен явно: иначе снятая обложка не сотрётся на сервере.
            try c.encode(coverPosterPath, forKey: .coverPosterPath)
            try c.encode(themeID, forKey: .themeID)
            try c.encode(pinPosition, forKey: .pinPosition)
            try c.encode(isWatchLater, forKey: .isWatchLater)
            try c.encode(isWatched, forKey: .isWatched)
            try c.encodeIfPresent(createdAt, forKey: .createdAt)
        }
    }

    private struct ItemPush: Encodable {
        let id: UUID
        let collectionID: UUID
        let mediaType: String
        let tmdbID: Int
        let position: Int
        let addedAt: Date
        enum CodingKeys: String, CodingKey {
            case id, position
            case collectionID = "collection_id", mediaType = "media_type", tmdbID = "tmdb_id", addedAt = "added_at"
        }

        func at(_ position: Int) -> ItemPush {
            ItemPush(
                id: id, collectionID: collectionID, mediaType: mediaType, tmdbID: tmdbID, position: position,
                addedAt: addedAt)
        }
    }

    private struct ServerID: Decodable { let id: UUID }

    private struct RemoteItem: Decodable {
        let id: UUID
        let position: Int
        let mediaType: String
        let tmdbID: Int
        enum CodingKeys: String, CodingKey { case id, position, mediaType = "media_type", tmdbID = "tmdb_id" }
    }

    /// Отправляет только то, что изменилось здесь с последней сверки: свойства, новые и удалённые фильмы, порядок.
    /// Если не получилось, подборка остаётся «неотправленной» и уйдёт при следующей синхронизации.
    private func flush(_ id: UUID, userID: UUID) async {
        let st = state(userID)
        guard st.dirty.contains(id) else { return }  // уже отправлена более ранним вызовом
        st.dirty.remove(id)
        guard let c = local.collection(id: id), c.canEdit(userID), !st.deleted.contains(id) else { return }

        let isOwner = c.owner?.id == userID
        let shared = c.isShared
        var base = st.base(id)
        let pushed = CollectionSyncBase(
            title: c.title, details: c.details, isPublic: c.isPublic, cover: c.coverPosterPath, themeID: c.themeID,
            pin: c.pinPosition,
            items: Dictionary(c.items.map { ($0.id, $0.position) }, uniquingKeysWith: { a, _ in a }))
        let row = CollectionPush(
            id: id, ownerID: userID, title: c.title, details: c.details, isPublic: c.isPublic,
            coverPosterPath: c.coverPosterPath, themeID: c.themeID, pinPosition: c.pinPosition,
            isWatchLater: c.isWatchLater, isWatched: c.isWatched, createdAt: c.isSystem ? nil : c.createdAt)
        let items = c.items.map { item in
            (
                push: ItemPush(
                    id: item.id, collectionID: id, mediaType: item.movieID < 0 ? "tv" : "movie", tmdbID: abs(item.movieID),
                    position: item.position, addedAt: item.addedAt),
                media: MediaRow(Self.movie(item))
            )
        }
        let client = client
        do {
            if base != nil {
                let found: [ServerID] = try await client.from("collections").select("id").eq("id", value: id)
                    .execute().value
                if found.isEmpty {
                    // Удалена на другом устройстве: владелец создаёт её заново, соавтору слать некуда.
                    guard isOwner else { return }
                    base = nil
                }
            }
            if let changes = base.map({ Self.changes(from: $0, to: pushed, isOwner: isOwner) }) {
                if !changes.isEmpty {
                    try await client.from("collections").update(changes).eq("id", value: id).execute()
                }
            } else if isOwner {
                try await client.from("collections").upsert(row, onConflict: "id").execute()
            }
            // Закрепление соавтора хранится отдельно от подборки.
            if !isOwner, let base, base.pin != pushed.pin {
                try await client.from("collection_collaborators").update(["pin_position": pushed.pin])
                    .eq("collection_id", value: id).eq("user_id", value: userID).execute()
            }
            let remote: [RemoteItem] = try await client.from("collection_items")
                .select("id, position, media_type, tmdb_id").eq("collection_id", value: id).execute().value
            let plan = CollectionItemsPlan.make(
                local: items.map { .init(id: $0.push.id, title: "\($0.push.mediaType)-\($0.push.tmdbID)", position: $0.push.position) },
                remote: remote.map { .init(id: $0.id, title: "\($0.mediaType)-\($0.tmdbID)", position: $0.position) },
                base: base?.items, shared: shared)

            for chunk in plan.delete.chunked(100) {
                try await client.from("collection_items").delete().in("id", values: chunk).execute()
            }
            let byID = Dictionary(items.map { ($0.push.id, $0) }, uniquingKeysWith: { a, _ in a })
            let fresh = plan.insert.compactMap { entry in
                byID[entry.id].map { (push: $0.push.at(entry.position), media: $0.media) }
            }
            for chunk in fresh.chunked(100) {
                try await client.from("media").upsert(
                    chunk.map(\.media), onConflict: "media_type,tmdb_id", ignoreDuplicates: true
                ).execute()
                try await client.from("collection_items").insert(chunk.map(\.push)).execute()
            }
            for entry in plan.move {
                try await client.from("collection_items").update(["position": entry.position])
                    .eq("id", value: entry.id).execute()
            }
            st.setBase(pushed, id)
        } catch {
            NSLog("cloud collection push failed (system=%d): %@", c.isSystem ? 1 : 0, String(describing: error))
            st.dirty.insert(id)
            ToastCenter.shared.show(String(localized: "Could not save to the cloud. Check your connection."))
        }
    }

    /// Изменённые здесь свойства. Видимость и общее закрепление — только у владельца.
    private static func changes(from base: CollectionSyncBase, to new: CollectionSyncBase, isOwner: Bool) -> [String: AnyJSON] {
        var result: [String: AnyJSON] = [:]
        if base.title != new.title { result["title"] = .string(new.title) }
        if base.details != new.details { result["details"] = .string(new.details) }
        if base.cover != new.cover { result["cover_poster_path"] = new.cover.map { .string($0) } ?? .null }
        if base.themeID != new.themeID { result["theme_id"] = .string(new.themeID) }
        if isOwner, base.isPublic != new.isPublic { result["is_public"] = .bool(new.isPublic) }
        if isOwner, base.pin != new.pin { result["pin_position"] = .integer(new.pin) }
        return result
    }

    private func pushDeletion(_ id: UUID, userID: UUID) async {
        let st = state(userID)
        do {
            try await client.from("collections").delete().eq("id", value: id).execute()
            st.deleted.remove(id)
        } catch {
            ToastCenter.shared.show(String(localized: "Could not save to the cloud. Check your connection."))
        }
    }

    private static func movie(_ item: CollectionItem) -> Movie {
        let genres = item.genres.split(separator: "|").map { Movie.Genre(id: 0, name: String($0)) }
        return Movie(
            id: item.movieID, title: item.title, overview: nil, posterPath: item.posterPath, backdropPath: nil,
            releaseDate: item.year, voteAverage: item.rating, runtime: item.runtime, genres: genres.isEmpty ? nil : genres)
    }
}

extension Array {
    fileprivate func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
