import XCTest

@testable import Novistar

// MARK: - Подмены

/// «Сервер» предпочтений, общий для нескольких «устройств».
private final class FakeServer: PreferencesRemote, @unchecked Sendable {
    var offline = false
    var status: [UUID: OnboardingStatus] = [:]
    var submissions: [OnboardingSubmission] = []
    var feedback: [UUID: [Int: TitleFeedback]] = [:]
    var sends = 0
    var favorites = CurrentFavorites(movies: [], actors: [])
    /// Кто сейчас вошёл: сервер, как и RLS, пишет только в его строки.
    var signedIn = UUID()

    private func check() throws { if offline { throw CloudAuthError.network } }

    func onboardingStatus(userID: UUID) async throws -> OnboardingStatus? {
        try check()
        return status[userID]
    }

    func saveOnboarding(_ submission: OnboardingSubmission) async throws {
        try check()
        submissions.append(submission)
        status[signedIn] = submission.status
    }

    func currentFavorites(userID: UUID) async throws -> CurrentFavorites {
        try check()
        return favorites
    }

    func send(_ item: TitleFeedback) async throws {
        try check()
        sends += 1
        let old = feedback[signedIn]?[item.movieID]
        if old == nil || old!.at < item.at { feedback[signedIn, default: [:]][item.movieID] = item }
    }

    func hidden(userID: UUID) async throws -> [TitleFeedback] {
        try check()
        return (feedback[userID] ?? [:]).values.filter(\.hidden)
    }
}

private final class FakeService: RecommendationService, @unchecked Sendable {
    var fail = false
    var mode: TasteMode = .personal
    var ids = [1, 2, 3]
    var calls: [(page: Int, refresh: Bool)] = []

    func titles(_ kind: RecommendationKind, series: Bool, page: Int, refresh: Bool) async throws -> RecommendationPage {
        calls.append((page, refresh))
        if fail { throw CloudAuthError.network }
        return RecommendationPage(
            mode: mode, titles: ids.map { RecommendedTitle(movie: makeMovie($0)) }, page: page, totalPages: 2)
    }

    func collections() async throws -> [RankedCollection] { [] }
}

private struct FakeCatalog: MovieCatalog {
    var fail = false
    var isConfigured: Bool { true }
    func trending(page: Int) async throws -> MoviePage { MoviePage(page: 1, results: [], totalPages: 1) }
    func search(query: String, page: Int) async throws -> MoviePage {
        MoviePage(page: 1, results: [makeMovie(50)], totalPages: 1)
    }
    func details(id: Int) async throws -> Movie { throw TMDBError.badResponse }
    func discover(_ filter: DiscoverFilter, page: Int) async throws -> MoviePage {
        if fail { throw TMDBError.offline }
        return MoviePage(page: page, results: [makeMovie(100), makeMovie(101)], totalPages: 1)
    }
}

private func makeMovie(_ id: Int) -> Movie {
    Movie(
        id: id, title: "Фильм \(id)", overview: nil, posterPath: "/p\(id).jpg", backdropPath: nil,
        releaseDate: "2020-05-01", voteAverage: 7.5, runtime: nil, genres: nil)
}

private func person(_ id: Int) -> PersonRef { PersonRef(id: id, name: "Актёр \(id)", profilePath: nil) }

