import SwiftUI

/// Полный список персонального ряда.
struct RecommendationRoute: Hashable {
    let kind: RecommendationKind
    let series: Bool
    let title: String
}

/// Все «подборки для вас».
struct ForYouCollectionsRoute: Hashable {}

/// Персональный ряд главной. Если показать нечего (например, нет любимых актёров), ряда нет.
struct FeedRecommendations: View {
    let kind: RecommendationKind
    let series: Bool
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    /// Постеры на экране: возврат в приложение — новый заход, а `onAppear` при этом не повторяется.
    @State private var onScreen: Set<Int> = []

    private let posterWidth: CGFloat = 108

    var body: some View {
        let center = dependencies.recommendations
        let feed = center.feed(kind, series: series)
        let title = title(feed.mode)
        return VStack(alignment: .leading, spacing: 12) {
            if !feed.titles.isEmpty {
                NavigationLink(value: RecommendationRoute(kind: kind, series: series, title: title)) {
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
                if kind == .picks && !feed.mode.isPersonal && dependencies.preferences.isAvailable {
                    Text("Popular right now. Save or rate titles to make this yours.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(feed.titles.prefix(RecommendationCenter.rowMinimum)) { item in
                            poster(item, feed: feed)
                                .onAppear {
                                    onScreen.insert(item.id)
                                    center.markSeen(item.id)
                                }
                                .onDisappear { onScreen.remove(item.id) }
                        }
                    }
                    .padding(.horizontal, 16)
                }
            } else if !feed.isLoaded && kind == .picks {
                ProgressView().frame(maxWidth: .infinity, minHeight: posterWidth * 1.5)
            }
        }
        .padding(.top, feed.titles.isEmpty && (feed.isLoaded || kind != .picks) ? 0 : 28)
        .task(id: "\(series)-\(center.revision)-\(session.currentUser?.id.uuidString ?? "")") {
            await center.load(kind, series: series)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await center.load(kind, series: series)
                for id in onScreen { center.markSeen(id) }
            }
        }
    }

    private func title(_ mode: TasteMode) -> String {
        switch kind {
        case .actors: String(localized: "Starring Actors You Love")
        case .picks: mode.isPersonal ? String(localized: "Picks for You") : String(localized: "Popular Picks")
        }
    }

    private func poster(_ item: RecommendedTitle, feed: RecommendationFeed) -> some View {
        let movie = item.movie
        return VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .topTrailing) {
                NavigationLink(value: movie) {
                    PosterImage(path: movie.posterPath, title: movie.title, size: .w342)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if dependencies.preferences.isAvailable {
                        Button("Not interested", systemImage: "eye.slash") {
                            dependencies.preferences.hide(movie)
                            withAnimation { feed.remove(movie.id) }
                        }
                    }
                }
                SaveMovieButton(movie: movie, size: 28, glass: false).padding(5)
            }
            NavigationLink(value: movie) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(movie.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                    if let caption = item.reason?.caption ?? movie.year {
                        Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
        }
        .frame(width: posterWidth)
    }
}

/// Весь персональный список с бесконечной прокруткой.
struct RecommendationListView: View {
    let route: RecommendationRoute

    var body: some View {
        ViewModelHost(make: { $0.makeRecommendationListModel(route.kind, series: route.series) }) { model in
            MovieListContent(
                model: model, emptyTitle: "Nothing found",
                emptyMessage: "Save or rate a few titles and come back."
            )
            .navigationTitle(route.title)
            .navigationBarTitleDisplayMode(.inline)
            .softTopEdge()
            .task { if model.phase == .loading { await model.loadFirst() } }
        }
    }
}

/// Три подборки людей, самые близкие по вкусу. Пока о вкусе ничего не известно, блока нет:
/// общую популярность за персональное не выдаём (она есть в «Trending Collections»).
struct FeedCollectionsForYou: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    var body: some View {
        let model = dependencies.forYouModel
        let top = Array(model.collections.prefix(3))
        return VStack(alignment: .leading, spacing: 14) {
            if !top.isEmpty {
                FeedBlockHeader(title: "Collections for You", route: ForYouCollectionsRoute())
                SocialCollectionCards(collections: top, likes: model.likes)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, top.isEmpty ? 0 : 28)
        .task(id: "\(dependencies.recommendations.revision)-\(session.currentUser?.id.uuidString ?? "")") {
            await model.refreshIfStale()
        }
    }
}

struct ForYouCollectionsView: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let model = dependencies.forYouModel
        return ScrollView {
            SocialCollectionCards(collections: model.collections, likes: model.likes) {
                Task { await model.loadMore() }
            }
            .padding(16)
            if model.isLoading { ProgressView().padding() }
        }
        .navigationTitle("Collections for You")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .task { await model.refreshIfStale() }
    }
}

/// Скрытое из рекомендаций: можно вернуть.
struct HiddenTitlesView: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let hidden = dependencies.preferences.hiddenTitles
        return List {
            ForEach(hidden, id: \.movieID) { item in
                HStack(spacing: 12) {
                    PosterImage(path: item.posterPath, title: item.title, size: .w185).frame(width: 40)
                    Text(item.title).lineLimit(2)
                    Spacer()
                    Button("Restore") {
                        dependencies.preferences.restore(item.movieID)
                        dependencies.recommendations.invalidate()
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .overlay {
            if hidden.isEmpty {
                ContentUnavailableView(
                    "Nothing hidden", systemImage: "eye",
                    description: Text("Titles you mark as not interested appear here."))
            }
        }
        .navigationTitle("Not interested")
        .navigationBarTitleDisplayMode(.inline)
    }
}
