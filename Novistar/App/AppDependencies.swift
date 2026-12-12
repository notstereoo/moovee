import SwiftData
import SwiftUI

/// Корень зависимостей приложения. ViewModel'и создаются только здесь, а во View попадают через `ViewModelHost`.
/// В тестах и превью можно подменить любую зависимость.
@MainActor @Observable
final class AppDependencies {
    let session: AppSession
    let collections: any CollectionRepository
    let reviews: any ReviewRepository
    let favorites: any FavoritesRepository
    let social: any SocialRepository
    let people: any PeopleRepository
    let catalog: any MovieCatalog
    /// Чужие профили с сервера; `nil` в локальном режиме.
    let directory: RemoteDirectory?
    /// Лайки и комментарии отзывов и подборок.
    var engagement: any EngagementRepository = LocalEngagementRepository()
    /// История поиска — общая для Home и вкладки Search.
    let recentSearches: RecentSearchStore

    init(
        session: AppSession, collections: any CollectionRepository, reviews: any ReviewRepository,
        favorites: any FavoritesRepository, social: any SocialRepository, people: any PeopleRepository,
        catalog: any MovieCatalog, directory: RemoteDirectory? = nil,
        engagement: (any EngagementRepository)? = nil, recentSearchRemote: (any RecentSearchRemote)? = nil
    ) {
        recentSearches = RecentSearchStore(remote: recentSearchRemote)
        if let engagement { self.engagement = engagement }
        self.directory = directory
        self.session = session
        self.collections = collections
        self.reviews = reviews
        self.favorites = favorites
        self.social = social
        self.people = people
        self.catalog = catalog
    }

    /// Локальная конфигурация поверх SwiftData.
    static func local(
        context: ModelContext, catalog: any MovieCatalog = CachingCatalog.standard(),
        secrets: any SecretStore = KeychainSecretStore.standard, legacyDefaults: UserDefaults? = nil,
        cloud: SupabaseBackend? = nil
    ) -> AppDependencies {
        let auth = LocalAuthProvider(context: context, secrets: secrets)
        auth.migrateLegacyCredentials()
        let directory = cloud.map { RemoteDirectory(client: $0.client, context: context) }
        let localSocial = LocalSocialRepository(context: context)
        let localCollections = LocalCollectionRepository(context: context)
        let collections: any CollectionRepository =
            if let cloud, let directory {
                CloudCollectionRepository(client: cloud.client, local: localCollections, directory: directory)
            } else {
                localCollections
            }
        let localReviews = LocalReviewRepository(context: context)
        let reviews: any ReviewRepository =
            if let cloud, let directory {
                CloudReviewRepository(client: cloud.client, local: localReviews, directory: directory)
            } else {
                localReviews
            }
        let social: any SocialRepository =
            if let cloud, let directory {
                CloudSocialRepository(client: cloud.client, local: localSocial, directory: directory)
            } else {
                localSocial
            }
        return AppDependencies(
            session: AppSession(auth: auth, secrets: secrets, legacyDefaults: legacyDefaults, cloud: cloud),
            collections: collections,
            reviews: reviews,
            favorites: cloud.map { CloudFavoritesRepository(client: $0.client) } ?? LocalFavoritesRepository(context: context),
            social: social,
            people: cloud.map { CloudPeopleRepository(client: $0.client) } ?? LocalPeopleRepository(context: context),
            catalog: catalog, directory: directory,
            engagement: cloud.map { CloudEngagementRepository(client: $0.client) } ?? LocalEngagementRepository(),
            recentSearchRemote: cloud.map { CloudRecentSearchRepository(client: $0.client) })
    }

    // MARK: Фабрики ViewModel'ей

    func makeFeedModel(series: Bool = false) -> MovieListModel {
        if series { return MovieListModel { [catalog] page in try await catalog.trendingSeries(page: page) } }
        return MovieListModel { [catalog] page in try await catalog.trending(page: page) }
    }