@MainActor
private func makeDefaults() -> UserDefaults {
    let name = "reco-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

// MARK: - Опросник

@MainActor
final class OnboardingTests: XCTestCase {
    private let server = FakeServer()
    private var store: PreferencesStore!
    private var saved = 0

    override func setUp() async throws {
        store = PreferencesStore(remote: server, defaults: makeDefaults())
        await store.activate(userID: server.signedIn)
    }

    private func model(editing: Bool = false) -> OnboardingViewModel {
        OnboardingViewModel(catalog: FakeCatalog(), preferences: store, editing: editing) { self.saved += 1 }
    }

    func testNewUserSeesOnboardingOnceAcrossDevices() async {
        XCTAssertTrue(store.needsOnboarding)
        await model().skipAll()
        XCTAssertFalse(store.needsOnboarding)
        let tablet = PreferencesStore(remote: server, defaults: makeDefaults())
        await tablet.activate(userID: server.signedIn)
        XCTAssertFalse(tablet.needsOnboarding, "состояние приходит с сервера")
    }

    func testFullOnboardingSavesBothLists() async {
        let model = model()
        await model.start()
        model.toggle(makeMovie(1))
        model.toggle(makeMovie(2))
        await model.next()
        XCTAssertEqual(model.step, .actors)
        model.toggle(person(7))
        await model.next()
        XCTAssertEqual(model.phase, .finished)
        XCTAssertEqual(server.submissions.last?.status, .completed)
        XCTAssertEqual(server.submissions.last?.movies?.map(\.tmdbID), [1, 2])
        XCTAssertEqual(server.submissions.last?.actors?.map(\.personID), [7])
        XCTAssertEqual(saved, 1, "после сохранения пересчитываем рекомендации")
    }

    func testPartialOnboardingLeavesSkippedListUntouched() async {
        let model = model()
        await model.start()
        model.toggle(makeMovie(1))
        await model.next()
        model.toggle(person(7))
        await model.skipStep()
        XCTAssertEqual(server.submissions.last?.status, .completed)
        XCTAssertEqual(server.submissions.last?.movies?.count, 1)
        XCTAssertNil(server.submissions.last?.actors)
    }

    func testSkippingEverythingSavesOnlyTheStatus() async {
        await model().skipAll()
        XCTAssertEqual(server.submissions.last, OnboardingSubmission(status: .skipped, movies: nil, actors: nil))
    }

    func testSelectionIsLimitedToTenAndCanBeRemoved() {
        let model = model()
        for id in 1...12 { model.toggle(makeMovie(id)) }
        XCTAssertEqual(model.movies.count, OnboardingViewModel.limit)
        model.toggle(makeMovie(1))
        XCTAssertFalse(model.isSelected(movie: makeMovie(1)))
        XCTAssertEqual(model.movies.count, 9)
    }

    func testEditingPreselectsAndCanClear() async {
        server.favorites = CurrentFavorites(movies: [FavoriteTitleSeed(makeMovie(3))], actors: [FavoritePersonSeed(person(9))])
        let model = model(editing: true)
        await model.start()
        XCTAssertEqual(model.movies.map(\.id), [3])
        model.toggle(makeMovie(3))
        await model.next()
        await model.next()
        XCTAssertEqual(server.submissions.last?.movies, [])
        XCTAssertEqual(server.submissions.last?.actors?.map(\.personID), [9])
    }

    func testEditingWithoutCurrentChoiceDoesNotOverwrite() async {
        server.offline = true
        let model = model(editing: true)
        await model.start()
        guard case .failed = model.phase else { return XCTFail("без прежнего выбора редактировать нельзя") }
    }

    func testOfflineOnboardingIsSentLater() async {
        server.offline = true
        let model = model()
        await model.start()
        model.toggle(makeMovie(1))
        await model.next()
        await model.next()
        XCTAssertEqual(model.phase, .finished, "приложение не блокируется")
        XCTAssertTrue(server.submissions.isEmpty)
        server.offline = false
        await store.activate(userID: server.signedIn)
        await store.activate(userID: server.signedIn)
        XCTAssertEqual(server.submissions.count, 1)
        XCTAssertFalse(store.needsOnboarding)
    }

    func testUnknownStatusDoesNotShowOnboarding() async {
        let offline = FakeServer()
        offline.offline = true
        let other = PreferencesStore(remote: offline, defaults: makeDefaults())
        await other.activate(userID: UUID())
        XCTAssertFalse(other.needsOnboarding)
    }
}

// MARK: - «Не интересно» и синхронизация

@MainActor
final class FeedbackSyncTests: XCTestCase {
    private let server = FakeServer()

    func testHiddenTitlesReachOtherDevicesAndCanBeRestored() async {
        let phone = PreferencesStore(remote: server, defaults: makeDefaults())
        let tablet = PreferencesStore(remote: server, defaults: makeDefaults())
        await phone.activate(userID: server.signedIn)
        phone.hide(makeMovie(5))
        await phone.flush()
        await tablet.activate(userID: server.signedIn)
        XCTAssertEqual(tablet.hiddenIDs, [5])
        tablet.restore(5)
        await tablet.flush()
        await phone.activate(userID: server.signedIn)
        XCTAssertTrue(phone.hiddenIDs.isEmpty)
    }

    func testOfflineQueueKeepsOneEventPerTitleAndSendsItOnce() async {
        let store = PreferencesStore(remote: server, defaults: makeDefaults())
        server.offline = true
        await store.activate(userID: server.signedIn)
        store.hide(makeMovie(5))
        store.hide(makeMovie(5))
        store.hide(makeMovie(6))
        await store.flush()
        XCTAssertEqual(store.pending(of: server.signedIn).count, 2)
        XCTAssertEqual(store.hiddenIDs, [5, 6])
        server.offline = false
        await store.flush()
        await store.flush()
        XCTAssertEqual(server.sends, 2)
        XCTAssertTrue(store.pending(of: server.signedIn).isEmpty)
    }

    func testOlderEventDoesNotOverrideNewer() async {
        let phone = PreferencesStore(remote: server, defaults: makeDefaults())
        let tablet = PreferencesStore(remote: server, defaults: makeDefaults())
        server.offline = true
        await phone.activate(userID: server.signedIn)
        await tablet.activate(userID: server.signedIn)
        phone.hide(makeMovie(5), at: Date().addingTimeInterval(-300))
        tablet.hide(makeMovie(5), at: Date().addingTimeInterval(-200))
        tablet.restore(5, at: Date().addingTimeInterval(-100))
        server.offline = false
        await tablet.flush()
        await phone.flush()
        XCTAssertEqual(server.feedback[server.signedIn]?[5]?.hidden, false)
    }

    func testAccountsOnOneDeviceAreIsolated() async {
        let defaults = makeDefaults()
        let store = PreferencesStore(remote: server, defaults: defaults)
        let anna = server.signedIn
        server.offline = true
        await store.activate(userID: anna)
        store.hide(makeMovie(5))
        await store.flush()
        server.signedIn = UUID()
        server.offline = false
        await store.activate(userID: server.signedIn)
        XCTAssertTrue(store.hiddenIDs.isEmpty)
        XCTAssertNil(server.feedback[server.signedIn]?[5], "чужая очередь не уходит под другим аккаунтом")
        XCTAssertEqual(store.pending(of: anna).count, 1)
    }
}

// MARK: - Ротация и срок «не интересно»

final class PickRotationTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private let day: TimeInterval = 24 * 3600

    private func row(_ rotation: PickRotation, at date: Date, minimum: Int = 0) -> [Int] {
        rotation.arrange([1, 2, 3], minimum: minimum, at: date, id: { $0 })
    }

    func testThreeVisitsMoveATitleOutForAMonth() {
        var rotation = PickRotation()
        for visit in 0..<3 { rotation.seen(1, at: start + Double(visit) * 3600) }
        let third = start + 2 * 3600
        XCTAssertEqual(row(rotation, at: third + 60), [1, 2, 3], "в том же заходе не исчезает")
        XCTAssertEqual(row(rotation, at: third + 3600), [2, 3])
        XCTAssertEqual(row(rotation, at: third + 31 * day), [1, 2, 3])
    }

    func testRepeatedAppearancesInOneVisitCountOnce() {
        var rotation = PickRotation()
        for second in 0..<10 { rotation.seen(1, at: start + Double(second)) }
        XCTAssertEqual(row(rotation, at: start + 3600), [1, 2, 3])
    }

    func testOpeningWithoutSavingWeighsMore() {
        var rotation = PickRotation()
        rotation.seen(2, at: start)
        rotation.opened(2, at: start + 5)
        XCTAssertEqual(row(rotation, at: start + 3600), [1, 3])
    }

    func testShortRowIsFilledWithTheLongestRestedTitles() {
        var rotation = PickRotation()
        for (id, offset) in [(1, 100.0), (2, 0.0)] {
            rotation.seen(id, at: start + offset)
            rotation.opened(id, at: start + offset)
        }
        XCTAssertEqual(row(rotation, at: start + day, minimum: 2), [3, 2])
    }

    @MainActor
    func testHiddenTitleComesBackAfterTwoWeeks() async {
        let server = FakeServer()
        let store = PreferencesStore(remote: server, defaults: makeDefaults())
        await store.activate(userID: server.signedIn)
        store.hide(makeMovie(5), at: Date().addingTimeInterval(-13 * day))
        store.hide(makeMovie(6), at: Date().addingTimeInterval(-15 * day))
        XCTAssertEqual(store.hiddenIDs, [5])
        XCTAssertEqual(store.hiddenTitles.map(\.movieID), [5])
    }
}

