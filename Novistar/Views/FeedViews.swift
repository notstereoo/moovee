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
    @State private var kind: MediaKind = .movies
    @State private var path = NavigationPath()
    @State private var showFilters = false
    @State private var filter = DiscoverFilter()
    @State private var movieToSave: Movie?
    @State private var query = ""
    @State private var isSearching = false
    @State private var scope: SearchScope = .movies

    private var isSeries: Bool { kind == .series }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                // Не ленивый стек: ряды и их положение остаются на месте, пока открыто приложение.
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(FeedSection.sections(series: isSeries)) { section in
                        switch section {
                        case .row(_, let title, let source):
                            FeedRow(title: title, source: source, onSave: { movieToSave = $0 })
                        case .collections(let ids):
                            FeedCollections(keys: ids, series: isSeries)
                        }
                    }
                    TMDBAttribution()
                }
                .padding(.top, 18)
                .padding(.bottom, 24)
            }
            .accessibilityHidden(isSearching)
            .overlay {
                // Поиск поверх ленты: лента под ним остаётся на месте.
                if isSearching { SearchContent(query: query, scope: scope, path: $path) }
            }
            .navigationBarTitleDisplayMode(.inline)
            .softTopEdge()
            .searchable(
                text: $query, isPresented: $isSearching, placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: scope.prompt
            )
            .searchScopes($scope) {
                Text("Movies").tag(SearchScope.movies)
                Text("Series").tag(SearchScope.series)
                Text("People").tag(SearchScope.people)
                Text("Collections").tag(SearchScope.collections)
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Picker("Type", selection: $kind) {
                        Text("Movies").tag(MediaKind.movies)
                        Text("Series").tag(MediaKind.series)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        filter.series = isSeries
                        showFilters = true
                    } label: {
                        Image(systemName: filter.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filters")
                }
            }
            .sheet(isPresented: $showFilters) {
                FilterSheet(filter: $filter, series: isSeries) { applied in
                    path.append(ListRoute(title: String(localized: "Results"), source: .discover(applied)))
                }
            }
            .sheet(item: $movieToSave) { SaveToCollectionSheet(movie: $0) }
            .onChange(of: kind) { _, newValue in
                filter = DiscoverFilter(series: newValue == .series)
            }
            .appDestinations()
        }
    }
}

/// Ряд: заголовок со стрелкой (открывает полный список) и горизонтальная лента небольших постеров.
private struct FeedRow: View {
    let title: String
    let source: ListSource
    var onSave: (Movie) -> Void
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
                    ForEach(model.movies.prefix(14)) { movie in poster(movie) }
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
                SaveMovieButton(movie: movie, size: 28, glass: false) { onSave(movie) }.padding(5)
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
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var errorMessage: String?

    var body: some View {
        _ = dependencies.social.revision
        let me = session.currentUser
        return VStack(spacing: 18) {
            ForEach(Array(collections.enumerated()), id: \.element.id) { index, c in
                let others = me != nil && c.owner?.id != me?.id
                CollectionShowcaseCard(
                    collection: c, saves: dependencies.social.saveCount(of: c), showsSave: others,
                    isSaved: me.map { dependencies.social.isSaved(c, by: $0) } ?? false, mirrored: index % 2 == 1,
                    onToggleSave: {
                        guard let me else { return }
                        do {
                            try dependencies.social.setSaved(!dependencies.social.isSaved(c, by: me), c, as: me)
                        } catch { errorMessage = userMessage(for: error) }
                    })
            }
        }
        .errorAlert($errorMessage)
    }
}

/// Блок «Collections ›» в ленте: заголовок открывает все подборки редакции, ниже несколько карточек.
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
                    NavigationLink(value: CuratedRoute(series: series)) {
                        HStack(spacing: 5) {
                            Text("Collections").font(.title3.bold())
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("Shows all")

                    SocialCollectionCards(collections: shown)
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

/// Все редакционные подборки (фильмы или сериалы).
struct CuratedListView: View {
    let series: Bool
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        _ = dependencies.collections.revision
        return ScrollView {
            SocialCollectionCards(collections: dependencies.collections.editorialCollections(series: series))
                .padding(16)
        }
        .navigationTitle(series ? "Series collections" : "Collections")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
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

// MARK: - Фильтры

struct FilterSheet: View {
    @Binding var filter: DiscoverFilter
    let series: Bool
    var onApply: (DiscoverFilter) -> Void
    @Environment(\.dismiss) private var dismiss

    private let runtimeOptions: [(title: LocalizedStringKey, min: Int?, max: Int?)] = [
        ("Any", nil, nil), ("Under 90 min", nil, 90), ("90–120 min", 90, 120), ("Over 2 hours", 120, nil),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Sort by") {
                    Picker("Sort by", selection: $filter.sort) {
                        ForEach(DiscoverSort.allCases.filter { !series || $0 != .boxOffice }) {
                            Text($0.title).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    FlowLayout(spacing: 8) {
                        ForEach(DiscoverOptions.genres(series: series)) { genre in
                            let on = filter.genres.contains(genre.id)
                            Button {
                                if on { filter.genres.removeAll { $0 == genre.id } } else { filter.genres.append(genre.id) }
                            } label: {
                                Text(genre.name)
                                    .font(.footnote.weight(.medium))
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .foregroundStyle(on ? Color(.systemBackground) : .primary)
                                    .background(on ? Color.primary : .clear, in: Capsule())
                                    .overlay(Capsule().stroke(Color.primary.opacity(on ? 0 : 0.3)))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Genres")
                } footer: {
                    Text("Pick several to narrow the results down.")
                }

                Section("Year") {
                    Picker("From", selection: $filter.yearFrom) {
                        Text("Any").tag(Int?.none)
                        ForEach(DiscoverOptions.years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                    }
                    Picker("To", selection: $filter.yearTo) {
                        Text("Any").tag(Int?.none)
                        ForEach(DiscoverOptions.years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Minimum rating")
                            Spacer()
                            Text(filter.minRating > 0 ? "★ \(String(format: "%.1f", filter.minRating))+" : String(localized: "Any"))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $filter.minRating, in: 0...9, step: 0.5)
                    }
                }

                Section("Length") {
                    Picker("Length", selection: runtimeBinding) {
                        ForEach(runtimeOptions.indices, id: \.self) { Text(runtimeOptions[$0].title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Original language") {
                    Picker("Language", selection: $filter.language) {
                        Text("Any").tag(String?.none)
                        ForEach(DiscoverOptions.languages, id: \.code) { Text($0.name).tag(String?.some($0.code)) }
                    }
                }

                Section {
                    Button("Reset filters", role: .destructive) { filter = DiscoverFilter(series: series) }
                        .disabled(filter.activeCount == 0)
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Show") {
                        filter.series = series
                        let applied = filter
                        dismiss()
                        onApply(applied)
                    }
                }
            }
        }
    }

    private var runtimeBinding: Binding<Int> {
        Binding(
            get: { runtimeOptions.firstIndex { $0.min == filter.minRuntime && $0.max == filter.maxRuntime } ?? 0 },
            set: {
                filter.minRuntime = runtimeOptions[$0].min
                filter.maxRuntime = runtimeOptions[$0].max
            })
    }
}
