import SwiftData
import SwiftUI
import XCTest

@testable import Novistar

@MainActor
final class CollectionCardsTests: XCTestCase {
    private var container: ModelContainer!
    private var deps: AppDependencies!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        container = try AppSchema.makeContainer(inMemory: true)
        deps = .local(context: context, catalog: UITestCatalog(), secrets: InMemorySecretStore())
    }

    private func signUp(_ name: String) throws -> UserAccount {
        try deps.session.register(username: name, password: "password1")
        return deps.session.currentUser!
    }

    private func makeCollections(_ count: Int, for user: UserAccount, isPublic: Bool = true) throws -> [MovieCollection] {
        var list: [MovieCollection] = []
        for i in 1...count {
            let c = try deps.collections.create(title: "C\(i)", details: "", isPublic: isPublic, as: user)
            c.createdAt = Date(timeIntervalSince1970: 1_000 + Double(i))  // C1 старее всех
            list.append(c)
        }
        try context.save()
        return list
    }

    // MARK: Цветовые темы

    func testThemeResolutionIsStableAndOverridable() throws {
        let me = try signUp("tess")
        let c = try deps.collections.create(title: "Noir", details: "", isPublic: true, as: me)
        let auto = CollectionTheme.resolve(for: c)
        XCTAssertEqual(CollectionTheme.resolve(for: c), auto, "без выбора цвет стабилен")
        XCTAssertTrue(CollectionTheme.all.contains(auto))

        try deps.collections.setTheme("ocean", of: c, as: me)
        XCTAssertEqual(CollectionTheme.resolve(for: c).id, "ocean")
        c.themeID = "unknown-theme"
        XCTAssertEqual(CollectionTheme.resolve(for: c), auto, "неизвестная тема → автоматический цвет")
    }

    func testThemePaletteIsConsistent() {
        let ids = CollectionTheme.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "id тем уникальны")
        XCTAssertGreaterThanOrEqual(ids.count, 8)
        XCTAssertNotNil(CollectionTheme.theme(withID: "violet"))
    }

    func testOnlyOwnerCanSetTheme() throws {
        let owner = try signUp("uri")
        let c = try deps.collections.create(title: "Mine", details: "", isPublic: true, as: owner)
        let other = try signUp("val")
        XCTAssertThrowsError(try deps.collections.setTheme("rose", of: c, as: other)) {
            XCTAssertEqual($0 as? CollectionError, .notOwner)
        }
        XCTAssertNotEqual(c.themeID, "rose")
    }

    func testEditorSavesChosenTheme() throws {
        let me = try signUp("wyn")
        let editor = deps.makeEditorViewModel(collection: nil)
        // Новой подборке цвет выбирается сам, из готовой палитры.
        XCTAssertTrue(CollectionTheme.all.contains { $0.id == editor.themeID })
        editor.title = "Colorful"
        editor.themeID = "crimson"
        let created = try XCTUnwrap(editor.save())
        XCTAssertEqual(created.themeID, "crimson")

        let again = deps.makeEditorViewModel(collection: created)
        XCTAssertEqual(again.themeID, "crimson")
        again.themeID = "gold"
        XCTAssertNotNil(again.save())
        XCTAssertEqual(created.themeID, "gold")
        XCTAssertTrue(me.collections.contains { $0.id == created.id })
    }

    // MARK: Закрепление и «только три»

    func testProfileShowsNewestThreeWhenNothingPinned() throws {
        let me = try signUp("xan")
        _ = try makeCollections(5, for: me)
        let model = deps.makeProfileViewModel(user: me)
        XCTAssertEqual(model.featuredCollections.map(\.title), ["C5", "C4", "C3"])
        XCTAssertEqual(model.collections.count, 5)
        XCTAssertTrue(model.hasMoreCollections)

        let few = try signUp("yan")
        _ = try makeCollections(2, for: few)
        XCTAssertFalse(deps.makeProfileViewModel(user: few).hasMoreCollections)
    }

    func testPinnedCollectionsOverrideAndOrder() throws {
        let me = try signUp("zia")
        let list = try makeCollections(5, for: me)  // C1…C5
        try deps.collections.pin(list[0], as: me)  // C1
        try deps.collections.pin(list[3], as: me)  // C4
        let model = deps.makeProfileViewModel(user: me)
        XCTAssertEqual(model.featuredCollections.map(\.title), ["C1", "C4"], "только закреплённые, по порядку")
        XCTAssertEqual(model.pinnedCollections.map(\.title), ["C1", "C4"])
        XCTAssertEqual(Set(model.unpinnedCollections.map(\.title)), ["C2", "C3", "C5"])

        try deps.collections.movePinned(from: IndexSet(integer: 1), to: 0, as: me)
        XCTAssertEqual(model.featuredCollections.map(\.title), ["C4", "C1"])
    }

    func testPinLimitUnpinAndRenumbering() throws {
        let me = try signUp("abe")
        let list = try makeCollections(5, for: me)
        for c in list.prefix(CollectionRules.profileLimit) { try deps.collections.pin(c, as: me) }
        XCTAssertThrowsError(try deps.collections.pin(list[3], as: me)) {
            XCTAssertEqual($0 as? CollectionError, .pinLimitReached)
        }
        XCTAssertNoThrow(try deps.collections.pin(list[0], as: me), "повторное закрепление безопасно")

        try deps.collections.unpin(list[0], as: me)
        XCTAssertEqual(list[1].pinPosition, 0)  // позиции плотные
        XCTAssertEqual(list[2].pinPosition, 1)
        XCTAssertEqual(list[0].pinPosition, -1)
        XCTAssertNoThrow(try deps.collections.pin(list[3], as: me))
        XCTAssertEqual(list[3].pinPosition, 2)

        // Удаление закреплённой подборки тоже держит порядок плотным.
        try deps.collections.delete(list[1], as: me)
        XCTAssertEqual(list[2].pinPosition, 0)
        XCTAssertEqual(list[3].pinPosition, 1)
    }

    func testOnlyOwnerCanPinAndViewModelIgnoresVisitors() throws {
        let owner = try signUp("bea")
        let c = try makeCollections(1, for: owner)[0]
        let other = try signUp("cal")
        XCTAssertThrowsError(try deps.collections.pin(c, as: other)) {
            XCTAssertEqual($0 as? CollectionError, .notOwner)
        }
        deps.makeProfileViewModel(user: owner).pin(c)  // чужой профиль — без эффекта
        XCTAssertEqual(c.pinPosition, -1)
    }

    func testVisitorSeesOnlyVisiblePinnedCollections() throws {
        let owner = try signUp("dee")
        let list = try makeCollections(4, for: owner)
        try deps.collections.update(list[0], title: "C1", details: "", isPublic: false, as: owner)
        try deps.collections.pin(list[0], as: owner)  // приватная
        try deps.collections.pin(list[1], as: owner)
        _ = try signUp("eli")
        let model = deps.makeProfileViewModel(user: owner)
        XCTAssertEqual(model.featuredCollections.map(\.title), ["C2"], "приватную закреплённую посторонний не видит")
        XCTAssertEqual(model.collections.count, 3)
        XCTAssertTrue(model.hasMoreCollections)
    }

    func testPrivateProfileFeaturedIsEmptyForVisitors() throws {
        let owner = try signUp("fay")
        _ = try makeCollections(2, for: owner)
        try deps.session.updateProfile(ProfileEdit(displayName: "", bio: "", isPrivate: true))
        _ = try signUp("gil")
        XCTAssertTrue(deps.makeProfileViewModel(user: owner).featuredCollections.isEmpty)
    }

    // MARK: Отзывы и сохранение в профиле

    func testReviewsShowThreeWithMoreLink() throws {
        let me = try signUp("hal")
        for id in 1...5 {
            let movie = Movie(
                id: id, title: "M\(id)", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: "2020",
                voteAverage: nil, runtime: nil, genres: nil)
            let review = try deps.reviews.save(movie: movie, rating: 7, text: "", as: me)
            review.updatedAt = Date(timeIntervalSince1970: 1_000 + Double(id))
        }
        try context.save()
        let model = deps.makeProfileViewModel(user: me)
        XCTAssertEqual(model.featuredReviews.map(\.movieTitle), ["M5", "M4", "M3"])
        XCTAssertEqual(model.reviews.count, 5)
        XCTAssertTrue(model.hasMoreReviews)
    }

    func testAddedCollectionsCanBeReordered() throws {
        let owner = try signUp("kim")
        let list = try makeCollections(3, for: owner)
        let visitor = try signUp("lee")
        for c in list { try deps.social.setSaved(true, c, as: visitor) }
        let model = deps.makeCollectionsViewModel()
        model.scope = .savedCollections
        let before = model.visible.map(\.id)

        model.moveVisible(from: 0, to: 3)

        XCTAssertEqual(model.visible.map(\.id), [before[1], before[2], before[0]])
        XCTAssertEqual(
            deps.makeCollectionsViewModel().saved.map(\.id), [before[1], before[2], before[0]], "порядок запоминается")
    }

    func testProfileLinkRoundTrip() {
        let id = UUID()
        XCTAssertEqual(TitleLink.userID(from: TitleLink.url(userID: id)), id)
        XCTAssertNil(TitleLink.userID(from: URL(string: "novistar://movie/603")!))
    }

    func testSavingFromProfileCardsOnlyForOthersCollections() throws {
        let owner = try signUp("ian")
        let c = try makeCollections(1, for: owner)[0]
        let visitor = try signUp("jem")
        let model = deps.makeProfileViewModel(user: owner)
        XCTAssertTrue(model.canSave(c))
        XCTAssertFalse(model.isSaved(c))
        model.toggleSave(c)
        XCTAssertTrue(model.isSaved(c))
        XCTAssertEqual(deps.social.savedCollections(of: visitor).count, 1)
        model.toggleSave(c)
        XCTAssertFalse(model.isSaved(c))

        try deps.session.login(username: "ian", password: "password1")
        XCTAssertFalse(model.canSave(c), "свои подборки сохранять не нужно")
    }

    // MARK: Светлые и тёмные оттенки

    private func brightness(_ color: UIColor) -> CGFloat {
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        return b
    }

    private func saturation(_ color: UIColor) -> CGFloat {
        var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
        return sat
    }

    func testEveryThemeIsLightInLightModeAndCalmInDark() {
        XCTAssertGreaterThanOrEqual(CollectionTheme.all.count, 30, "палитра заметно расширена")
        for theme in CollectionTheme.all {
            XCTAssertGreaterThan(brightness(theme.lightTop), 0.9, theme.id)
            XCTAssertGreaterThan(brightness(theme.lightBottom), 0.8, theme.id)
            XCTAssertLessThanOrEqual(brightness(theme.darkTop), 0.47, theme.id)
            XCTAssertLessThanOrEqual(brightness(theme.darkBottom), 0.27, theme.id)
            XCTAssertGreaterThan(brightness(theme.lightTop), brightness(theme.darkTop), theme.id)
            XCTAssertLessThanOrEqual(saturation(theme.darkTop), saturation(UIColor(hex: theme.baseTop)) + 0.001, theme.id)
        }
    }

    func testAlreadyDarkCalmThemesKeepTheirBrightnessInDarkMode() throws {
        for id in ["graphite", "slate"] {
            let theme = try XCTUnwrap(CollectionTheme.theme(withID: id))
            XCTAssertEqual(brightness(theme.darkBottom), brightness(UIColor(hex: theme.baseBottom)), accuracy: 0.01, id)
            XCTAssertEqual(
                brightness(theme.darkTop), min(brightness(UIColor(hex: theme.baseTop)), 0.46), accuracy: 0.01, id)
        }
    }

    func testAdaptiveColorsFollowInterfaceStyle() throws {
        let theme = try XCTUnwrap(CollectionTheme.theme(withID: "ocean"))
        let color = UIColor(theme.top)
        let light = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        XCTAssertEqual(light.rgbHex, theme.lightTop.rgbHex)
        XCTAssertEqual(dark.rgbHex, theme.darkTop.rgbHex)
        XCTAssertNotEqual(light.rgbHex, dark.rgbHex)
    }

    // MARK: Свои цвета

    func testCustomThemeCodesRoundTrip() throws {
        let code = CollectionTheme.customCode(top: 0xFF8800, bottom: 0x3355AA)
        XCTAssertEqual(code, "custom:FF8800-3355AA")
        let parsed = try XCTUnwrap(CollectionTheme.parseCustom(code))
        XCTAssertEqual(parsed.top, 0xFF8800)
        XCTAssertEqual(parsed.bottom, 0x3355AA)
        XCTAssertNotNil(CollectionTheme.parseCustom("FF8800-3355AA"), "без префикса тоже")
        for bad in ["", "custom:", "custom:FF8800", "custom:GG0000-111111", "custom:FF88-3355AA", "ember"] {
            XCTAssertNil(CollectionTheme.parseCustom(bad), bad)
        }
        XCTAssertTrue(CollectionTheme.isCustom(code))
        XCTAssertFalse(CollectionTheme.isCustom("ember"))
    }

    func testCustomColorsAreStoredOnCollectionAndVisibleToOthers() throws {
        let owner = try signUp("kit")
        let c = try deps.collections.create(title: "Mine", details: "", isPublic: true, as: owner)
        let code = CollectionTheme.customCode(top: 0x112233, bottom: 0xAABBCC)
        try deps.collections.setTheme(code, of: c, as: owner)

        _ = try signUp("lea")  // другой пользователь видит те же цвета
        let theme = CollectionTheme.resolve(for: c)
        XCTAssertEqual(theme.id, code)
        XCTAssertEqual(theme.baseTop, 0x112233)
        XCTAssertEqual(theme.baseBottom, 0xAABBCC)

        c.themeID = "custom:broken"  // битый код → безопасный цвет по умолчанию
        XCTAssertTrue(CollectionTheme.all.contains(CollectionTheme.resolve(for: c)))
    }

    func testEditorCustomColorFlow() throws {
        let me = try signUp("moe")
        let editor = deps.makeEditorViewModel(collection: nil)
        XCTAssertFalse(editor.isCustom)
        editor.selectCustom()  // стартует с текущих цветов
        XCTAssertTrue(editor.isCustom)
        editor.customTop = Color(UIColor(hex: 0x204060))
        editor.customBottom = Color(UIColor(hex: 0xA0C0E0))
        editor.customColorsChanged()
        XCTAssertEqual(editor.themeID, "custom:204060-A0C0E0")
        XCTAssertEqual(editor.currentTheme.baseTop, 0x204060)

        editor.title = "Palette"
        let created = try XCTUnwrap(editor.save())
        XCTAssertEqual(created.themeID, "custom:204060-A0C0E0")
        XCTAssertEqual(CollectionTheme.resolve(for: created).baseBottom, 0xA0C0E0)

        // Выбор готовой темы выходит из режима своих цветов.
        editor.select(CollectionTheme.all[0])
        XCTAssertFalse(editor.isCustom)
        XCTAssertTrue(me.collections.contains { $0.id == created.id })
    }

    // MARK: Личная палитра

    func testSavedPaletteRoundTripLimitAndDedup() throws {
        let me = try signUp("nia")
        let editor = deps.makeEditorViewModel(collection: nil)
        XCTAssertTrue(editor.savedThemes.isEmpty)
        XCTAssertFalse(editor.canSaveCustom, "готовую тему сохранять в «свои» нельзя")

        editor.selectCustom()
        XCTAssertTrue(editor.canSaveCustom)
        editor.saveCustomToPalette()
        XCTAssertEqual(editor.savedThemes.count, 1)
        XCTAssertFalse(editor.canSaveCustom, "те же цвета повторно не сохраняются")
        XCTAssertEqual(me.savedThemeCodes, editor.savedThemes, "палитра хранится в профиле")

        // Новая сессия редактора видит сохранённые цвета и может применить их.
        let again = deps.makeEditorViewModel(collection: nil)
        let code = try XCTUnwrap(again.savedThemes.first)
        again.select(CollectionTheme.all[5])
        again.useSaved(code)
        XCTAssertEqual(again.themeID, CollectionTheme.customPrefix + code)

        again.removeSaved(code)
        XCTAssertTrue(again.savedThemes.isEmpty)
        XCTAssertTrue(me.savedThemeCodes.isEmpty)
    }

    func testSavedPaletteLimitAndInvalidCodes() throws {
        let me = try signUp("ozzy")
        let many = (0..<20).map { String(format: "%06X-%06X", $0 * 1000 + 1, $0 * 2000 + 5) }
        try deps.session.setSavedThemes(many + ["nonsense", many[0]])
        XCTAssertEqual(me.savedThemeCodes.count, CollectionRules.savedThemesLimit)
        XCTAssertFalse(me.savedThemeCodes.contains("nonsense"))
        XCTAssertEqual(Set(me.savedThemeCodes).count, me.savedThemeCodes.count)
    }

    // MARK: Счётчик сохранений

    func testSaveCountCountsAllSavers() throws {
        let owner = try signUp("pip")
        let c = try makeCollections(1, for: owner)[0]
        let model = deps.makeProfileViewModel(user: owner)
        XCTAssertEqual(model.saveCount(of: c), 0)
        for name in ["quo1", "quo2", "quo3"] {
            let user = try signUp(name)
            try deps.social.setSaved(true, c, as: user)
        }
        XCTAssertEqual(model.saveCount(of: c), 3)
        try deps.social.setSaved(false, c, as: deps.session.currentUser!)
        XCTAssertEqual(model.saveCount(of: c), 2)
        XCTAssertEqual(savesText(0), "0 saves")
        XCTAssertEqual(savesText(1), "1 save")
        XCTAssertEqual(savesText(2), "2 saves")
    }
}

