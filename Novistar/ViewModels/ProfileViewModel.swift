import Foundation

@MainActor @Observable
final class ProfileViewModel {
    let user: UserAccount
    var errorMessage: String?
    private let collectionRepository: any CollectionRepository
    private let reviewRepository: any ReviewRepository
    private let favoritesRepository: any FavoritesRepository
    private let social: any SocialRepository
    private let people: any PeopleRepository
    private let session: AppSession
    private let posts: (any PostRepository)?
    /// Сумма лайков под постами автора; считается с сервера, пока не загружено — 0.
    private(set) var totalLikes = 0

    init(
        user: UserAccount, collections: any CollectionRepository, reviews: any ReviewRepository,
        favorites: any FavoritesRepository, social: any SocialRepository,
        people: any PeopleRepository, session: AppSession, posts: (any PostRepository)? = nil
    ) {
        self.posts = posts
        self.user = user
        self.collectionRepository = collections
        self.reviewRepository = reviews
        self.favoritesRepository = favorites
        self.social = social
        self.people = people
        self.session = session
    }

    var isMe: Bool { session.currentUser?.id == user.id }
    var isAvailable: Bool { user.modelContext != nil }
    /// Закрытый профиль чужого пользователя: показываем только имя, аватар и баннер.
    var isContentHidden: Bool { !user.isContentVisible(to: session.currentUser) }

    // MARK: Содержимое

    /// Для чужого профиля — только публичные подборки; для своего — все.
    var collections: [MovieCollection] {
        _ = collectionRepository.revision
        return user.collections(visibleTo: session.currentUser)
    }

    /// Подборки, показанные прямо в профиле: закреплённые автором или самые новые (не больше трёх).
    var featuredCollections: [MovieCollection] {
        _ = collectionRepository.revision
        return user.featuredCollections(visibleTo: session.currentUser)
    }

    /// «Watch later» — личная подборка, её видит только владелец профиля.
    var watchLater: MovieCollection? {
        _ = collectionRepository.revision
        guard isMe, let me = session.currentUser else { return nil }
        return collectionRepository.existingWatchLater(of: me)
    }

    /// «Watched» — тоже личная подборка владельца профиля.
    var watched: MovieCollection? {
        _ = collectionRepository.revision
        guard isMe, let me = session.currentUser else { return nil }
        return collectionRepository.existingWatched(of: me)
    }

    var hasMoreCollections: Bool { collections.count > featuredCollections.count }

    var favorites: [FavoriteMovie] {
        _ = favoritesRepository.revision
        return isContentHidden ? [] : favoritesRepository.favorites(of: user)
    }

    /// Любимые фильмы и сериалы по отдельности (в одном списке `favorites` они идут вместе).
    var favoriteMovies: [FavoriteMovie] { favorites.filter { $0.movieID > 0 } }
    var favoriteSeries: [FavoriteMovie] { favorites.filter { $0.movieID < 0 } }

    /// Любимые люди выбранного списка; в закрытом профиле скрыты.
    func favoritePeople(role: PersonRole) -> [PersonRef] {
        _ = people.revision
        return isContentHidden ? [] : people.favoritePeople(of: user, role: role)
    }

    /// Любимые актёры.
    var favoritePeople: [PersonRef] { favoritePeople(role: .actor) }
    var favoriteDirectors: [PersonRef] { favoritePeople(role: .director) }

    /// Цвет коллекции избранного: выбранный владельцем или стабильный по никнейму.
    var favoritesTheme: CollectionTheme {
        FavoritesTheme.theme(for: user)
    }

    func setFavoritesTheme(_ id: String) {
        perform { _ in try session.setFavoritesTheme(id) }
    }

    func moveFavoritePeople(role: PersonRole, from source: IndexSet, to destination: Int) {
        perform { try people.moveFavoritePeople(role: role, from: source, to: destination, as: $0) }
    }

    func removeFavoritePerson(_ person: PersonRef, role: PersonRole = .actor) {
        perform { try people.setFavorite(false, person, role: role, as: $0) }
    }

    var reviews: [Review] {
        _ = reviewRepository.revision
        return isContentHidden ? [] : reviewRepository.reviews(by: user)
    }

    /// Последние отзывы для профиля; остальные — на экране «все».
    var featuredReviews: [Review] { Array(reviews.prefix(CollectionRules.profileLimit)) }
    var hasMoreReviews: Bool { reviews.count > CollectionRules.profileLimit }

