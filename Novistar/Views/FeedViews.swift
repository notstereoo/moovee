import SwiftUI

// MARK: - Маршруты

/// Полный список из источника (по заголовку ряда, подборки или результатам фильтров).
struct ListRoute: Hashable {
    let title: String
    let source: ListSource
}

/// Экран со всеми готовыми подборками.
struct CuratedRoute: Hashable {
    let series: Bool
}

// MARK: - Лента

struct FeedView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var path = NavigationPath()
    @State private var kind: MediaKind = .movies
    @State private var heroOnScreen = true
    @State private var stretch: CGFloat = 0

    private var series: Bool { kind == .series }
    private var trending: ListSource { .trending(series: series) }

    /// Фильтр главной: только выбор, что показывать.
    private var filterMenu: some View {
        Menu {
            Picker("Type", selection: $kind) {
                Text("Movies").tag(MediaKind.movies)
                Text("Series").tag(MediaKind.series)
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.title2)
                .foregroundStyle(Color.primary)
                .frame(width: 44, height: 44)
                .glassCircle()
        }
        .accessibilityLabel("Filters")
    }

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { screen in
                let topInset = screen.safeAreaInsets.top
                // Квадрат во всю ширину, но не выше половины с небольшим экрана (iPad, поворот).
                let heroHeight = min(screen.size.width, (screen.size.height + topInset) * 0.55)
                let feed = dependencies.feedModel(for: trending)
                let hero = series ? dependencies.seriesHeroModel : dependencies.heroModel
                // Нет сети или чистых кадров: вместо большого блока обычный ряд.
                let showsRow = hero.slides.isEmpty && (hero.isFinished || feed.phase != .loading && feed.phase != .loaded)

                ScrollView {
                    // Не ленивый стек: ряды и их положение остаются на месте, пока открыто приложение.
                    // Отступ сверху задаёт каждый блок сам: пустой персональный блок не оставляет дыру.
                    VStack(alignment: .leading, spacing: 0) {
                        if showsRow {
                            FeedRow(title: String(localized: "Trending now"), source: trending)
                                .padding(.top, topInset + 56)
                        } else {
                            TrendingHero(
                                model: hero, height: heroHeight, stretch: stretch, isOnScreen: heroOnScreen && !SaveFlow.shared.isPresenting
                            )
                            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY > heroHeight / 2 } action: {
                                heroOnScreen = $0
                            }
                        }
                        ForEach(FeedSection.sections(series: series).filter { $0.id != (series ? "tv-trending" : "movie-trending") }) { section in
                            switch section {
                            case .row(_, let title, let source):
                                FeedRow(title: title, source: source).padding(.top, 28)
                            case .collections(let ids):
                                FeedCollections(keys: ids, series: series)
                            case .community:
                                FeedCommunity()
                            case .picks:
                                FeedRecommendations(kind: .picks, series: series)
                            case .collectionsForYou:
                                FeedCollectionsForYou()
                            case .actors:
                                FeedRecommendations(kind: .actors, series: series)
                            }
                        }
                        TMDBAttribution().padding(.top, 28)
                    }
                    .padding(.bottom, 24)
                    .onGeometryChange(for: CGFloat.self) { max(0, $0.frame(in: .scrollView).minY) } action: { stretch = $0 }
                }
                // Переключили фильмы на сериалы: лента начинается заново с самого верха.
                .id(kind)
                .ignoresSafeArea(edges: .top)
                // Кнопка и мягкий верх — как на остальных вкладках.
                .pinnedButton { filterMenu }
                .task(id: kind) { await feed.loadFirstIfNeeded() }
                .task(id: feed.movies.first?.id) {
                    let hidden = dependencies.preferences.hiddenIDs
                    hero.load(from: feed.movies.filter { !hidden.contains($0.id) })
                }
            }
            .background(Color(.systemBackground).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .appDestinations()
        }
    }
}

/// Все подборки сообщества.
struct CommunityRoute: Hashable {}

/// Ряд: заголовок со стрелкой (открывает полный список) и горизонтальная лента небольших постеров.
private struct FeedRow: View {
    let title: String
    let source: ListSource
    @Environment(AppDependencies.self) private var dependencies
    private var model: MovieListModel? { dependencies.feedModel(for: source) }

    private let posterWidth: CGFloat = 108

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink(value: ListRoute(title: title, source: source)) {
                HStack(spacing: 5) {
                    Text(title).font(.title3.bold())
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Shows all")

            content
        }
        .task(id: source) { await model?.loadFirstIfNeeded() }
    }