@MainActor
final class MovieRowTests: XCTestCase {
    func testIsMovieSavedAndSnapshotDetails() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        let secrets = InMemorySecretStore()
        let session = AppSession(auth: LocalAuthProvider(context: ctx, secrets: secrets), secrets: secrets)
        try session.register(username: "rowuser", password: "password1")
        let me = try XCTUnwrap(session.currentUser)
        let repo = LocalCollectionRepository(context: ctx)
        let movie = Movie(
            id: 5, title: "Row", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: "2021-01-01",
            voteAverage: 7, runtime: 101, genres: [.init(id: 1, name: "Drama"), .init(id: 2, name: "Crime")])
        XCTAssertFalse(repo.isMovieSaved(5, by: me))
        let c = try repo.create(title: "C", details: "", isPublic: true, as: me)
        try repo.add(movie, to: c, as: me)
        XCTAssertTrue(repo.isMovieSaved(5, by: me))
        let back = Movie(item: try XCTUnwrap(c.items.first))
        XCTAssertEqual(back.runtime, 101)
        XCTAssertEqual(back.genres?.map(\.name), ["Drama", "Crime"])
        try repo.remove(movieID: 5, from: c, as: me)
        XCTAssertTrue(repo.isMovieSaved(5, by: me), "из подборки убрали, в Saved фильм остался")
        try repo.remove(movieID: 5, from: repo.watchLater(of: me), as: me)
        XCTAssertFalse(repo.isMovieSaved(5, by: me))
    }
}

