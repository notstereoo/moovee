import SwiftUI

// MARK: - Маршруты

struct SeasonRoute: Hashable {
    let showID: Int  // id сериала в приложении (отрицательный)
    let showTitle: String
    let season: SeasonSummary
}

// MARK: - Возраст, деньги, темы

enum MoneyFormat {
    /// «$63M», «$1.2B», «$450K» — без форматтеров, которых нет в iOS 17.
    static func short(_ value: Int) -> String {
        let v = Double(value)
        func trim(_ x: Double) -> String { x >= 100 ? String(format: "%.0f", x) : String(format: "%.1f", x).replacingOccurrences(of: ".0", with: "") }
        if v >= 1_000_000_000 { return "$" + trim(v / 1_000_000_000) + "B" }
        if v >= 1_000_000 { return "$" + trim(v / 1_000_000) + "M" }
        if v >= 1_000 { return "$" + trim(v / 1_000) + "K" }
        return "$\(value)"
    }
}

/// Ключевые слова (темы) фильма в прозрачных рамках.
struct KeywordChips: View {
    let keywords: [String]

    var body: some View {
        if !keywords.isEmpty {
            FlowLayout(spacing: 6) {
                ForEach(keywords.prefix(10), id: \.self) { word in
                    Text(word)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .overlay(Capsule().stroke(Color.primary.opacity(0.22), lineWidth: 1))
                }
            }
        }
    }
}

// MARK: - Где смотреть

