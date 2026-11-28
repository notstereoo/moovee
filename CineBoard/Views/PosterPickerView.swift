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
            if imagePath != nil { ProfileBanner(imagePath: imagePath, seed: username, height: height) }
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
            .padding(.top, imagePath == nil ? 14 : -avatarSize * 0.2)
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
    @State private var preview: PosterCandidate?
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
            .navigationDestination(item: $preview) { candidate in
                PosterPreviewView(candidate: candidate, name: name, username: username, avatarData: avatarData) {
                    onChoose($0)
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
        if let later = dependencies.collections.existingWatchLater(of: me), !later.items.isEmpty {
            list.append(Shelf(id: "later", title: String(localized: "Watch later"), movies: later.sortedItems.map(Movie.init(item:))))
        }
        if let seen = dependencies.collections.existingWatched(of: me), !seen.items.isEmpty {
            list.append(Shelf(id: "watched", title: String(localized: "Watched"), movies: seen.sortedItems.map(Movie.init(item:))))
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
            async let detailedTask = try? await dependencies.catalog.details(id: movie.id)
            async let extrasTask = try? await dependencies.catalog.extras(
                id: movie.id, region: Locale.current.region?.identifier ?? "US")
            let detailed = await detailedTask ?? movie
            let extras = await extrasTask
            let backdrop = detailed.backdropPath ?? movie.backdropPath
            let poster = detailed.posterPath ?? movie.posterPath
            // Все доступные картинки фильма: главный кадр, остальные кадры, затем постеры.
            var options: [String] = []
            for path in [backdrop].compactMap({ $0 }) + (extras?.backdrops.map(\.path) ?? []) + [poster].compactMap({ $0 })
                + (extras?.posters.map(\.path) ?? []) where !options.contains(path) {
                options.append(path)
            }
            guard !options.isEmpty else {
                errorMessage = String(localized: "This title has no picture to use.")
                return
            }
            let choice = BannerChoice(movieID: movie.id, title: detailed.title, backdropPath: options[0], posterPath: poster)
            preview = PosterCandidate(choice: choice, images: options)
        }
    }
}

struct PosterCandidate: Hashable, Identifiable {
    let choice: BannerChoice
    let images: [String]
    var id: Int { choice.movieID }
}

/// Как будет выглядеть профиль с этим постером; можно выбрать любую из доступных картинок фильма.
private struct PosterPreviewView: View {
    let candidate: PosterCandidate
    let name: String
    let username: String
    let avatarData: Data?
    var onUse: (BannerChoice) -> Void
    @State private var selected: String?

    private var current: BannerChoice {
        BannerChoice(
            movieID: candidate.choice.movieID, title: candidate.choice.title,
            backdropPath: selected ?? candidate.images.first, posterPath: candidate.choice.posterPath)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                ProfilePreviewCard(
                    imagePath: current.imagePath, name: name, username: username, avatarData: avatarData, height: 230)
                    .padding(.horizontal, 16)
                VStack(spacing: 4) {
                    Text(candidate.choice.title).font(.headline)
                    Text("This is how your profile will look.").font(.footnote).foregroundStyle(.secondary)
                }
                if candidate.images.count > 1 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Pick a picture").font(.subheadline.weight(.semibold)).padding(.horizontal, 16)
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 10) {
                                ForEach(candidate.images, id: \.self) { path in
                                    let on = path == (selected ?? candidate.images.first)
                                    Button { selected = path } label: {
                                        RemoteImage(url: TMDBImage.url(path, .w342)) { Color(.secondarySystemBackground) }
                                            .frame(width: 128, height: 84)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .stroke(Color.accentColor, lineWidth: on ? 3 : 0))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                }
                Button { onUse(current) } label: {
                    Text("Use this poster").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 16)
            }
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Предпросмотр профиля с выбранным кадром и кнопка «Save»: ставит кадр в профиль сразу, без экрана редактирования.
struct ProfilePosterSetSheet: View {
    let choice: BannerChoice
    var onDone: () -> Void
    @Environment(AppSession.self) private var session
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let me = session.currentUser {
                    ProfilePreviewCard(
                        imagePath: choice.imagePath, name: me.shownName, username: me.username, avatarData: me.avatarData,
                        height: 230)
                        .padding(.horizontal, 16)
                }
                VStack(spacing: 4) {
                    Text(choice.title).font(.headline)
                    Text("This is how your profile will look.").font(.footnote).foregroundStyle(.secondary)
                }
                Button {
                    do {
                        try session.setProfilePoster(choice)
                        ToastCenter.shared.show(String(localized: "Profile poster updated"))
                        onDone()
                    } catch { errorMessage = userMessage(for: error) }
                } label: {
                    Text("Save").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 16)
                Spacer()
            }
            .padding(.top, 20)
            .navigationTitle("Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onDone) } }
            .errorAlert($errorMessage)
        }
        .presentationDetents([.medium, .large])
    }
}