@MainActor
final class WatchLaterTests: XCTestCase {
    func testWatchLaterIsPrivateHiddenAndProtected() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        let secrets = InMemorySecretStore()
        let session = AppSession(auth: LocalAuthProvider(context: ctx, secrets: secrets), secrets: secrets)
        try session.register(username: "latery", password: "password1")
        let me = try XCTUnwrap(session.currentUser)
        let repo = LocalCollectionRepository(context: ctx)

        let later = repo.watchLater(of: me)
        XCTAssertTrue(later.isWatchLater)
        XCTAssertFalse(later.isPublic)
        XCTAssertTrue(repo.watchLater(of: me) === later, "одна на пользователя")
        XCTAssertTrue(repo.collections(ownedBy: me).isEmpty, "не входит в обычные подборки")
        XCTAssertTrue(me.collections(visibleTo: me).isEmpty)
        XCTAssertThrowsError(try repo.delete(later, as: me)) { XCTAssertEqual($0 as? CollectionError, .systemCollection) }
        XCTAssertThrowsError(try repo.update(later, title: "x", details: "", isPublic: true, as: me))
        XCTAssertThrowsError(try repo.pin(later, as: me))

        let movie = Movie(
            id: 9, title: "Later", overview: nil, posterPath: "/l.jpg", backdropPath: nil, releaseDate: "2020-01-01",
            voteAverage: nil, runtime: nil, genres: nil)
        try repo.add(movie, to: later, as: me)
        XCTAssertTrue(repo.isMovieSaved(9, by: me), "Saved тоже считается «сохранено»")
    }

    func testSavedHoldsEverythingFromCollections() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        let secrets = InMemorySecretStore()
        let session = AppSession(auth: LocalAuthProvider(context: ctx, secrets: secrets), secrets: secrets)
        try session.register(username: "saver", password: "password1")
        let me = try XCTUnwrap(session.currentUser)
        let repo = LocalCollectionRepository(context: ctx)
        func movie(_ id: Int) -> Movie {
            Movie(id: id, title: "M\(id)", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: nil, voteAverage: nil, runtime: nil, genres: nil)
        }
        let a = try repo.create(title: "A", details: "", isPublic: false, as: me)
        let b = try repo.create(title: "B", details: "", isPublic: false, as: me)
        try repo.add(movie(1), to: a, as: me)
        try repo.add(movie(1), to: b, as: me)
        let saved = repo.watchLater(of: me)
        XCTAssertEqual(saved.items.map(\.movieID), [1], "добавили в подборку — появился в Saved один раз")

        try repo.remove(movieID: 1, from: saved, as: me)
        XCTAssertTrue(saved.items.isEmpty && a.items.isEmpty && b.items.isEmpty, "из Saved — значит отовсюду")

        // Фильм, положенный в подборку до появления Saved.
        let old = CollectionItem(movie: movie(3))
        ctx.insert(old)
        old.collection = a
        try ctx.save()
        repo.ensureSystemCollections(for: me)
        repo.ensureSystemCollections(for: me)
        XCTAssertEqual(saved.items.map(\.movieID), [3])
    }

    func testGenreRankingSortsByFrequency() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let deps = AppDependencies.local(context: container.mainContext, catalog: UITestCatalog(), secrets: InMemorySecretStore())
        try deps.session.register(username: "genrey", password: "password1")
        let me = try XCTUnwrap(deps.session.currentUser)
        let c = try deps.collections.create(title: "G", details: "", isPublic: true, as: me)
        func movie(_ id: Int, _ g: [String]) -> Movie {
            Movie(
                id: id, title: "M\(id)", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: nil,
                voteAverage: nil, runtime: nil, genres: g.map { .init(id: 0, name: $0) })
        }
        try deps.collections.add(movie(1, ["Drama", "Crime"]), to: c, as: me)
        try deps.collections.add(movie(2, ["Drama"]), to: c, as: me)
        try deps.collections.add(movie(3, ["Comedy", "Drama"]), to: c, as: me)
        try deps.collections.add(movie(4, ["Crime"]), to: c, as: me)
        let model = deps.makeCollectionDetailViewModel(c)
        XCTAssertEqual(model.genreRanking, ["Drama", "Crime", "Comedy"])
    }
}