struct ProvidersSection: View {
    let providers: WatchProviders

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where to watch").font(.headline).accessibilityAddTraits(.isHeader)
            group("Stream", providers.stream)
            group("Rent", providers.rent)
            group("Buy", providers.buy)
            HStack(spacing: 6) {
                Text("Streaming data by JustWatch").font(.caption2).foregroundStyle(.tertiary)
                if let link = providers.link, let url = URL(string: link) {
                    Spacer()
                    Link("All options", destination: url).font(.caption.weight(.semibold))
                }
            }
        }
    }

    @ViewBuilder
    private func group(_ title: LocalizedStringKey, _ list: [WatchProvider]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(list) { provider in
                            RemoteImage(url: TMDBImage.url(provider.logoPath, .w185)) {
                                Color(.secondarySystemBackground)
                            }
                            .frame(width: 46, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.primary.opacity(0.12)))
                            .accessibilityLabel(provider.name)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Сезоны и эпизоды

struct SeasonsSection: View {
    let showID: Int
    let showTitle: String
    let seasons: [SeasonSummary]

    var body: some View {
        if !seasons.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Seasons").font(.headline).accessibilityAddTraits(.isHeader)
                VStack(spacing: 10) {
                    ForEach(seasons) { season in
                        NavigationLink(value: SeasonRoute(showID: showID, showTitle: showTitle, season: season)) {
                            HStack(spacing: 12) {
                                PosterImage(path: season.posterPath, title: season.name, size: .w185).frame(width: 52)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(season.name).font(.subheadline.weight(.semibold))
                                    Text(
                                        [season.year, "\(season.episodeCount) episodes"].compactMap { $0 }.joined(separator: " · ")
                                    )
                                    .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                                if let r = season.voteAverage, r > 0 {
                                    Label(String(format: "%.1f", r), systemImage: "star.fill")
                                        .font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                                }
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .padding(10)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct SeasonDetailView: View {
    let route: SeasonRoute
    @Environment(AppDependencies.self) private var dependencies
    @State private var detail: SeasonDetail?
    @State private var failed: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if let overview = route.season.overview, !overview.isEmpty {
                    Text(overview).font(.subheadline).foregroundStyle(.secondary)
                }
                if let detail {
                    ForEach(detail.episodes) { episode in episodeRow(episode) }
                } else if let failed {
                    ErrorStateView(message: failed) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                }
            }
            .padding(16)
        }
        .navigationTitle("\(route.showTitle) · \(route.season.name)")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        guard detail == nil else { return }
        failed = nil
        do { detail = try await dependencies.catalog.season(tvID: route.showID, number: route.season.number) } catch is CancellationError {} catch {
            failed = userMessage(for: error)
        }
    }

    private func episodeRow(_ e: Episode) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Color(.secondarySystemBackground)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    RemoteImage(url: TMDBImage.url(e.stillPath, .w342)) {
                        Image(systemName: "play.rectangle").foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 136)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("\(e.episodeNumber). \(e.name)").font(.subheadline.weight(.semibold))
                HStack(spacing: 8) {
                    if let r = e.voteAverage, r > 0 {
                        Label(String(format: "%.1f", r), systemImage: "star.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                    }
                    Text([e.airDate, e.runtime.map { "\($0) min" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let o = e.overview, !o.isEmpty {
                    Text(o).font(.caption).foregroundStyle(.secondary).lineLimit(4)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Галерея

/// Кадры из фильма (без вертикальных постеров). Нажатие открывает кадр на весь экран, где его можно поставить в профиль.
struct GallerySection: View {
    let backdrops: [GalleryImage]
    let movie: Movie
    @State private var viewer: GalleryViewerRequest?

    var body: some View {
        if !backdrops.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Stills").font(.headline).accessibilityAddTraits(.isHeader)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(Array(backdrops.prefix(20).enumerated()), id: \.element.id) { index, image in
                            Button { viewer = GalleryViewerRequest(images: Array(backdrops.prefix(20)), start: index, movie: movie) } label: {
                                RemoteImage(url: TMDBImage.url(image.path, .w500)) { Color(.secondarySystemBackground) }
                                    .frame(width: 200, height: 112)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Open still \(index + 1)")
                        }
                    }
                }
                .scrollClipDisabled()
            }
            .fullScreenCover(item: $viewer) { GalleryViewer(request: $0) }
        }
    }
}

struct GalleryViewerRequest: Identifiable {
    let id = UUID()
    let images: [GalleryImage]
    let start: Int
    let movie: Movie
}

/// Просмотр кадров на весь экран: листается вбок, закрывается крестиком; кнопка ставит кадр в профиль.
struct GalleryViewer: View {
    let request: GalleryViewerRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session
    @State private var index: Int
    @State private var previewChoice: BannerChoice?

    init(request: GalleryViewerRequest) {
        self.request = request
        _index = State(initialValue: request.start)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(request.images.enumerated()), id: \.element.id) { i, image in
                    RemoteImage(url: TMDBImage.url(image.path, .w1280), fill: false) { ProgressView() }
                        .padding(.vertical, 100)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).foregroundStyle(.white).frame(width: 44, height: 44).glassCircle()
            }
            .buttonStyle(.plain)
            .padding(16)
            .accessibilityLabel("Close")
            Text("\(index + 1) / \(request.images.count)")
                .font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .center).padding(.top, 28)
            if session.currentUser != nil {
                VStack {
                    Spacer()
                    Button {
                        let m = request.movie
                        previewChoice = BannerChoice(
                            movieID: m.id, title: m.title, backdropPath: request.images[index].path, posterPath: m.posterPath)
                    } label: {
                        Label("Set as profile poster", systemImage: "person.crop.rectangle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 30)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $previewChoice) { choice in
            ProfilePosterSetSheet(choice: choice) { previewChoice = nil }
        }
    }
}

extension BannerChoice: Identifiable { var id: String { "\(movieID)-\(backdropPath ?? "")" } }

// MARK: - Ряд фильмов (франшиза, похожие, рекомендации)

struct TitleStrip: View {
    let title: String
    let movies: [Movie]
    var highlightID: Int?

    var body: some View {
        if !movies.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                NavigationLink(value: MovieGridRoute(title: title, movies: movies)) {
                    HStack(spacing: 5) {
                        Text(title).font(.headline)
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("Shows all")
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(movies.prefix(20)) { movie in
                            NavigationLink(value: movie) {
                                VStack(alignment: .leading, spacing: 4) {
                                    PosterImage(path: movie.posterPath, title: movie.title, size: .w342)
                                        .overlay {
                                            if movie.id == highlightID {
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .stroke(Color.accentColor, lineWidth: 3)
                                            }
                                        }
                                    Text(movie.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                                    if let y = movie.year { Text(y).font(.caption2).foregroundStyle(.secondary) }
                                }
                                .frame(width: 104, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }
}

// MARK: - Полный список постеров

struct MovieGridRoute: Hashable {
    let title: String
    let movies: [Movie]
}

struct MovieGridView: View {
    let route: MovieGridRoute
    @State private var movieToSave: Movie?

    var body: some View {
        ScrollView {
            MovieGrid(movies: route.movies, onSave: { movieToSave = $0 })
            TMDBAttribution()
        }
        .navigationTitle(route.title)
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .sheet(item: $movieToSave) { SaveToCollectionSheet(movie: $0) }
    }
}

// MARK: - Подборки с этим фильмом

@MainActor
enum TitleCollections {
    /// Первой идёт редакционная подборка (если есть), затем открытые подборки пользователей по числу сохранений.
    static func find(movieID: Int, repo: any CollectionRepository, social: any SocialRepository, viewer: UserAccount?)
        -> (editorial: [MovieCollection], users: [MovieCollection])
    {
        let all = repo.publicCollections(excluding: viewer).filter { c in
            !c.isSystem && c.items.contains { $0.movieID == movieID }
        }
        let editorial = all.filter { !$0.editorialKey.isEmpty }
        let users = all.filter { $0.editorialKey.isEmpty }
            .sorted { social.saveCount(of: $0) > social.saveCount(of: $1) }
        return (editorial, users)
    }

    /// До трёх: одна редакционная и две пользовательские; если чего-то не хватает, добираем из другой группы.
    static func preview(_ found: (editorial: [MovieCollection], users: [MovieCollection])) -> [MovieCollection] {
        var out = Array(found.editorial.prefix(1)) + Array(found.users.prefix(2))
        if out.count < 3 {
            let rest = found.editorial.dropFirst(1) + found.users.dropFirst(2)
            out += rest.prefix(3 - out.count)
        }
        return out
    }
}

struct TitleCollectionsRoute: Hashable { let movie: Movie }

struct TitleCollectionsSection: View {
    let movie: Movie
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    var body: some View {
        _ = dependencies.collections.revision
        _ = dependencies.social.revision
        let found = TitleCollections.find(
            movieID: movie.id, repo: dependencies.collections, social: dependencies.social, viewer: session.currentUser)
        let shown = TitleCollections.preview(found)
        return Group {
            if !shown.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    NavigationLink(value: TitleCollectionsRoute(movie: movie)) {
                        HStack(spacing: 5) {
                            Text("Collections with this title").font(.headline)
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("Shows all")
                    SocialCollectionCards(collections: shown)
                }
            }
        }
    }
}

struct TitleCollectionsView: View {
    let movie: Movie
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    var body: some View {
        _ = dependencies.collections.revision
        let found = TitleCollections.find(
            movieID: movie.id, repo: dependencies.collections, social: dependencies.social, viewer: session.currentUser)
        return ScrollView {
            SocialCollectionCards(collections: found.editorial + found.users).padding(16)
        }
        .navigationTitle(movie.title)
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
    }
}
