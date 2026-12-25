import Foundation

/// Источник аккаунтов. Сейчас — локальный (SwiftData), позже — серверный (Sign in with Apple и т. п.).
@MainActor
protocol AuthProvider {
    func register(username: String, password: String) throws -> UserAccount
    func login(username: String, password: String) throws -> UserAccount
    func user(id: UUID) -> UserAccount?
    func updateBio(_ bio: String, for user: UserAccount) throws
    func setProfilePrivate(_ isPrivate: Bool, for user: UserAccount) throws
    func updateProfile(_ edit: ProfileEdit, for user: UserAccount) throws
    /// Личная палитра: свои цвета подборок (коды `RRGGBB-RRGGBB`).
    func setSavedThemes(_ codes: [String], for user: UserAccount) throws
    /// Удаляет аккаунт и все его данные; требует пароль.
    func deleteAccount(_ user: UserAccount, password: String) throws
    /// Облачный профиль → локальное представление (id совпадает с id в Supabase). Создаёт или обновляет.
    func adoptCloudProfile(_ profile: CloudProfile, avatar: Data?) throws -> UserAccount
    /// Стирает локальную копию облачного пользователя и его данных (без пароля: проверка уже прошла на сервере).
    func discardLocalCopy(of user: UserAccount)
}

/// Хранилище подборок. Каждая изменяющая операция проверяет, что `user` — владелец.
/// `revision` растёт после каждого успешного изменения — по нему ViewModel'и обновляют списки.
@MainActor
protocol CollectionRepository: AnyObject {
    var revision: Int { get }

    func collections(ownedBy user: UserAccount) -> [MovieCollection]
    /// Редакционные подборки Novistar: фильмы (`series == false`) или сериалы.
    func editorialCollections(series: Bool) -> [MovieCollection]
    /// Лежит ли фильм хотя бы в одной подборке пользователя.
    func isMovieSaved(_ movieID: Int, by user: UserAccount) -> Bool
    /// Личная подборка «Saved»; создаётся при первом обращении (из действий пользователя, не из `body`).
    func watchLater(of user: UserAccount) -> MovieCollection
    /// Те же подборки, но только если они уже есть — безопасно вызывать при построении экрана.
    func existingWatchLater(of user: UserAccount) -> MovieCollection?
    /// Личная подборка «Watched» (уже смотрел); создаётся при первом обращении.
    func watched(of user: UserAccount) -> MovieCollection
    func existingWatched(of user: UserAccount) -> MovieCollection?
    /// Создаёт системные подборки сразу после входа, чтобы экраны не создавали их на лету.
    func ensureSystemCollections(for user: UserAccount)
    /// Публичные подборки всех, кроме `user`.
    func publicCollections(excluding user: UserAccount?) -> [MovieCollection]

    func create(title: String, details: String, isPublic: Bool, as user: UserAccount) throws -> MovieCollection
    func update(_ c: MovieCollection, title: String, details: String, isPublic: Bool, as user: UserAccount) throws
    func delete(_ c: MovieCollection, as user: UserAccount) throws
    func add(_ movie: Movie, to c: MovieCollection, as user: UserAccount) throws
    func remove(movieID: Int, from c: MovieCollection, as user: UserAccount) throws
    func setCover(of c: MovieCollection, movieID: Int, as user: UserAccount) throws
    func setTheme(_ themeID: String, of c: MovieCollection, as user: UserAccount) throws
    /// Закрепляет подборку в профиле (не больше `CollectionRules.profileLimit`).
    func pin(_ c: MovieCollection, as user: UserAccount) throws
    func unpin(_ c: MovieCollection, as user: UserAccount) throws
    /// Меняет порядок закреплённых подборок.
    func movePinned(from source: IndexSet, to destination: Int, as user: UserAccount) throws
    /// Меняет порядок автора («Порядок автора» в подборке).
    func moveItems(in c: MovieCollection, from source: IndexSet, to destination: Int, as user: UserAccount) throws
    /// Облако: после входа выгружает прежние локальные подборки и подтягивает серверные. Локальным ничего не нужно.
    func preload(for user: UserAccount) async
    /// Облако: обновляет свои и сохранённые подборки (не чаще раза в несколько секунд).
    func refresh(for user: UserAccount) async
    /// Перечитать подборки с сервера без ограничения по частоте.
    func reload(for user: UserAccount) async
}

extension CollectionRepository {
    func preload(for user: UserAccount) async {}
    func refresh(for user: UserAccount) async {}
}

struct CommunityRating: Equatable {
    let average: Double
    let count: Int
}

enum ReviewRules {
    static let ratingRange = 1...10
    static let maxTextLength = 1000
}

enum FavoritesRules {
    static let limit = 10
}

/// Оценки и отзывы. Один отзыв на пару (автор, фильм): повторное сохранение обновляет существующий.
@MainActor
protocol ReviewRepository: AnyObject {
    var revision: Int { get }

    /// Отзывы о фильме, новые сверху.
    func reviews(forMovie id: Int) -> [Review]
    func reviews(by user: UserAccount) -> [Review]
    func review(by user: UserAccount, movieID: Int) -> Review?
    func communityRating(forMovie id: Int) -> CommunityRating?

    func save(movie: Movie, rating: Int, text: String, as user: UserAccount) throws -> Review
    func delete(_ review: Review, as user: UserAccount) throws
    /// Облако: свои оценки подгружаются после входа и отправляются, если не успели уйти.
    func preload(for user: UserAccount) async
    func refresh(for user: UserAccount) async
}