final class PeopleTests: XCTestCase {
    func testMovieDecodesCreditsAndKeyCrew() throws {
        let json = #"""
            {"id":1,"title":"T","credits":{
              "cast":[{"id":2,"name":"B","character":"Hero","profile_path":"/b.jpg","order":1,"credit_id":"c2"},
                      {"id":1,"name":"A","character":"Lead","profile_path":null,"order":0,"credit_id":"c1"}],
              "crew":[{"id":9,"name":"Dir","job":"Director","department":"Directing","credit_id":"d"},
                      {"id":8,"name":"Wri","job":"Screenplay","department":"Writing","credit_id":"w"},
                      {"id":7,"name":"Cam","job":"Director of Photography","department":"Camera","credit_id":"p"}]}}
            """#
        let movie = try TMDBClient.decoder.decode(Movie.self, from: Data(json.utf8))
        let credits = try XCTUnwrap(movie.credits)
        XCTAssertEqual(credits.orderedCast.map(\.name), ["A", "B"], "главные первыми")
        XCTAssertEqual(credits.cast.first?.profilePath, "/b.jpg")
        XCTAssertEqual(credits.keyCrew(limit: 5).map(\.job), ["Director", "Screenplay", "Director of Photography"])
        XCTAssertEqual(credits.keyCrew(limit: 2).count, 2)
        XCTAssertEqual(credits.crewByDepartment().map(\.department), ["Directing", "Writing", "Camera"])
    }

    func testPersonDecodingAndFilmographyRanking() throws {
        let json = #"""
            {"id":5,"name":"Actor","biography":"Bio","birthday":"1970-01-01","place_of_birth":"Town",
             "profile_path":"/a.jpg","known_for_department":"Acting",
             "movie_credits":{"cast":[
               {"id":1,"title":"Small","character":"X","poster_path":"/s.jpg","release_date":"2001-01-01","popularity":3,"credit_id":"a"},
               {"id":2,"title":"Big","character":"Y","poster_path":"/b.jpg","release_date":"2010-01-01","popularity":90,"credit_id":"b"},
               {"id":3,"title":"Ghost","character":"Z","poster_path":null,"release_date":"","popularity":99,"credit_id":"c"}],
              "crew":[{"id":2,"title":"Big","job":"Producer","poster_path":"/b.jpg","release_date":"2010-01-01","popularity":90,"credit_id":"d"},
                      {"id":2,"title":"Big","job":"Director","poster_path":"/b.jpg","release_date":"2010-01-01","popularity":90,"credit_id":"e"}]}}
            """#
        let person = try TMDBClient.decoder.decode(Person.self, from: Data(json.utf8))
        XCTAssertEqual(person.placeOfBirth, "Town")
        XCTAssertEqual(person.actingCredits.map(\.title), ["Big", "Small"], "популярные первыми, без пустых записей")
        XCTAssertEqual(person.crewCredits.count, 1, "один фильм — одна запись")
        XCTAssertEqual(person.actingCredits.first?.movie.id, 2)
        XCTAssertEqual(person.lifeSpan, "1970-01-01")
    }

    func testPeoplePageDecoding() throws {
        let json = #"{"page":1,"total_pages":2,"results":[{"id":1,"name":"N","profile_path":null,"known_for_department":"Acting"}]}"#
        let page = try TMDBClient.decoder.decode(PersonPage.self, from: Data(json.utf8))
        XCTAssertEqual(page.results.first?.knownForDepartment, "Acting")
    }

    func testCreditsSurviveCacheRoundTrip() throws {
        let credits = Credits(cast: [CastMember(id: 1, name: "A", character: "C", profilePath: "/p", order: 0, creditId: "x")], crew: [])
        let movie = Movie(
            id: 1, title: "T", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: nil, voteAverage: nil,
            runtime: nil, genres: nil, credits: credits)
        let data = try JSONEncoder().encode(movie)
        let back = try TMDBClient.decoder.decode(Movie.self, from: data)
        XCTAssertEqual(back.credits?.cast.first?.profilePath, "/p")
    }
}

final class SeriesTests: XCTestCase {
    func testTVShowMapsToNegativeIDMovie() throws {
        let json = #"""
            {"page":1,"total_pages":4,"results":[{"id":1399,"name":"Show","overview":"o","poster_path":"/p.jpg",
              "backdrop_path":"/b.jpg","first_air_date":"2011-04-17","vote_average":8.4}]}
            """#
        let page = try TMDBClient.decoder.decode(TVPageDTO.self, from: Data(json.utf8)).moviePage
        let show = try XCTUnwrap(page.results.first)
        XCTAssertEqual(show.id, -1399)
        XCTAssertTrue(show.isSeries)
        XCTAssertEqual(show.title, "Show")
        XCTAssertEqual(show.year, "2011")
        XCTAssertEqual(show.backdropPath, "/b.jpg")
        XCTAssertEqual(page.totalPages, 4)
    }

    func testTVDetailsKeepRuntimeGenresAndCredits() throws {
        let json = #"""
            {"id":5,"name":"S","episode_run_time":[45,50],"genres":[{"id":1,"name":"Drama"}],
             "credits":{"cast":[{"id":2,"name":"A","character":"C","order":0}],"crew":[]}}
            """#
        let movie = try TMDBClient.decoder.decode(TVShowDTO.self, from: Data(json.utf8)).movie
        XCTAssertEqual(movie.runtime, 45)
        XCTAssertEqual(movie.genres?.first?.name, "Drama")
        XCTAssertEqual(movie.credits?.cast.first?.name, "A")
        XCTAssertFalse(Movie(id: 3, title: "F", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: nil, voteAverage: nil, runtime: nil, genres: nil).isSeries)
    }
}

final class DiscoverTests: XCTestCase {
    private func value(_ items: [URLQueryItem], _ name: String) -> String? { items.first { $0.name == name }?.value }

    func testQueryItemsForMovieFilter() {
        var f = DiscoverFilter()
        f.genres = [27, 53]
        f.yearFrom = 1990
        f.yearTo = 1999
        f.minRating = 7
        f.sort = .rating
        f.maxRuntime = 90
        f.language = "ko"
        let q = f.queryItems()
        XCTAssertEqual(value(q, "with_genres"), "27,53")
        XCTAssertEqual(value(q, "primary_release_date.gte"), "1990-01-01")
        XCTAssertEqual(value(q, "primary_release_date.lte"), "1999-12-31")
        XCTAssertEqual(value(q, "vote_average.gte"), "7.0")
        XCTAssertEqual(value(q, "vote_count.gte"), "400", "рейтинговая сортировка отсекает фильмы с парой оценок")
        XCTAssertEqual(value(q, "sort_by"), "vote_average.desc")
        XCTAssertEqual(value(q, "with_runtime.lte"), "90")
        XCTAssertEqual(value(q, "with_original_language"), "ko")
        XCTAssertEqual(f.activeCount, 6)
    }

    func testSeriesUsesTVDateKeysAndNewReleasesAreNotFuture() {
        var f = DiscoverFilter(series: true)
        f.sort = .newest
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        let q = f.queryItems(today: today)
        XCTAssertEqual(value(q, "sort_by"), "first_air_date.desc")
        XCTAssertNotNil(value(q, "first_air_date.lte"), "новинки без ещё не вышедшего")
        XCTAssertNil(value(q, "primary_release_date.lte"))
    }

    func testRecentAndUpcomingWindows() {
        let today = Date(timeIntervalSince1970: 1_800_000_000)
        var recent = DiscoverFilter(); recent.releasedWithinDays = 30
        var soon = DiscoverFilter(); soon.upcomingWithinDays = 60
        let a = recent.queryItems(today: today), b = soon.queryItems(today: today)
        XCTAssertLessThan(value(a, "primary_release_date.gte")!, value(a, "primary_release_date.lte")!)
        XCTAssertGreaterThan(value(b, "primary_release_date.gte")!, value(a, "primary_release_date.lte")!, "будущее после сегодняшнего дня")
    }

    func testCacheKeyChangesWithFilterAndPage() {
        var a = DiscoverFilter(); a.genres = [27]
        var b = DiscoverFilter(); b.genres = [35]
        XCTAssertNotEqual(a.cacheKey(page: 1), b.cacheKey(page: 1))
        XCTAssertNotEqual(a.cacheKey(page: 1), a.cacheKey(page: 2))
        XCTAssertEqual(a.cacheKey(page: 1), a.cacheKey(page: 1))
    }

    @MainActor
    func testEditorialFileIsSane() throws {
        let entries = EditorialSeeder.loadEntries()
        XCTAssertGreaterThanOrEqual(entries.count, 30)
        XCTAssertEqual(Set(entries.map(\.id)).count, entries.count, "ключи уникальны")
        for e in entries {
            XCTAssertTrue((5...15).contains(e.items.count), "\(e.id): от 5 до 15 фильмов, сейчас \(e.items.count)")
            XCTAssertFalse(e.description.isEmpty)
            XCTAssertTrue(CollectionTheme.all.contains { $0.id == e.theme }, "тема \(e.theme) существует")
            XCTAssertEqual(e.kind == "tv", e.items.allSatisfy { $0.id < 0 }, "сериалы — с отрицательным id")
            XCTAssertEqual(Set(e.items.map(\.id)).count, e.items.count)
        }
    }

    @MainActor
    func testFeedSectionsReferenceExistingEditorialKeys() {
        let keys = Set(EditorialSeeder.loadEntries().map(\.id))
        for series in [false, true] {
            for section in FeedSection.sections(series: series) {
                if case .collections(let used) = section { XCTAssertTrue(used.allSatisfy(keys.contains), "\(used)") }
            }
        }
    }
}

@MainActor
final class EditorialSeederTests: XCTestCase {
    func testSeedCreatesRankedPublicCollectionsOnce() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        EditorialSeeder.seedIfNeeded(ctx)
        EditorialSeeder.seedIfNeeded(ctx)  // идемпотентно
        let editor = try XCTUnwrap(try ctx.fetch(FetchDescriptor<UserAccount>()).first { $0.username == EditorialSeeder.username })
        XCTAssertEqual(editor.shownName, "Novistar")
        XCTAssertEqual(editor.collections.count, EditorialSeeder.loadEntries().count)
        let top = try XCTUnwrap(editor.collections.first { $0.editorialKey == "movie-top" })
        XCTAssertTrue(top.isPublic)
        XCTAssertEqual(top.items.count, 10)
        XCTAssertEqual(top.items(sortedBy: .manual).first?.position, 0)
        XCTAssertEqual(top.sortedItems.first?.position, 0, "обложка — фильм с первого места")
        let repo = LocalCollectionRepository(context: ctx)
        XCTAssertFalse(repo.editorialCollections(series: false).isEmpty)
        XCTAssertTrue(repo.editorialCollections(series: true).allSatisfy { $0.editorialKey.hasPrefix("tv-") })
    }

    func testEditorialCollectionCanBeSavedByUser() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        EditorialSeeder.seedIfNeeded(ctx)
        let deps = AppDependencies.local(context: ctx, catalog: TMDBClient(apiKey: ""), secrets: InMemorySecretStore())
        try deps.session.register(username: "saverx", password: "password1")
        let me = try XCTUnwrap(deps.session.currentUser)
        let c = try XCTUnwrap(deps.collections.editorialCollections(series: false).first)
        try deps.social.setSaved(true, c, as: me)
        XCTAssertEqual(deps.social.saveCount(of: c), 1)
        XCTAssertEqual(deps.social.savedCollections(of: me).map(\.id), [c.id])
        XCTAssertEqual(deps.makeCollectionDetailViewModel(c).sort, .manual, "порядок редакции — по рейтингу")
    }

}

@MainActor
final class FeedStoreTests: XCTestCase {
    private actor Counter {
        var value = 0
        func bump() { value += 1 }
    }

    func testRowModelIsLoadedOnceAndSharedAcrossAppearances() async throws {
        let counter = Counter()
        let model = MovieListModel { _ in
            await counter.bump()
            return MoviePage(page: 1, results: [], totalPages: 1)
        }
        await model.loadFirstIfNeeded()
        await model.loadFirstIfNeeded()
        await model.loadFirstIfNeeded()
        let calls = await counter.value
        XCTAssertEqual(calls, 1, "повторное появление ряда не перезагружает данные")

        let container = try AppSchema.makeContainer(inMemory: true)
        let deps = AppDependencies.local(context: container.mainContext, catalog: TMDBClient(apiKey: ""), secrets: InMemorySecretStore())
        let source = ListSource.trending(series: false)
        XCTAssertTrue(deps.feedModel(for: source) === deps.feedModel(for: source))
        XCTAssertFalse(deps.feedModel(for: source) === deps.feedModel(for: .trending(series: true)))
    }

    func testSavedMovieLookupFollowsChanges() throws {
        let container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        let secrets = InMemorySecretStore()
        let session = AppSession(auth: LocalAuthProvider(context: ctx, secrets: secrets), secrets: secrets)
        try session.register(username: "cachey", password: "password1")
        let me = try XCTUnwrap(session.currentUser)
        let repo = LocalCollectionRepository(context: ctx)
        let c = try repo.create(title: "C", details: "", isPublic: true, as: me)
        let movie = Movie(id: 77, title: "M", overview: nil, posterPath: nil, backdropPath: nil, releaseDate: nil, voteAverage: nil, runtime: nil, genres: nil)
        XCTAssertFalse(repo.isMovieSaved(77, by: me))
        try repo.add(movie, to: c, as: me)
        XCTAssertTrue(repo.isMovieSaved(77, by: me), "кэш сбрасывается после изменения")
        try repo.remove(movieID: 77, from: repo.watchLater(of: me), as: me)
        XCTAssertFalse(repo.isMovieSaved(77, by: me))
    }
}

final class ExtrasTests: XCTestCase {
    private func decode(_ json: String, series: Bool = false, region: String = "US") throws -> TitleExtras {
        try ExtrasDTO.decoder.decode(ExtrasDTO.self, from: Data(json.utf8)).extras(series: series, region: region)
    }

    func testMovieExtrasTrailerCertificationMoneyProvidersAndFranchise() throws {
        let json = #"""
            {"tagline":"Hello","status":"Released","budget":63000000,"revenue":467000000,
             "videos":{"results":[
               {"key":"old","name":"Old","site":"YouTube","type":"Trailer","official":false,"iso_639_1":"en","published_at":"2010-01-01"},
               {"key":"best","name":"Official","site":"YouTube","type":"Trailer","official":true,"iso_639_1":"en","published_at":"2011-01-01"},
               {"key":"vimeo","name":"V","site":"Vimeo","type":"Trailer","official":true,"iso_639_1":"en","published_at":"2020-01-01"},
               {"key":"tease","name":"T","site":"YouTube","type":"Teaser","official":true,"iso_639_1":"en","published_at":"2012-01-01"}]},
             "images":{"backdrops":[{"file_path":"/b1.jpg","width":1920,"height":1080}],"posters":[{"file_path":"/p1.jpg","width":500,"height":750}]},
             "similar":{"results":[{"id":5,"title":"Sim","poster_path":"/s.jpg","release_date":"2001-01-01","vote_average":7},{"id":6,"title":"NoPoster","poster_path":null}]},
             "recommendations":{"results":[{"id":7,"title":"Rec","poster_path":"/r.jpg"}]},
             "keywords":{"keywords":[{"name":"dystopia"},{"name":"hacker"}]},
             "release_dates":{"results":[{"iso_3166_1":"US","release_dates":[{"certification":"","type":1},{"certification":"R","type":3}]}]},
             "watch/providers":{"results":{"US":{"link":"https://x","flatrate":[{"provider_id":8,"provider_name":"Netflix","logo_path":"/n.jpg"}],"rent":[{"provider_id":2,"provider_name":"Apple","logo_path":"/a.jpg"}]}}},
             "belongs_to_collection":{"id":2344,"name":"The Matrix Collection"}}
            """#
        let e = try decode(json)
        XCTAssertEqual(e.trailer?.key, "best", "официальный YouTube-трейлер, не Vimeo и не тизер")
        XCTAssertEqual(e.certification, "R", "пустые значения пропускаются")
        XCTAssertEqual(e.budget, 63_000_000)
        XCTAssertTrue(e.hasMoney)
        XCTAssertEqual(e.keywords, ["dystopia", "hacker"])
        XCTAssertEqual(e.similar.map(\.id), [5], "без постера не показываем")
        XCTAssertEqual(e.recommendations.first?.title, "Rec")
        XCTAssertEqual(e.backdrops.first?.path, "/b1.jpg")
        XCTAssertEqual(e.providers?.stream.first?.name, "Netflix")
        XCTAssertEqual(e.providers?.rent.count, 1)
        XCTAssertEqual(e.franchise?.id, 2344)
        XCTAssertEqual(e.tagline, "Hello")
    }

    func testSeriesExtrasUseNegativeIDsSeasonsAndContentRating() throws {
        let json = #"""
            {"similar":{"results":[{"id":9,"name":"Other show","poster_path":"/o.jpg","first_air_date":"2015-05-05"}]},
             "keywords":{"results":[{"name":"crime"}]},
             "content_ratings":{"results":[{"iso_3166_1":"DE","rating":"16"},{"iso_3166_1":"US","rating":"TV-MA"}]},
             "seasons":[{"season_number":0,"name":"Specials","episode_count":3},
                        {"season_number":1,"name":"Season 1","episode_count":8,"air_date":"2020-01-01","vote_average":8.1}]}
            """#
        let e = try decode(json, series: true, region: "RU")
        XCTAssertEqual(e.similar.first?.id, -9)
        XCTAssertEqual(e.similar.first?.year, "2015")
        XCTAssertEqual(e.keywords, ["crime"])
        XCTAssertEqual(e.certification, "TV-MA", "нет своей страны — берём US")
        XCTAssertEqual(e.seasons.map(\.number), [1], "«Specials» убраны")
        XCTAssertEqual(e.seasons.first?.year, "2020")
        XCTAssertNil(e.trailer)
        XCTAssertNil(e.providers)
    }

    func testRegionSpecificProvidersAndTeaserFallback() throws {
        let json = #"""
            {"videos":{"results":[{"key":"t","name":"Tease","site":"YouTube","type":"Teaser","official":false,"iso_639_1":"en","published_at":"2021-01-01"}]},
             "watch/providers":{"results":{"DE":{"flatrate":[{"provider_id":1,"provider_name":"DE only","logo_path":null}]},
                                           "US":{"flatrate":[{"provider_id":2,"provider_name":"US only","logo_path":null}]}}}}
            """#
        let de = try decode(json, region: "DE")
        XCTAssertEqual(de.providers?.stream.first?.name, "DE only")
        XCTAssertEqual(de.trailer?.key, "t", "нет трейлера — берём тизер")
        let fr = try decode(json, region: "FR")
        XCTAssertEqual(fr.providers?.stream.first?.name, "US only", "нет страны — запасной вариант US")
    }

    func testSeasonDetailDecodingAndMoneyFormat() throws {
        let json = #"""
            {"id":1,"name":"Season 1","overview":"o","season_number":1,
             "episodes":[{"id":10,"name":"Pilot","episode_number":1,"air_date":"2020-01-01","runtime":58,"still_path":"/s.jpg","vote_average":8.7,"vote_count":120}]}
            """#
        let season = try TMDBClient.decoder.decode(SeasonDetail.self, from: Data(json.utf8))
        XCTAssertEqual(season.episodes.first?.voteAverage, 8.7)
        XCTAssertEqual(season.episodes.first?.stillPath, "/s.jpg")
        XCTAssertEqual(MoneyFormat.short(63_000_000), "$63M")
        XCTAssertEqual(MoneyFormat.short(1_260_000_000), "$1.3B")
        XCTAssertEqual(MoneyFormat.short(450_000), "$450K")
    }

    func testExtrasSurviveCacheRoundTrip() throws {
        var e = TitleExtras()
        e.keywords = ["a"]
        e.certification = "PG"
        e.videos = [TitleVideo(key: "k", name: "n", type: "Trailer", official: true, language: "en", publishedAt: nil)]
        let back = try TMDBClient.decoder.decode(TitleExtras.self, from: JSONEncoder().encode(e))
        XCTAssertEqual(back, e)
    }
}

@MainActor
final class SystemCollectionTests: XCTestCase {
    /// Контейнер должен жить всё время теста, иначе SwiftData сбрасывает модели.
    private var container: ModelContainer!

    private func setup(_ name: String) throws -> (LocalCollectionRepository, UserAccount, AppSession) {
        container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        let secrets = InMemorySecretStore()
        let session = AppSession(auth: LocalAuthProvider(context: ctx, secrets: secrets), secrets: secrets)
        try session.register(username: name, password: "password1")
        return (LocalCollectionRepository(context: ctx), try XCTUnwrap(session.currentUser), session)
    }

    private func movie(_ id: Int) -> Movie {
        Movie(id: id, title: "M\(id)", overview: nil, posterPath: "/p.jpg", backdropPath: nil, releaseDate: nil, voteAverage: nil, runtime: nil, genres: nil)
    }

    func testSavedAndWatchedAreCreated() throws {
        let (repo, me, _) = try setup("saver2")
        repo.ensureSystemCollections(for: me)
        repo.ensureSystemCollections(for: me)  // идемпотентно
        XCTAssertEqual(me.collections.filter(\.isWatchLater).count, 1)
        XCTAssertEqual(me.collections.filter(\.isWatched).count, 1)
        XCTAssertFalse(me.collections.contains { $0.isPublic })
        XCTAssertTrue(repo.collections(ownedBy: me).isEmpty, "системные не попадают в обычные")
        XCTAssertTrue(me.collections(visibleTo: me).isEmpty)
    }

    func testWatchedIsSeparateFromSaved() throws {
        let (repo, me, _) = try setup("viewer")
        let watched = repo.watched(of: me)
        try repo.add(movie(5), to: watched, as: me)
        XCTAssertTrue(repo.isMovieSaved(5, by: me), "вместо «+» должна быть галочка")
        XCTAssertFalse(repo.watchLater(of: me).items.contains { $0.movieID == 5 })
        XCTAssertThrowsError(try repo.delete(watched, as: me))
    }

    func testSystemCollectionsCannotBeChanged() throws {
        let (repo, me, _) = try setup("guarded")
        XCTAssertTrue(repo.existingWatchLater(of: me) == nil, "existing* ничего не создаёт")
        let saved = repo.watchLater(of: me)
        XCTAssertThrowsError(try repo.delete(saved, as: me)) { XCTAssertEqual($0 as? CollectionError, .systemCollection) }
        XCTAssertThrowsError(try repo.update(saved, title: "x", details: "", isPublic: true, as: me))
        XCTAssertThrowsError(try repo.pin(saved, as: me))
    }

    func testSetProfilePosterKeepsOtherFields() throws {
        let (_, me, session) = try setup("poster")
        try session.updateProfile(ProfileEdit(displayName: "Pat", bio: "hello", isPrivate: true))
        try session.setProfilePoster(BannerChoice(movieID: 7, title: "T", backdropPath: "/still.jpg", posterPath: "/p.jpg"))
        XCTAssertEqual(me.displayName, "Pat")
        XCTAssertEqual(me.bio, "hello")
        XCTAssertTrue(me.isProfilePrivate)
        XCTAssertEqual(me.bannerChoice?.imagePath, "/still.jpg")
    }
}

@MainActor
final class TitleCollectionsTests: XCTestCase {
    private var container: ModelContainer!

    func testFindsPublicCollectionsWithTitleAndPrefersOneEditorial() throws {
        container = try AppSchema.makeContainer(inMemory: true)
        let ctx = container.mainContext
        let secrets = InMemorySecretStore()
        let session = AppSession(auth: LocalAuthProvider(context: ctx, secrets: secrets), secrets: secrets)
        try session.register(username: "author", password: "password1")
        let author = try XCTUnwrap(session.currentUser)
        let repo = LocalCollectionRepository(context: ctx)
        let social = LocalSocialRepository(context: ctx)
        let m = Movie(id: 7, title: "Seven", overview: nil, posterPath: "/p.jpg", backdropPath: nil, releaseDate: nil, voteAverage: nil, runtime: nil, genres: nil)
        let other = Movie(id: 8, title: "Eight", overview: nil, posterPath: "/p.jpg", backdropPath: nil, releaseDate: nil, voteAverage: nil, runtime: nil, genres: nil)

        var made: [MovieCollection] = []
        for i in 0..<3 {
            let c = try repo.create(title: "C\(i)", details: "", isPublic: true, as: author)
            try repo.add(m, to: c, as: author)
            made.append(c)
        }
        let without = try repo.create(title: "No", details: "", isPublic: true, as: author)
        try repo.add(other, to: without, as: author)
        let hidden = try repo.create(title: "Hidden", details: "", isPublic: false, as: author)
        try repo.add(m, to: hidden, as: author)
        made[2].editorialKey = "top"

        let found = TitleCollections.find(movieID: 7, repo: repo, social: social, viewer: nil)
        XCTAssertEqual(found.editorial.map(\.title), ["C2"])
        XCTAssertEqual(Set(found.users.map(\.title)), ["C0", "C1"])
        let preview = TitleCollections.preview(found)
        XCTAssertEqual(preview.count, 3)
        XCTAssertEqual(preview.first?.title, "C2", "редакционная первой")
    }
}
