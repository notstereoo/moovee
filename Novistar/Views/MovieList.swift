import SwiftData
import SwiftUI

// MARK: - Сетка фильмов

struct CardAction: Identifiable {
    let id = UUID()
    let title: String
    let systemImage: String
    var isDestructive = false
    let handler: () -> Void
}

/// Ровная сетка по три в ряд: обложки одного размера, под каждой всегда две строки названия и строка с годом,
/// поэтому ряды не «скачут».
struct MovieGrid: View {
    let movies: [Movie]
    var showsSave = false
    var onAppearCard: ((Movie) -> Void)?
    /// Если задано, нажатие вызывает это действие (поиск запоминает открытое), иначе обычный переход.
    var onOpen: ((Movie) -> Void)?
    var actions: (Movie) -> [CardAction] = { _ in [] }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(movies) { card($0) }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder
    private func open(_ movie: Movie, @ViewBuilder label: () -> some View) -> some View {
        if let onOpen {
            Button { onOpen(movie) } label: { label() }.buttonStyle(.plain)
        } else {
            NavigationLink(value: movie) { label() }.buttonStyle(.plain)
        }
    }

    private func card(_ movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                open(movie) { PosterImage(path: movie.posterPath, title: movie.title, size: .w342) }
                if showsSave {
                    SaveMovieButton(movie: movie, size: 28, glass: false).padding(5)
                }
            }
            open(movie) { caption(movie) }
        }
        .onAppear { onAppearCard?(movie) }
        .contextMenu {
            ForEach(actions(movie)) { a in
                Button(role: a.isDestructive ? .destructive : nil) {
                    a.handler()
                } label: {
                    Label(a.title, systemImage: a.systemImage)
                }
            }
        }
    }

    /// Подпись всегда занимает место под две строки названия и год, а год идёт сразу под названием.
    private func caption(_ movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(" ").font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
            Text(" ").font(.caption2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hidden()
        .overlay(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 2) {
                Text(movie.title).font(.caption.weight(.semibold)).lineLimit(2)
                Text(meta(movie)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .multilineTextAlignment(.leading)
        }
        .contentShape(Rectangle())
    }

    private func meta(_ m: Movie) -> String {
        var parts: [String] = []
        if let y = m.year { parts.append(y) }
        if let r = m.voteAverage, r > 0 { parts.append("★ " + String(format: "%.1f", r)) }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }
}

struct OfflineBanner: View {
    var body: some View {
        Label("No connection to the catalog. Showing saved data.", systemImage: "icloud.slash")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
    }
}

// MARK: - Контент списка со всеми состояниями

struct MovieListContent: View {
    let model: MovieListModel
    var emptyTitle: String
    var emptyMessage: String
    var onOpen: ((Movie) -> Void)? = nil

    var body: some View {
        ScrollView {
            switch model.phase {
            case .loading:
                SkeletonGrid().padding(.top, 8)
            case .failed(let message):
                ErrorStateView(message: message) { Task { await model.loadFirst() } }.padding(.top, 60)
            case .empty:
                ContentUnavailableView(emptyTitle, systemImage: "film.stack", description: Text(emptyMessage)).padding(
                    .top, 60)
            case .loaded:
                if model.isShowingCached { OfflineBanner() }
                MovieGrid(
                    movies: model.movies,
                    showsSave: true,
                    onAppearCard: { m in Task { await model.loadMoreIfNeeded(current: m) } },
                    onOpen: onOpen)
                footer
            }
        }
        .refreshable { await model.refresh() }
    }

    @ViewBuilder
    private var footer: some View {
        if model.isLoadingMore {
            ProgressView().padding()
        } else if model.loadMoreFailed {
            Button("Could not load more. Retry") {
                if let last = model.movies.last { Task { await model.loadMoreIfNeeded(current: last) } }
            }
            .padding()
        }
        TMDBAttribution()
    }
}

enum MediaKind: String, CaseIterable, Identifiable {
    case movies, series
    var id: String { rawValue }
}

// MARK: - Поиск

enum SearchScope: String, CaseIterable, Identifiable {
    case all, movies, series, people, collections
    var id: String { rawValue }

    var prompt: LocalizedStringKey {
        switch self {
        case .all: "Movies, series, people"
        case .movies: "Movie title"
        case .series: "Series title"
        case .people: "Actor, or @username"
        case .collections: "Title, genre, film or tag"
        }
    }
}

/// Один результат раздела «All»: фильм, сериал или человек.
enum SearchHit: Identifiable, Hashable {
    case title(Movie), person(PersonSummary)

    var id: String {
        switch self {
        case .title(let movie): "title-\(movie.id)"
        case .person(let person): "person-\(person.id)"
        }
    }

    private var name: String {
        switch self {
        case .title(let movie): movie.title
        case .person(let person): person.name
        }
    }

    private var popularity: Double {
        switch self {
        case .title(let movie): movie.popularity ?? 0
        case .person(let person): person.popularity ?? 0
        }
    }

    /// Самые популярные сверху; точное совпадение с запросом весит втрое больше, начало названия — в полтора раза.
    static func ranked(query: String, movies: [Movie], series: [Movie], people: [PersonSummary]) -> [SearchHit] {
        func normalized(_ text: String) -> String {
            let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return folded.hasPrefix("the ") ? String(folded.dropFirst(4)) : folded
        }
        let wanted = normalized(query)
        let hits = movies.map(SearchHit.title) + series.map(SearchHit.title) + people.map(SearchHit.person)
        return hits
            .map { hit -> (score: Double, hit: SearchHit) in
                let name = normalized(hit.name)
                // Похожее на слух («Дикаприо», «Shvarceneger») тоже поднимается, чтобы его не забили посторонние хиты.
                let weight: Double =
                    name == wanted ? 3 : name.hasPrefix(wanted) ? 1.5
                    : FuzzyMatch.score(query, hit.name) >= FuzzyMatch.good ? 1.4 : 1
                return (hit.popularity * weight, hit)
            }
            .sorted { $0.score > $1.score }
            .map(\.hit)
    }
}

/// Результаты поиска внутри ленты: строка поиска и вкладки «Movies / Series / People» рисует сама лента.
struct SearchResultsView: View {
    let query: String
    let scope: SearchScope
    /// Если задано, фильмы и люди показываются строками, а открытие идёт через это действие (вкладка поиска
    /// запоминает открытое). Без него — прежний вид внутри Home.
    var onOpen: ((RecentSearch) -> Void)? = nil
    var opaque = true
    /// Отступ сверху под переключатель разделов (на вкладке Search — под закреплённую шапку).
    var topInset: CGFloat = 12
    @State private var collections: [MovieCollection] = []
    @State private var collectionsLoaded = false
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @Environment(\.modelContext) private var modelContext
    @State private var model: MovieListModel?
    @State private var people: [PersonSummary] = []
    @State private var users: [UserHit] = []
    @State private var hits: [SearchHit] = []
    @State private var peopleState: PeopleState = .idle
    @State private var retry = 0
    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private enum PeopleState: Equatable { case idle, loading, loaded, failed(String) }

    var body: some View {
        // Именно ZStack, не Group: модификаторы Group вешаются на его содержимое, и пока оно пустое, `.task`
        // с самим поиском не запускается.
        ZStack {
            if trimmed.isEmpty {
                ContentUnavailableView(
                    "Search movies, series and people", systemImage: "magnifyingglass",
                    description: Text("Find a movie, a series, an actor, a collection, or a user by @username."))
            } else if scope == .all {
                allResults
            } else if scope == .collections {
                collectionResults
            } else if scope != .people, let model {
                MovieListContent(
                    model: model, emptyTitle: "Nothing found",
                    emptyMessage: "Try changing your query or check the spelling.",
                    onOpen: onOpen.map { open in { open(.title($0)) } })
                    .scrollDismissesKeyboard(.immediately)
            } else if scope == .people {
                peopleResults
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Зазор под переключателем «Movies / Series / People», чтобы он не наезжал на результаты.
        .contentMargins(.top, topInset, for: .scrollContent)
        .background { if opaque { Color(.systemBackground) } }
        .task(id: "\(trimmed)|\(scope.rawValue)|\(retry)") {
            let q = trimmed
            guard !q.isEmpty else {
                model = nil; people = []; users = []; hits = []; peopleState = .idle; collections = []; collectionsLoaded = false
                return
            }
            try? await Task.sleep(for: .milliseconds(400))  // debounce
            guard !Task.isCancelled else { return }
            switch scope {
            case .all:
                await searchEverything(q)
            case .collections:
                collectionsLoaded = false
                let found = await findCollections(q)
                guard !Task.isCancelled else { return }
                collections = found
                collectionsLoaded = true
            case .movies, .series:
                let m = dependencies.makeSearchModel(query: q, series: scope == .series)
                model = m
                await m.loadFirst()
            case .people:
                peopleState = .loading
                do {
                    // «@» — ищем только пользователей по никнейму, без актёров из каталога.
                    let found = await findUsers(q)
                    let catalogPeople = q.hasPrefix("@") ? [] : try await dependencies.catalog.searchPeople(query: q, page: 1).results
                    guard !Task.isCancelled else { return }
                    users = found
                    people = catalogPeople
                    peopleState = .loaded
                } catch is CancellationError {
                    return
                } catch {
                    peopleState = .failed(userMessage(for: error))
                }
            }
        }
    }

    /// Раздел «All»: фильмы, сериалы, люди и подборки разом. Ошибка показывается, только если не ответил никто.
    private func searchEverything(_ q: String) async {
        peopleState = .loading
        // «@» — только пользователи приложения.
        if q.hasPrefix("@") {
            let found = await findUsers(q)
            guard !Task.isCancelled else { return }
            users = found; hits = []; collections = []
            peopleState = .loaded
            return
        }
        let catalog = dependencies.catalog
        async let movies = catalog.search(query: q, page: 1)
        async let series = catalog.searchSeries(query: q, page: 1)
        async let persons = catalog.searchPeople(query: q, page: 1)
        var failure: Error?
        var foundMovies: [Movie] = [], foundSeries: [Movie] = [], foundPeople: [PersonSummary] = []
        do { foundMovies = try await movies.results } catch { failure = error }
        do { foundSeries = try await series.results } catch { failure = error }
        do { foundPeople = try await persons.results } catch { failure = error }
        let foundCollections = await findCollections(q)
        guard !Task.isCancelled else { return }
        users = []
        hits = SearchHit.ranked(query: q, movies: foundMovies, series: foundSeries, people: foundPeople)
        collections = foundCollections
        if let failure, hits.isEmpty, collections.isEmpty {
            peopleState = .failed(userMessage(for: failure))
        } else {
            peopleState = .loaded
        }
    }

    @ViewBuilder
    private var allResults: some View {
        switch peopleState {
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ErrorStateView(message: message) { retry += 1 }
        case .loaded:
            if hits.isEmpty && users.isEmpty && collections.isEmpty {
                ContentUnavailableView(
                    "Nothing found", systemImage: "magnifyingglass",
                    description: Text("Try changing your query or check the spelling."))
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if let top = hits.first {
                            sectionTitle("Top result")
                            hitRow(top, large: true)
                                .padding(12)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        if hits.count > 1 {
                            sectionTitle("More results")
                            ForEach(Array(hits.dropFirst().prefix(12))) { hit in
                                hitRow(hit, large: false).padding(.vertical, 8)
                                Divider()
                            }
                        }
                        if !users.isEmpty {
                            sectionTitle("Users")
                            ForEach(users) { userRow($0).padding(.vertical, 8) }
                        }
                        if !collections.isEmpty {
                            sectionTitle("Collections")
                            SocialCollectionCards(collections: Array(collections.prefix(3)))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.headline).padding(.top, 14).padding(.bottom, 8)
    }

    @ViewBuilder
    private func hitRow(_ hit: SearchHit, large: Bool) -> some View {
        switch hit {
        case .title(let movie):
            openRow(.title(movie), link: movie) {
                hitLabel(movie.title, detail: [movie.isSeries ? "Series" : "Movie", movie.year].compactMap { $0 }.joined(separator: " · "), large: large) {
                    PosterImage(path: movie.posterPath, title: movie.title, size: .w185)
                        .frame(width: large ? 72 : 46)
                }
            }
        case .person(let person):
            openRow(.person(person.ref), link: person.ref) {
                let role = switch person.knownForDepartment {
                case "Acting": "Actor"
                case "Directing": "Director"
                default: "Person"
                }
                hitLabel(person.name, detail: role, large: large) {
                    PersonAvatar(path: person.profilePath, name: person.name, size: large ? 72 : 46)
                }
            }
        }
    }

    private func hitLabel(_ name: String, detail: String, large: Bool, @ViewBuilder image: () -> some View) -> some View {
        HStack(spacing: 14) {
            image()
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(large ? .title3.weight(.semibold) : .subheadline.weight(.semibold)).lineLimit(2)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.primary)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Пользователи приложения по «@никнейму»: на сервере, а без него — на устройстве.
    private func findUsers(_ text: String) async -> [UserHit] {
        // Пользователи ищутся только по никнейму с «@».
        guard text.hasPrefix("@"), text.count > 1 else { return [] }
        if let directory = dependencies.directory {
            let found = (try? await directory.search(text)) ?? []
            return found.filter { !dependencies.moderation.isBlocked($0.id) }
        }
        let q = String(text.drop { $0 == "@" })
        let all = (try? modelContext.fetch(FetchDescriptor<UserAccount>())) ?? []
        return all.filter {
            $0.username != EditorialSeeder.username && $0.id != session.currentUser?.id
                && $0.username.localizedCaseInsensitiveContains(q)
        }.map { UserHit(id: $0.id, username: $0.username, name: $0.shownName, avatarData: $0.avatarData) }
    }

    /// Свои, редакционные и открытые чужие подборки; авторы подходящих сначала подгружаются с сервера.
    private func findCollections(_ text: String) async -> [MovieCollection] {
        if let directory = dependencies.directory {
            let owners = (try? await directory.collectionOwners(matching: text)) ?? []
            for id in owners.prefix(15) { _ = try? await directory.sync(userID: id) }
        }
        var all = dependencies.collections.publicCollections(excluding: nil)
        if let me = session.currentUser { all += dependencies.collections.collections(ownedBy: me) }
        var seen = Set<UUID>()
        return all.filter {
            !$0.isSystem && !dependencies.moderation.isBlocked($0.owner?.id) && seen.insert($0.id).inserted
        }
            .compactMap { c -> (rank: Int, collection: MovieCollection)? in
                CollectionSearch.rank(
                    query: text, title: c.title,
                    genres: c.items.flatMap { $0.genres.split(separator: "|").map(String.init) },
                    filmTitles: c.items.map(\.title), details: c.details
                ).map { ($0, c) }
            }
            .sorted { ($0.rank, $0.collection.title) < ($1.rank, $1.collection.title) }
            .map(\.collection)
    }

    @ViewBuilder
    private var collectionResults: some View {
        if !collectionsLoaded {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if collections.isEmpty {
            ContentUnavailableView(
                "Nothing found", systemImage: "rectangle.stack",
                description: Text("Try a title, a genre, a film or a word from the description."))
        } else {
            ScrollView { SocialCollectionCards(collections: collections).padding(16) }
                .scrollDismissesKeyboard(.immediately)
        }
    }

    private func userRow(_ hit: UserHit) -> some View {
        openRow(.user(id: hit.id, username: hit.username, name: hit.name, avatar: hit.avatarURL), link: UserRoute(id: hit.id)) {
            SearchPersonRow(name: hit.name, detail: "@\(hit.username)") {
                AvatarView(name: hit.name, imageData: hit.avatarData, url: hit.avatarURL, size: 52)
            }
        }
    }

    @ViewBuilder
    private func openRow(_ item: RecentSearch, link: some Hashable, @ViewBuilder label: () -> some View) -> some View {
        if let onOpen {
            Button { onOpen(item) } label: { label() }.buttonStyle(.plain)
        } else {
            NavigationLink(value: link) { label() }
        }
    }

    @ViewBuilder
    private var peopleResults: some View {
        switch peopleState {
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ErrorStateView(message: message) { retry += 1 }
        case .loaded:
            if people.isEmpty && users.isEmpty {
                ContentUnavailableView(
                    "Nobody found", systemImage: "person.slash",
                    description: Text("Try changing your query or check the spelling."))
            } else {
                List {
                    if !users.isEmpty {
                        Section("Users") { ForEach(users) { userRow($0) } }
                    }
                    if !people.isEmpty {
                        Section("Actors and crew") {
                            ForEach(people) { person in
                                openRow(.person(person.ref), link: person.ref) {
                                    SearchPersonRow(name: person.name, detail: person.knownForDepartment) {
                                        PersonAvatar(path: person.profilePath, name: person.name, size: 52)
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }
}
