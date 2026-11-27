import SwiftUI

// MARK: - «Pinterest»-сетка

struct CardAction: Identifiable {
    let id = UUID()
    let title: String
    let systemImage: String
    var isDestructive = false
    let handler: () -> Void
}

struct MovieMasonry: View {
    let movies: [Movie]
    var onSave: ((Movie) -> Void)?
    var onAppearCard: ((Movie) -> Void)?
    var actions: (Movie) -> [CardAction] = { _ in [] }

    /// Детерминированные разные пропорции карточек создают «рваный» ритм сетки.
    static func ratio(for movie: Movie) -> CGFloat { [1.5, 1.35, 1.65][abs(movie.id) % 3] }

    private var columns: [[Movie]] {
        var cols: [[Movie]] = [[], []]
        var heights: [CGFloat] = [0, 0]
        for m in movies {
            let i = heights[0] <= heights[1] ? 0 : 1
            cols[i].append(m)
            heights[i] += Self.ratio(for: m) + 0.3
        }
        return cols
    }

    var body: some View {
        let cols = columns
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<2, id: \.self) { i in
                LazyVStack(spacing: 14) {
                    ForEach(cols[i]) { card($0) }
                }
            }
        }
        .padding(.horizontal, 12)
    }

    @ViewBuilder
    private func card(_ movie: Movie) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topTrailing) {
                NavigationLink(value: movie) {
                    PosterImage(path: movie.posterPath, title: movie.title, size: .w342, ratio: Self.ratio(for: movie))
                }
                .buttonStyle(.plain)

                if let onSave {
                    SaveMovieButton(movie: movie) { onSave(movie) }.padding(8)
                }
            }
            NavigationLink(value: movie) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(movie.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    if let meta = meta(movie) { Text(meta).font(.caption).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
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

    private func meta(_ m: Movie) -> String? {
        var parts: [String] = []
        if let y = m.year { parts.append(y) }
        if let r = m.voteAverage, r > 0 { parts.append("★ " + String(format: "%.1f", r)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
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
    @State private var movieToSave: Movie?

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
                MovieMasonry(
                    movies: model.movies,
                    onSave: { movieToSave = $0 },
                    onAppearCard: { m in Task { await model.loadMoreIfNeeded(current: m) } })
                footer
            }
        }
        .refreshable { await model.refresh() }
        .sheet(item: $movieToSave) { SaveToCollectionSheet(movie: $0) }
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

// MARK: - Лента

enum MediaKind: String, CaseIterable, Identifiable {
    case movies, series
    var id: String { rawValue }
}

struct FeedView: View {
    @State private var kind: MediaKind = .movies

    var body: some View {
        ViewModelHost(make: { $0.makeFeedModel(series: kind == .series) }) { model in
            NavigationStack {
                MovieListContent(
                    model: model,
                    emptyTitle: kind == .series ? "No series" : "The feed is empty",
                    emptyMessage: "The catalog returned nothing. Pull down to refresh."
                )
                .navigationTitle("Feed")
                .softTopEdge()
                .safeAreaInset(edge: .top, spacing: 0) {
                    Picker("Type", selection: $kind) {
                        Text("Movies").tag(MediaKind.movies)
                        Text("Series").tag(MediaKind.series)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }
                .appDestinations()
                .task { if model.phase == .loading { await model.loadFirst() } }
            }
        }
        .id(kind)
    }
}

// MARK: - Поиск

struct SearchView: View {
    enum Scope: String, CaseIterable, Identifiable {
        case movies, series, people
        var id: String { rawValue }
    }

    @Environment(AppDependencies.self) private var dependencies
    @State private var query = ""
    @State private var scope: Scope = .movies
    @State private var model: MovieListModel?
    @State private var people: [PersonSummary] = []
    @State private var peopleState: PeopleState = .idle
    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var prompt: LocalizedStringKey {
        switch scope {
        case .movies: "Movie title"
        case .series: "Series title"
        case .people: "Actor or crew member"
        }
    }

    private enum PeopleState: Equatable { case idle, loading, loaded, failed(String) }

    var body: some View {
        NavigationStack {
            Group {
                if trimmed.isEmpty {
                    ContentUnavailableView(
                        "Search movies, series and people", systemImage: "magnifyingglass",
                        description: Text("Find a movie, a series, an actor or a director in the TMDB catalog."))
                } else if scope != .people, let model {
                    MovieListContent(
                        model: model, emptyTitle: "Nothing found",
                        emptyMessage: "Try changing your query or check the spelling.")
                } else if scope == .people {
                    peopleResults
                }
            }
            .navigationTitle("Search")
            .softTopEdge()
            .searchable(text: $query, prompt: prompt)
            .searchScopes($scope) {
                Text("Movies").tag(Scope.movies)
                Text("Series").tag(Scope.series)
                Text("People").tag(Scope.people)
            }
            .appDestinations()
            .task(id: "\(trimmed)|\(scope.rawValue)") {
                let q = trimmed
                guard !q.isEmpty else { model = nil; people = []; peopleState = .idle; return }
                try? await Task.sleep(for: .milliseconds(400))  // debounce
                guard !Task.isCancelled else { return }
                switch scope {
                case .movies, .series:
                    let m = dependencies.makeSearchModel(query: q, series: scope == .series)
                    model = m
                    await m.loadFirst()
                case .people:
                    peopleState = .loading
                    do {
                        let page = try await dependencies.catalog.searchPeople(query: q, page: 1)
                        guard !Task.isCancelled else { return }
                        people = page.results
                        peopleState = .loaded
                    } catch is CancellationError {
                        return
                    } catch {
                        peopleState = .failed(userMessage(for: error))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var peopleResults: some View {
        switch peopleState {
        case .idle, .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ErrorStateView(message: message) { query += "" }
        case .loaded:
            if people.isEmpty {
                ContentUnavailableView(
                    "Nobody found", systemImage: "person.slash",
                    description: Text("Try changing your query or check the spelling."))
            } else {
                List(people) { person in
                    NavigationLink(value: person.ref) {
                        HStack(spacing: 12) {
                            PersonAvatar(path: person.profilePath, name: person.name, size: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(person.name).font(.body.weight(.medium))
                                if let dept = person.knownForDepartment, !dept.isEmpty {
                                    Text(dept).font(.caption).foregroundStyle(.secondary)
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