    /// Сохранённые подборки видны всем (в открытом профиле); чужие закрытые подборки зрителю не показываем.
    var savedCollections: [MovieCollection] {
        _ = social.revision
        _ = collectionRepository.revision
        guard !isContentHidden else { return [] }
        return social.savedCollections(of: user).filter { $0.isVisible(to: session.currentUser) }
    }



    // MARK: Соцсвязи

    var followersCount: Int {
        _ = social.revision
        return social.followersCount(of: user)
    }

    var followingCount: Int {
        _ = social.revision
        return social.followingCount(of: user)
    }

    /// Сколько раз сохранили подборки пользователя.
    var totalSaves: Int {
        _ = social.revision
        _ = collectionRepository.revision
        return social.totalSaves(ofOwner: user)
    }

    /// Загружает число лайков под всеми постами автора.
    func loadLikes() async {
        guard let posts, let viewer = session.currentUser, !isContentHidden else { return }
        if let list = try? await posts.posts(by: user.id, for: viewer) {
            totalLikes = list.reduce(0) { $0 + $1.likeCount }
        }
    }

    func saveCount(of collection: MovieCollection) -> Int {
        _ = social.revision
        return social.saveCount(of: collection)
    }

    var canFollow: Bool { !isMe && session.currentUser != nil }

    var isFollowing: Bool {
        _ = social.revision
        guard let me = session.currentUser, !isMe else { return false }
        return social.isFollowing(me, user)
    }

    /// Взаимная подписка.
    var isFriend: Bool {
        _ = social.revision
        guard let me = session.currentUser, !isMe else { return false }
        return social.areFriends(me, user)
    }

    func toggleFollow() {
        guard let me = session.currentUser, !isMe else { return }
        do {
            if social.isFollowing(me, user) {
                try social.unfollow(user, as: me)
            } else {
                try social.follow(user, as: me)
            }
        } catch { errorMessage = userMessage(for: error) }
    }

    // MARK: Сохранение чужих подборок

    /// Свои подборки сохранять не нужно — они уже в профиле.
    func canSave(_ c: MovieCollection) -> Bool {
        guard let me = session.currentUser else { return false }
        return c.owner?.id != me.id
    }

    func isSaved(_ c: MovieCollection) -> Bool {
        _ = social.revision
        guard let me = session.currentUser else { return false }
        return social.isSaved(c, by: me)
    }

    func toggleSave(_ c: MovieCollection) {
        guard let me = session.currentUser else { return }
        do { try social.setSaved(!social.isSaved(c, by: me), c, as: me) } catch {
            errorMessage = userMessage(for: error)
        }
    }

    // MARK: Закрепление подборок (только свои)

    /// Закреплённые, по порядку.
    var pinnedCollections: [MovieCollection] {
        _ = collectionRepository.revision
        return collections.filter { $0.pinPosition >= 0 }.sorted { $0.pinPosition < $1.pinPosition }
    }

    var unpinnedCollections: [MovieCollection] {
        _ = collectionRepository.revision
        return collections.filter { $0.pinPosition < 0 }
    }

    func pin(_ c: MovieCollection) { perform { try collectionRepository.pin(c, as: $0) } }
    func unpin(_ c: MovieCollection) { perform { try collectionRepository.unpin(c, as: $0) } }

    func movePinned(from source: IndexSet, to destination: Int) {
        perform { try collectionRepository.movePinned(from: source, to: destination, as: $0) }
    }

    // MARK: Любимые (только свои)

    /// Средняя оценка пользователей приложения для строки любимого фильма.
    func communityRating(of movieID: Int) -> CommunityRating? {
        _ = reviewRepository.revision
        return reviewRepository.communityRating(forMovie: movieID)
    }

    func removeFavorite(movieID: Int) {
        perform { try favoritesRepository.remove(movieID: movieID, as: $0) }
    }

    func moveFavorites(from source: IndexSet, to destination: Int) {
        perform { try favoritesRepository.move(from: source, to: destination, as: $0) }
    }

    /// Перестановка внутри одного раздела (фильмы или сериалы): индексы раздела переводим в индексы общего списка.
    func moveFavorites(series: Bool, from source: IndexSet, to destination: Int) {
        let all = favorites
        let positions = all.indices.filter { (all[$0].movieID < 0) == series }
        let mappedSource = IndexSet(source.map { positions[$0] })
        let mappedDestination = destination < positions.count ? positions[destination] : (positions.last.map { $0 + 1 } ?? 0)
        perform { try favoritesRepository.move(from: mappedSource, to: mappedDestination, as: $0) }
    }

    private func perform(_ op: (UserAccount) throws -> Void) {
        guard isMe, let me = session.currentUser else { return }
        do { try op(me) } catch { errorMessage = userMessage(for: error) }
    }
}