// MARK: - Ряды рекомендаций

@MainActor
final class RecommendationCenterTests: XCTestCase {
    private let service = FakeService()
    private let cache = MemoryCatalogCache()
    private var preferences: PreferencesStore!
    private var excluded: Set<Int> = []
    private var date = Date(timeIntervalSince1970: 1000)
    private let user = UUID()

    override func setUp() async throws {
        preferences = PreferencesStore(remote: FakeServer(), defaults: makeDefaults())
        await preferences.activate(userID: user)
    }

    private func center(catalog: FakeCatalog = FakeCatalog(), service: (any RecommendationService)? = nil) -> RecommendationCenter {
        let center = RecommendationCenter(
            service: service ?? self.service, catalog: catalog, cache: cache, preferences: preferences,
            excluded: { _ in self.excluded }, now: { self.date }, defaults: makeDefaults())
        center.activate(userID: user)
        return center
    }

    func testSavedAndHiddenTitlesAreNotShown() async {
        excluded = [2]
        preferences.hide(makeMovie(3))
        let center = center()
        await center.load(.picks, series: false)
        XCTAssertEqual(center.feed(.picks, series: false).titles.map(\.id), [1])
    }

    func testRowIsCachedForAMinuteAndRefreshForces() async {
        let center = center()
        await center.load(.picks, series: false)
        await center.load(.picks, series: false)
        XCTAssertEqual(service.calls.count, 1)
        service.ids = [4]
        date += 120
        await center.load(.picks, series: false)
        XCTAssertEqual(center.feed(.picks, series: false).titles.map(\.id), [4])
        await center.load(.picks, series: false, force: true)
        XCTAssertEqual(service.calls.last?.refresh, true)
    }

