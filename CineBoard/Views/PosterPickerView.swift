import SwiftUI

/// Предпросмотр шапки профиля: выбранный кадр с затуханием, аватар, имя и @никнейм — так профиль увидят другие.
struct ProfilePreviewCard: View {
    let imagePath: String?
    let name: String
    let username: String
    let avatarData: Data?
    var height: CGFloat = 170
    private let avatarSize: CGFloat = 64

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProfileBanner(imagePath: imagePath, seed: username, height: height)
            HStack(alignment: .center, spacing: 12) {
                AvatarView(name: name, imageData: avatarData, size: avatarSize)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 3))
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.headline).lineLimit(1)
                    Text("@\(username)").font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, -avatarSize * 0.2)
            .padding(.bottom, 12)
        }
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.primary.opacity(0.12)))
        .accessibilityHidden(true)
    }
}

/// Выбор фильма для постера профиля: свои фильмы (любимые и подборки) или поиск любого фильма и сериала.
/// После выбора открывается предпросмотр профиля и кнопка «Use this poster».
struct PosterPickerView: View {
    let name: String
    let username: String
    let avatarData: Data?
    var onChoose: (BannerChoice) -> Void
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var scope: SearchView.Scope = .movies
    @State private var results: MovieListModel?
    @State private var resolving: Movie?
    @State private var preview: BannerChoice?
    @State private var errorMessage: String?

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Group {
                if trimmed.isEmpty {
                    library
                } else if let results {
                    searchResults(results)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .overlay { if resolving != nil { ProgressView().controlSize(.large) } }
            .navigationTitle("Profile poster")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search any movie or series")
            .searchScopes($scope) {
                Text("Movies").tag(SearchView.Scope.movies)
                Text("Series").tag(SearchView.Scope.series)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .navigationDestination(item: $preview) { choice in
                PosterPreviewView(choice: choice, name: name, username: username, avatarData: avatarData) {
                    onChoose(choice)
                    dismiss()
                }
            }
            .task(id: "\(trimmed)|\(scope.rawValue)") {
                guard !trimmed.isEmpty else { results = nil; return }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                let model = dependencies.makeSearchModel(query: trimmed, series: scope == .series)
                results = model
                await model.loadFirst()
            }
            .errorAlert($errorMessage)
        }
    }

    // MARK: Мои фильмы

    private struct Shelf: Identifiable {
        let id: String
        let title: String
        let movies: [Movie]
    }

    private var shelves: [Shelf] {
        guard let me = session.currentUser else { return [] }
        var list: [Shelf] = []
        let favorites = dependencies.favorites.favorites(of: me).map(Movie.init(favorite:))
        if !favorites.isEmpty { list.append(Shelf(id: "favorites", title: String(localized: "Favorite movies"), movies: favorites)) }
        let later = dependencies.collections.watchLater(of: me)
        if !later.items.isEmpty {
            list.append(Shelf(id: "later", title: String(localized: "Watch later"), movies: later.sortedItems.map(Movie.init(item:))))
        }
        for c in dependencies.collections.collections(ownedBy: me) where !c.items.isEmpty {
            list.append(Shelf(id: c.id.uuidString, title: c.title, movies: c.sortedItems.map(Movie.init(item:))))
        }
        return list
    }

    @ViewBuilder
    private var library: some View {
        let shelves = shelves
        if shelves.isEmpty {
            ContentUnavailableView(
                "No movies yet", systemImage: "film.stack",
                description: Text("Save movies to your collections or favorites, or search for any movie above."))
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(shelves) { shelf in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(shelf.title).font(.headline).padding(.horizontal, 16)
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 12) {
                                    ForEach(shelf.movies) { movie in
                                        Button { choose(movie) } label: {
                                            VStack(alignment: .leading, spacing: 4) {
                                                PosterImage(path: movie.posterPath, title: movie.title, size: .w342)
                                                    .frame(width: 100)
                                                Text(movie.title).font(.caption2.weight(.semibold)).lineLimit(2)
                                                    .frame(width: 100, alignment: .leading)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .padding(.vertical, 16)
            }
        }
    }

    // MARK: Поиск

    @ViewBuilder
    private func searchResults(_ model: MovieListModel) -> some View {
        switch model.phase {
        case .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ErrorStateView(message: message) { Task { await model.loadFirst() } }
        case .empty:
            ContentUnavailableView("Nothing found", systemImage: "magnifyingglass", description: Text("Try changing your query."))
        case .loaded:
            List(model.movies) { movie in
                Button { choose(movie) } label: {
                    HStack(spacing: 12) {
                        PosterImage(path: movie.posterPath, title: movie.title, size: .w185).frame(width: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(movie.title).font(.body.weight(.medium)).foregroundStyle(.primary)
                            if let y = movie.year { Text(y).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                .onAppear { Task { await model.loadMoreIfNeeded(current: movie) } }
            }
            .listStyle(.plain)
        }
    }

    /// Для кадра нужны подробности (широкая картинка есть только в них), поэтому сначала запрашиваем их.
    private func choose(_ movie: Movie) {
        guard resolving == nil else { return }
        resolving = movie
        Task {
            defer { resolving = nil }
            let detailed = (try? await dependencies.catalog.details(id: movie.id)) ?? movie
            let backdrop = detailed.backdropPath ?? movie.backdropPath
            let poster = detailed.posterPath ?? movie.posterPath
            guard backdrop != nil || poster != nil else {
                errorMessage = String(localized: "This title has no picture to use.")
                return
            }
            preview = BannerChoice(movieID: movie.id, title: detailed.title, backdropPath: backdrop, posterPath: poster)
        }
    }
}

/// Как будет выглядеть профиль с этим постером, и кнопка «Use this poster».
private struct PosterPreviewView: View {
    let choice: BannerChoice
    let name: String
    let username: String
    let avatarData: Data?
    var onUse: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            ProfilePreviewCard(
                imagePath: choice.imagePath, name: name, username: username, avatarData: avatarData, height: 230)
                .padding(.horizontal, 16)
            VStack(spacing: 4) {
                Text(choice.title).font(.headline)
                Text("This is how your profile will look.").font(.footnote).foregroundStyle(.secondary)
            }
            Button(action: onUse) {
                Text("Use this poster").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 16)
            Spacer()
        }
        .padding(.top, 16)
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
    }
}
