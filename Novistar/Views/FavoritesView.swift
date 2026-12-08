import SwiftUI

/// Закреплённая коллекция «Favorite movies and actors»: оформлена как обычная подборка — свой градиент,
/// зеркальные строки фильмов, смена порядка и настройка цвета (для владельца).
struct FavoritesView: View {
    let user: UserAccount

    var body: some View {
        ViewModelHost(make: { $0.makeProfileViewModel(user: user) }) { FavoritesContent(model: $0) }
    }
}

private struct FavoritesContent: View {
    @Bindable var model: ProfileViewModel
    @State private var showTheme = false
    @State private var rowWidth: CGFloat = 358
    /// Идёт перенос элемента зажатием: прокрутка на это время отключается.
    @State private var isDragging = false

    @Environment(\.colorScheme) private var scheme
    /// Текст прямо на градиенте: чёрный в светлой теме, белый в тёмной.
    private var onGradient: Color { scheme == .light ? .black : .white }

    var body: some View {
        let movies = model.favoriteMovies
        let series = model.favoriteSeries
        let actors = model.favoritePeople
        let directors = model.favoriteDirectors
        let isEmpty = movies.isEmpty && series.isEmpty && actors.isEmpty && directors.isEmpty
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(films: movies.count, series: series.count, people: actors.count + directors.count)
                if !actors.isEmpty { peopleSection("Favorite actors", people: actors, role: .actor) }
                if !directors.isEmpty { peopleSection("Favorite directors", people: directors, role: .director) }
                if isEmpty {
                    ContentUnavailableView(
                        "No favorites yet", systemImage: "heart",
                        description: Text(
                            model.isMe
                                ? "Tap the heart on a movie or an actor's page to add it here."
                                : "This user hasn't picked any favorites yet.")
                    )
                }
                if !movies.isEmpty {
                    sectionTitle("Favorite films", count: movies.count)
                    titleRows(movies, series: false)
                }
                if !series.isEmpty {
                    sectionTitle("Favorite series", count: series.count)
                    titleRows(series, series: true)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDisabled(isDragging)
        .background {
            let theme = model.favoritesTheme
            LinearGradient(colors: [theme.top, theme.bottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .toolbar {
            if model.isMe {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Edit", systemImage: "pencil") { showTheme = true }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("Collection actions")
                }
            }
        }
        .sheet(isPresented: $showTheme) { FavoritesThemeEditor(model: model) }
        .errorAlert($model.errorMessage)
    }

    private func header(films: Int, series: Int, people: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("Favorites").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                Image(systemName: "heart.fill").font(.title2).foregroundStyle(.pink)
            }
            HStack(spacing: 6) {
                Text(filmsText(films))
                Text("·")
                Text(series == 1 ? "1 series" : "\(series) series")
                Text("·")
                Text(peopleText(people))
            }
            .font(.caption).foregroundStyle(.secondary)
            if model.isMe && films + series + people > 1 {
                Text("Touch and hold to reorder").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sectionTitle(_ title: LocalizedStringKey, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.headline)
            Text("\(count)").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.top, 8)
        .accessibilityAddTraits(.isHeader)
    }

    /// Фильмы или сериалы: строки зеркальны по очереди; владелец может зажать строку и перенести её.
    private func titleRows(_ items: [FavoriteMovie], series: Bool) -> some View {
        ReorderableStack(
            items: items, axis: .vertical, spacing: 20, enabled: model.isMe, isDragging: $isDragging,
            onMove: { from, to in model.moveFavorites(series: series, from: IndexSet(integer: from), to: to) }
        ) { fav in
            let index = items.firstIndex { $0.id == fav.id } ?? 0
            NavigationLink(value: Movie(favorite: fav)) {
                FavoriteMovieRow(fav: fav, mirrored: index % 2 == 1, rating: model.communityRating(of: fav.movieID))
            }
            .buttonStyle(.plain)
        }
    }

    /// Плашка «Favorite actors» / «Favorite directors»: заголовок открывает полный список, ниже — лента крупных фото,
    /// на экране помещаются ровно три, остальные листаются вправо; владелец может зажать фото и переставить.
    private func peopleSection(_ title: LocalizedStringKey, people: [PersonRef], role: PersonRole) -> some View {
        let gap: CGFloat = 14
        let cell = max(80, (rowWidth - gap * 2) / 3)
        return VStack(alignment: .leading, spacing: 12) {
            NavigationLink(value: ProfileRoute.favoritePeople(model.user, role)) {
                HStack(spacing: 6) {
                    Text(title).font(.headline)
                    Text("\(people.count)").font(.subheadline).opacity(0.7)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7)
                }
                .foregroundStyle(onGradient)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ScrollView(.horizontal, showsIndicators: false) {
                ReorderableStack(
                    items: people, axis: .horizontal, spacing: gap, enabled: model.isMe, isDragging: $isDragging,
                    onMove: { from, to in model.moveFavoritePeople(role: role, from: IndexSet(integer: from), to: to) }
                ) { personCell($0, width: cell) }
            }
            .scrollDisabled(isDragging)
            .scrollClipDisabled()
        }
        .padding(.bottom, 6)
    }

    private func personCell(_ person: PersonRef, width: CGFloat) -> some View {
        NavigationLink(value: person) {
            VStack(spacing: 8) {
                PersonAvatar(path: person.profilePath, name: person.name, size: width)
                    .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                Text(person.name).font(.footnote.weight(.semibold)).foregroundStyle(onGradient)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(width: width)
        }
        .buttonStyle(.plain)
    }
}

/// Строка любимого фильма в том же формате, что в подборках: обложка и справа/слева название, год · длительность,
/// жанры и оценки. Детали (их не хранит избранное) подгружаются из каталога. Соседние строки зеркальны.
private struct FavoriteMovieRow: View {
    let fav: FavoriteMovie
    let mirrored: Bool
    let rating: CommunityRating?
    @Environment(AppDependencies.self) private var dependencies
    @State private var details: Movie?

    private var movie: Movie { details ?? Movie(favorite: fav) }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            if mirrored { info; poster } else { poster; info }
        }
        .frame(height: GlowPoster.width * 1.5)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .task(id: fav.movieID) {
            guard details == nil, let m = try? await dependencies.catalog.details(id: fav.movieID) else { return }
            details = m
        }
    }

    private var poster: some View {
        PosterImage(path: fav.posterPath, title: fav.title, size: .w500)
            .frame(width: GlowPoster.width)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }

    private var info: some View {
        VStack(alignment: mirrored ? .trailing : .leading, spacing: 6) {
            Text(fav.title).font(.headline).lineLimit(2)
            if let line = yearAndRuntime { Text(line).font(.subheadline).foregroundStyle(.secondary) }
            if let g = movie.genres, !g.isEmpty {
                Text(g.map(\.name).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            if let r = movie.voteAverage, r > 0 {
                Label("TMDB \(String(format: "%.1f", r))", systemImage: "star.fill")
                    .font(.subheadline).foregroundStyle(.orange)
            }
            if let rating { CommunityRatingLabel(rating: rating).lineLimit(1).minimumScaleFactor(0.6) }
        }
        .multilineTextAlignment(mirrored ? .trailing : .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: mirrored ? .topTrailing : .topLeading)
    }

    private var yearAndRuntime: String? {
        var parts: [String] = []
        if let y = fav.year ?? movie.year { parts.append(y) }
        if let rt = movie.runtime, rt > 0 { parts.append(movie.isSeries ? "\(rt) min/ep" : "\(rt) min") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// Настройка цвета коллекции: те же предпросмотр, палитра, «мои цвета» и свой градиент, что у обычных подборок.
private struct FavoritesThemeEditor: View {
    let model: ProfileViewModel
    var body: some View {
        ViewModelHost(make: { $0.makeEditorViewModel(collection: nil) }) { Content(profile: model, editor: $0) }
    }

    private struct Content: View {
        let profile: ProfileViewModel
        @Bindable var editor: CollectionEditorViewModel
        @Environment(\.dismiss) private var dismiss
        @State private var loaded = false

        var body: some View {
            NavigationStack {
                Form { ThemeSection(model: editor) }
                    .navigationTitle("Color")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                profile.setFavoritesTheme(editor.themeID)
                                dismiss()
                            }
                        }
                    }
                    .errorAlert($editor.errorMessage)
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                editor.title = String(localized: "Favorites")
                let current = profile.favoritesTheme
                if CollectionTheme.isCustom(current.id) {
                    editor.themeID = current.id
                    editor.customTop = Color(hex: current.baseTop)
                    editor.customBottom = Color(hex: current.baseBottom)
                } else {
                    editor.select(current)
                }
            }
        }
    }
}