    @ViewBuilder
    private var content: some View {
        if let model, model.phase == .loaded {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    // Отклонённое («не интересно») не повторяется и в общих рядах.
                    let hidden = dependencies.preferences.hiddenIDs
                    ForEach(model.movies.filter { !hidden.contains($0.id) }.prefix(14)) { movie in poster(movie) }
                }
                .padding(.horizontal, 16)
            }
        } else if let model, case .failed = model.phase {
            Text("Could not load this row.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
        } else if let model, model.phase == .empty {
            Text("Nothing here yet.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.secondarySystemBackground))
                            .frame(width: posterWidth, height: posterWidth * 1.5)
                    }
                }
                .padding(.horizontal, 16)
            }
            .disabled(true)
        }
    }

    private func poster(_ movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .topTrailing) {
                NavigationLink(value: movie) {
                    PosterImage(path: movie.posterPath, title: movie.title, size: .w342)
                }
                .buttonStyle(.plain)
                SaveMovieButton(movie: movie, size: 28, glass: false).padding(5)
            }
            NavigationLink(value: movie) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(movie.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                    if let y = movie.year { Text(y).font(.caption2).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
        .frame(width: posterWidth)
    }
}

// MARK: - Готовые подборки

/// Карточки подборок с сохранением: общий вид для ленты, списка редакции и вкладки Collections.
struct SocialCollectionCards: View {
    let collections: [MovieCollection]
    /// Лайки по id подборки: если заданы, карточка показывает их вместо сохранений.
    var likes: [UUID: Int] = [:]
    var onReachEnd: () -> Void = {}
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var errorMessage: String?

    var body: some View {
        _ = dependencies.social.revision
        _ = dependencies.engagement.revision
        let me = session.currentUser
        let shown = collections.filter { !dependencies.moderation.isBlocked($0.owner?.id) }
        return LazyVStack(spacing: 18) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, c in
                let others = me.map { !c.canEdit($0.id) } ?? false
                CollectionShowcaseCard(
                    collection: c, saves: dependencies.social.saveCount(of: c), likes: likes[c.id].map { dependencies.engagement.knownLikes(c.id) ?? $0 }, showsSave: others,
                    isSaved: me.map { dependencies.social.isSaved(c, by: $0) } ?? false, mirrored: index % 2 == 1,
                    onToggleSave: {
                        guard let me else { return }
                        do {
                            try dependencies.social.setSaved(!dependencies.social.isSaved(c, by: me), c, as: me)
                        } catch { errorMessage = userMessage(for: error) }
                    })
                .onAppear { if index == shown.count - 1 { onReachEnd() } }
            }
        }
        .errorAlert($errorMessage)
    }
}

/// Заголовок блока подборок со стрелкой «показать все».
struct FeedBlockHeader<Route: Hashable>: View {
    let title: LocalizedStringKey
    let route: Route

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 5) {
                Text(title).font(.title3.bold())
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Shows all")
    }
}

/// Наши подборки в ленте: три главные, заголовок открывает все.
private struct FeedCollections: View {
    let keys: [String]
    let series: Bool
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        _ = dependencies.collections.revision
        let all = dependencies.collections.editorialCollections(series: series)
        let shown = keys.compactMap { key in all.first { $0.editorialKey == key } }
        return Group {
            if !shown.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    FeedBlockHeader(title: "Novistar Collections", route: CuratedRoute(series: series))
                    SocialCollectionCards(collections: shown)
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
            }
        }
    }
}

/// Три самые популярные подборки пользователей. Пока их нет, блока тоже нет.
private struct FeedCommunity: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let model = dependencies.communityModel
        let top = Array(model.collections.prefix(3))
        return VStack(alignment: .leading, spacing: 14) {
            if !top.isEmpty {
                FeedBlockHeader(title: "Trending Collections", route: CommunityRoute())
                SocialCollectionCards(collections: top, likes: model.likes)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, top.isEmpty ? 0 : 28)
        .task { await model.refreshIfStale() }
    }
}

/// Все наши подборки: сначала про фильмы, потом про сериалы.
struct CuratedListView: View {
    let series: Bool
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        _ = dependencies.collections.revision
        let all = dependencies.collections.editorialCollections(series: series)
            + dependencies.collections.editorialCollections(series: !series)
        return ScrollView {
            SocialCollectionCards(collections: all)
                .padding(16)
        }
        .navigationTitle("Novistar Collections")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
    }
}

/// Все подборки сообщества, от самых популярных; подгружаются порциями по мере прокрутки.
struct CommunityListView: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let model = dependencies.communityModel
        return ScrollView {
            SocialCollectionCards(collections: model.collections, likes: model.likes) {
                Task { await model.loadMore() }
            }
            .padding(16)
            if model.isLoading { ProgressView().padding() }
        }
        .navigationTitle("Trending Collections")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .task { await model.refreshIfStale() }
    }
}

// MARK: - Полный список

struct SourceListView: View {
    let route: ListRoute

    var body: some View {
        ViewModelHost(make: { $0.makeListModel(source: route.source) }) { model in
            MovieListContent(
                model: model, emptyTitle: "Nothing found",
                emptyMessage: "Try loosening the filters or come back later."
            )
            .navigationTitle(route.title)
            .navigationBarTitleDisplayMode(.inline)
            .softTopEdge()
            .task { if model.phase == .loading { await model.loadFirst() } }
        }
    }
}