    /// Модели рядов ленты живут, пока открыто приложение: возвращение на экран не перезагружает данные.
    @ObservationIgnored private var feedModels: [ListSource: MovieListModel] = [:]

    func feedModel(for source: ListSource) -> MovieListModel {
        if let existing = feedModels[source] { return existing }
        let model = makeListModel(source: source)
        feedModels[source] = model
        return model
    }

    /// Большой блок на главной тоже живёт, пока открыто приложение.
    @ObservationIgnored private(set) lazy var heroModel = HeroViewModel(catalog: catalog)
    @ObservationIgnored private(set) lazy var seriesHeroModel = HeroViewModel(catalog: catalog)

    @ObservationIgnored private(set) lazy var communityModel = CommunityViewModel(
        directory: directory, collections: collections, social: social)

    func makeListModel(source: ListSource) -> MovieListModel {
        switch source {
        case .trending(let series): return makeFeedModel(series: series)
        case .discover(let filter): return MovieListModel { [catalog] page in try await catalog.discover(filter, page: page) }
        }
    }

    func makeSearchModel(query: String, series: Bool = false) -> MovieListModel {
        if series { return MovieListModel { [catalog] page in try await catalog.searchSeries(query: query, page: page) } }
        return MovieListModel { [catalog] page in try await catalog.search(query: query, page: page) }
    }

    func makeCollectionsViewModel() -> CollectionsViewModel {
        CollectionsViewModel(repository: collections, social: social, session: session)
    }

    func makeCollectionDetailViewModel(_ collection: MovieCollection) -> CollectionDetailViewModel {
        CollectionDetailViewModel(collection: collection, repository: collections, social: social, reviews: reviews, catalog: catalog, session: session)
    }

    func makePersonViewModel(ref: PersonRef) -> PersonViewModel {
        PersonViewModel(ref: ref, catalog: catalog, people: people, session: session)
    }

    func makeSaveViewModel(movie: Movie) -> SaveToCollectionViewModel {
        SaveToCollectionViewModel(movie: movie, repository: collections, session: session)
    }

    func makeMovieDetailViewModel(_ movie: Movie) -> MovieDetailViewModel {
        MovieDetailViewModel(
            movie: movie, catalog: catalog, reviews: reviews, favorites: favorites, session: session)
    }

    func makeReviewEditorViewModel(movie: Movie) -> ReviewEditorViewModel {
        ReviewEditorViewModel(movie: movie, reviews: reviews, session: session)
    }

    func makeTargetCommentsViewModel(_ target: EngagementTarget) -> TargetCommentsViewModel {
        TargetCommentsViewModel(target: target, engagement: engagement, session: session)
    }

    func makeDiscoverViewModel() -> DiscoverViewModel {
        DiscoverViewModel(catalog: catalog, collections: collections, reviews: reviews, session: session)
    }

    func makeProfileViewModel(user: UserAccount) -> ProfileViewModel {
        ProfileViewModel(
            user: user, collections: collections, reviews: reviews, favorites: favorites, social: social,
            people: people, session: session, engagement: engagement)
    }

    func makeProfileEditorViewModel() -> ProfileEditorViewModel { ProfileEditorViewModel(session: session) }

    func makeFollowListViewModel(user: UserAccount, kind: FollowListViewModel.Kind) -> FollowListViewModel {
        FollowListViewModel(user: user, kind: kind, social: social, people: people, catalog: catalog, session: session)
    }

    func makeEditorViewModel(collection: MovieCollection?) -> CollectionEditorViewModel {
        CollectionEditorViewModel(collection: collection, repository: collections, session: session)
    }
}

/// Создаёт ViewModel один раз при появлении экрана, беря зависимости из Environment.
struct ViewModelHost<Model: AnyObject, Content: View>: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: Model?
    let make: (AppDependencies) -> Model
    @ViewBuilder let content: (Model) -> Content

    var body: some View {
        if let model {
            content(model)
        } else {
            Color.clear.onAppear { model = make(dependencies) }
        }
    }
}