extension ReviewRepository {
    func preload(for user: UserAccount) async {}
    func refresh(for user: UserAccount) async {}
}

/// Любимые фильмы пользователя (топ с порядком и лимитом).
@MainActor
protocol FavoritesRepository: AnyObject {
    var revision: Int { get }

    func favorites(of user: UserAccount) -> [FavoriteMovie]
    func isFavorite(movieID: Int, of user: UserAccount) -> Bool

    func add(_ movie: Movie, as user: UserAccount) throws
    func remove(movieID: Int, as user: UserAccount) throws
    func move(from source: IndexSet, to destination: Int, as user: UserAccount) throws
    /// Загружает данные пользователя заранее (облачные репозитории); локальным ничего делать не нужно.
    func preload(for user: UserAccount) async
}

extension FavoritesRepository {
    func preload(for user: UserAccount) async {}
}

/// В каком списке человек лежит в избранном.
enum PersonRole: String, Hashable, Sendable {
    case actor, director

    /// Таблица в Supabase.
    var table: String { self == .actor ? "favorite_actors" : "favorite_directors" }
}

/// Любимые актёры, любимые режиссёры и подписки на людей.
@MainActor
protocol PeopleRepository: AnyObject {
    var revision: Int { get }

    /// Любимые люди пользователя в выбранном списке, новые сверху.
    func favoritePeople(of user: UserAccount, role: PersonRole) -> [PersonRef]
    func isFavorite(personID: Int, role: PersonRole, of user: UserAccount) -> Bool
    func isFollowing(personID: Int, of user: UserAccount) -> Bool
    /// Люди (актёры, режиссёры), на которых подписан пользователь; новые сверху.
    func followedPeople(of user: UserAccount) -> [PersonRef]
    func setFavorite(_ value: Bool, _ person: PersonRef, role: PersonRole, as user: UserAccount) throws
    /// Подписка на человека: основа для будущих уведомлений «вышел новый фильм».
    func setFollowing(_ value: Bool, _ person: PersonRef, as user: UserAccount) throws
    /// Ручная перестановка любимых людей выбранного списка (только своих).
    func moveFavoritePeople(role: PersonRole, from source: IndexSet, to destination: Int, as user: UserAccount) throws
    func preload(for user: UserAccount) async
}

extension PeopleRepository {
    func preload(for user: UserAccount) async {}

    // Короткие формы для актёров.
    func favoritePeople(of user: UserAccount) -> [PersonRef] { favoritePeople(of: user, role: .actor) }
    func isFavorite(personID: Int, of user: UserAccount) -> Bool { isFavorite(personID: personID, role: .actor, of: user) }
    func setFavorite(_ value: Bool, _ person: PersonRef, as user: UserAccount) throws {
        try setFavorite(value, person, role: .actor, as: user)
    }
}

enum ProfileRules {
    static let maxNameLength = 40
    static let maxBioLength = 160
}

enum ImageChange: Equatable {
    case keep
    case remove
    case set(Data)
}

/// Все редактируемые поля профиля одним пакетом.
struct ProfileEdit {
    var displayName: String
    var bio: String
    var isPrivate: Bool
    var avatar: ImageChange = .keep
    var poster: BannerChange = .keep
}

/// Кадр фильма или сериала вместо баннера профиля.
struct BannerChoice: Hashable, Sendable {
    let movieID: Int
    let title: String
    let backdropPath: String?
    let posterPath: String?

    /// Картинка для шапки профиля: широкий кадр, а если его нет — постер.
    var imagePath: String? { backdropPath ?? posterPath }
}

enum BannerChange: Equatable {
    case keep
    case remove
    case set(BannerChoice)
}

/// Подписки и сохранения подборок.
@MainActor
protocol SocialRepository: AnyObject {
    var revision: Int { get }

    // Подписки
    func isFollowing(_ follower: UserAccount, _ followee: UserAccount) -> Bool
    /// Друзья — взаимные подписки.
    func areFriends(_ a: UserAccount, _ b: UserAccount) -> Bool
    func followersCount(of user: UserAccount) -> Int
    func followingCount(of user: UserAccount) -> Int
    func followers(of user: UserAccount) -> [UserAccount]
    func following(of user: UserAccount) -> [UserAccount]
    func follow(_ followee: UserAccount, as user: UserAccount) throws
    func unfollow(_ followee: UserAccount, as user: UserAccount) throws

    // Сохранённые подборки
    /// Сколько пользователей сохранили подборку себе.
    func saveCount(of collection: MovieCollection) -> Int
    /// Сколько раз сохранили все подборки пользователя.
    func totalSaves(ofOwner user: UserAccount) -> Int
    func isSaved(_ collection: MovieCollection, by user: UserAccount) -> Bool
    func setSaved(_ saved: Bool, _ collection: MovieCollection, as user: UserAccount) throws
    /// Сохранённые подборки, которые пользователю по-прежнему разрешено видеть; новые сверху.
    func savedCollections(of user: UserAccount) -> [MovieCollection]
}

enum CollectionRules {
    static let savedThemesLimit = 12
    /// Сколько подборок и отзывов показывается прямо в профиле; остальные — на экране «все».
    static let profileLimit = 3
    /// Сколько фильмов можно положить в обычную подборку. «Saved» без ограничений.
    static let maxItems = 100
}

extension CollectionRepository {
    func reload(for user: UserAccount) async { await refresh(for: user) }
}