    func testBackendErrorShowsLastListOfThisUser() async {
        await center().load(.picks, series: false)
        service.fail = true
        let restarted = center()
        await restarted.load(.picks, series: false)
        XCTAssertEqual(restarted.feed(.picks, series: false).titles.map(\.id), [1, 2, 3])

        let other = center()
        other.activate(userID: UUID())
        await other.load(.picks, series: false)
        XCTAssertEqual(other.feed(.picks, series: false).titles.map(\.id), [100, 101], "чужой кэш не виден")
        XCTAssertEqual(other.feed(.picks, series: false).mode, .popular)
    }

    func testWithoutServerPopularIsNotCalledPersonal() async throws {
        let center = RecommendationCenter(
            service: nil, catalog: FakeCatalog(), cache: cache, preferences: preferences, excluded: { _ in [] })
        let picks = try await center.page(.picks, series: false, page: 1)
        XCTAssertEqual(picks.mode, .popular)
        XCTAssertEqual(picks.titles.map(\.id), [100, 101])
        let actors = try await center.page(.actors, series: false, page: 1)
        XCTAssertTrue(actors.titles.isEmpty)
    }

    func testEverythingDownLeavesRowEmpty() async {
        service.fail = true
        let center = center(catalog: FakeCatalog(fail: true))
        await center.load(.picks, series: false)
        XCTAssertTrue(center.feed(.picks, series: false).titles.isEmpty)
        XCTAssertTrue(center.feed(.picks, series: false).isLoaded)
    }

    func testSwitchingAccountDropsLoadedRows() async {
        let center = center()
        await center.load(.picks, series: false)
        center.activate(userID: UUID())
        XCTAssertTrue(center.feed(.picks, series: false).titles.isEmpty)
    }

    func testServerResponseDecodes() throws {
        let json = """
            {"mode":"personal","page":1,"total_pages":3,"stale":false,"computed_at":"2026-12-01T00:00:00Z",
             "items":[{"type":"tv","id":1396,"title":"Breaking Bad","posterPath":"/a.jpg","backdropPath":null,
                       "date":"2008-01-20","vote":8.9,"score":4.2,"reason":{"type":"actor","name":"Bryan Cranston"}}]}
            """
        let page = try JSONDecoder().decode(CloudRecommendationService.FeedDTO.self, from: Data(json.utf8)).page_
        XCTAssertEqual(page.titles.first?.movie.id, -1396)
        XCTAssertEqual(page.titles.first?.reason?.caption, "Bryan Cranston")
        XCTAssertEqual(page.totalPages, 3)
    }

    func testHomeSectionsOrder() {
        for series in [false, true] {
            let ids = FeedSection.sections(series: series).map(\.id)
            let kind = series ? "tv" : "movie"
            XCTAssertEqual(
                Array(ids.prefix(6)), ["\(kind)-trending", "\(kind)-soon", "community", "picks", "collections-for-you", "actors"])
            XCTAssertTrue(ids.last?.hasPrefix("collections-") == true)
        }
    }
}

final class SavedFilterTests: XCTestCase {
    @MainActor
    func testFilterByGenreYearRatingAndLength() {
        let item = CollectionItem(movie: Movie(
            id: 1, title: "A", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: "1999-03-31",
            voteAverage: 8.2, runtime: 136, genres: [.init(id: 28, name: "Action"), .init(id: 878, name: "Science Fiction")]))
        XCTAssertTrue(SavedFilter().matches(item))
        XCTAssertTrue(SavedFilter(genres: ["Action"], yearFrom: 1990, yearTo: 1999, minRating: 8).matches(item))
        XCTAssertFalse(SavedFilter(genres: ["Action", "Comedy"]).matches(item))
        XCTAssertFalse(SavedFilter(yearFrom: 2000).matches(item))
        XCTAssertFalse(SavedFilter(minRating: 9).matches(item))
        XCTAssertFalse(SavedFilter(maxRuntime: 120).matches(item))
        XCTAssertFalse(SavedFilter(addedWithinDays: 7).matches(item, now: .now.addingTimeInterval(30 * 86_400)))
    }
}
