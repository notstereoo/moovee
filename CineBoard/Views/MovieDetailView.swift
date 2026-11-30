import SwiftUI

struct MovieDetailView: View {
    let movie: Movie

    var body: some View {
        ViewModelHost(make: { $0.makeMovieDetailViewModel(movie) }) { MovieDetailContent(model: $0) }
    }
}

private struct MovieDetailContent: View {
    @Bindable var model: MovieDetailViewModel
    @State private var showSave = false
    @State private var showReviewEditor = false
    @State private var muted = true
    @State private var showTrailer = false
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    private var isSavedSomewhere: Bool {
        _ = dependencies.collections.revision
        guard let me = session.currentUser else { return false }
        return dependencies.collections.isMovieSaved(shown.id, by: me)
    }

    private var shown: Movie { model.shown }
    private var trailer: TitleVideo? { model.extras?.trailer }
    private var hasHeader: Bool { shown.backdropPath != nil || trailer != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DetailHeader(
                    backdropPath: shown.backdropPath, trailerKey: trailer?.key, muted: $muted,
                    onOpenTrailer: openTrailer)
                headerBlock
                    .padding(.top, hasHeader ? -135 : 0)
                    .padding(.horizontal)
                actionRow
                    .padding(.top, 6)
                    .padding(.horizontal)
                ratingBoxes
                    .padding(.horizontal)
                genreChips
                    .padding(.horizontal)

                VStack(alignment: .leading, spacing: 16) {
                    if model.isLoading && model.detail == nil {
                        ProgressView("Loading details…").frame(maxWidth: .infinity)
                    }
                    loadErrorBlock
                    overview
                    reviewsPreview
                    if let providers = model.extras?.providers { ProvidersSection(providers: providers) }
                    castAndCrew
                    if shown.isSeries {
                        SeasonsSection(showID: shown.id, showTitle: shown.title, seasons: model.extras?.seasons ?? [])
                    }
                    if let extras = model.extras {
                        GallerySection(backdrops: extras.backdrops, movie: shown)
                    }
                    if let franchise = model.franchise, franchise.parts.count > 1 {
                        TitleStrip(title: franchise.name, movies: franchise.parts, highlightID: shown.id)
                    }
                    TitleCollectionsSection(movie: shown)
                    if let extras = model.extras {
                        TitleStrip(title: shown.isSeries ? String(localized: "Similar series") : String(localized: "Similar movies"), movies: extras.similar)
                        TitleStrip(title: String(localized: "Recommended for you"), movies: extras.recommendations)
                    }
                    if let words = model.extras?.keywords, !words.isEmpty { KeywordChips(keywords: words) }
                    TMDBAttribution()
                }
                .padding(.horizontal)
            }
            .padding(.top, hasHeader ? 0 : 16)
            .padding(.bottom)
        }
        .coordinateSpace(name: DetailHeader.scrollSpace)
        // Страница фильма всегда тёмная. Не `preferredColorScheme`: он переопределяет тему всего окна и после ухода
        // со страницы иногда «залипает», из-за чего смена светлой/тёмной темы в приложении не срабатывает.
        .environment(\.colorScheme, .dark)
        .background(Color(.systemBackground).environment(\.colorScheme, .dark).ignoresSafeArea())
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .tabBar)
        .ignoresSafeArea(edges: hasHeader ? .top : [])
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle(hasHeader ? "" : shown.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSave) { SaveToCollectionSheet(movie: shown) }
        .sheet(isPresented: $showReviewEditor) { ReviewEditorView(movie: shown) }
        .errorAlert($model.actionError)
        .task { await model.load() }
        .task { await model.loadExtras() }
        .toolbar(showTrailer ? .hidden : .automatic, for: .navigationBar)
        .toolbar(showTrailer ? .hidden : .automatic, for: .tabBar)
        .overlay {
            if showTrailer, let trailer {
                TrailerOverlay(video: trailer, title: shown.title) { closeTrailer() }
                    .transition(.move(edge: .top))
                    .zIndex(2)
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.12), value: showTrailer)
    }

    private func openTrailer() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showTrailer = true
    }

    private func closeTrailer() { showTrailer = false }

    // MARK: Блоки

    private var headerBlock: some View {
        VStack(spacing: 12) {
            PosterImage(path: shown.posterPath, title: shown.title, size: .w500)
                .frame(width: 205)
                .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
            Text(shown.title).font(.title.bold()).multilineTextAlignment(.center)
            if shown.isSeries {
                Label("Series", systemImage: "tv").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            factsRow
        }
        .frame(maxWidth: .infinity)
    }

    /// Рейтинги в рамках под кнопками: пользователей CineBoard и TMDB.
    private var ratingBoxes: some View {
        HStack(spacing: 12) {
            ratingBox(
                icon: "person.2.fill", tint: .white,
                value: model.communityRating.map { String(format: "%.1f", $0.average) } ?? "—",
                caption: model.communityRating.map { "CineBoard · \(ratingsText($0.count))" } ?? "CineBoard · no ratings")
            if let r = shown.voteAverage, r > 0 {
                ratingBox(icon: "star.fill", tint: .orange, value: String(format: "%.1f", r), caption: "TMDB")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func ratingBox(icon: String, tint: Color, value: String, caption: String) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.subheadline).foregroundStyle(tint)
                Text(value).font(.title3.weight(.bold))
            }
            Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minWidth: 110)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var genreChips: some View {
        if let g = shown.genres, !g.isEmpty {
            FlowLayout(spacing: 6, centered: true) {
                ForEach(g, id: \.name) { genre in
                    Text(genre.name)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 1))
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Год · возраст (в белой рамке, с плюсом: «12+») · длительность в одну строку.
    @ViewBuilder
    private var factsRow: some View {
        let cert = model.extras?.certification.flatMap { $0.isEmpty ? nil : ($0.allSatisfy(\.isNumber) ? $0 + "+" : $0) }
        let runtime = shown.runtime.flatMap { $0 > 0 ? (shown.isSeries ? "\($0) min/ep" : "\($0) min") : nil }
        if shown.year != nil || cert != nil || runtime != nil {
            HStack(spacing: 6) {
                if let y = shown.year { Text(y) }
                if let cert {
                    if shown.year != nil { Text("·") }
                    Text(cert)
                        .font(.caption.weight(.semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.8), lineWidth: 1))
                        .accessibilityLabel("Age rating \(cert)")
                }
                if let runtime {
                    if shown.year != nil || cert != nil { Text("·") }
                    Text(runtime)
                }
            }
            .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    /// Четыре круглые стеклянные кнопки по центру под обложкой и информацией: просмотрено, сохранить, избранное, оценить.
    private var actionRow: some View {
        HStack(spacing: 18) {
            WatchedButton(movie: shown, size: 52)
            roundButton(
                systemImage: isSavedSomewhere ? "checkmark" : "plus", tint: isSavedSomewhere ? Color.accentColor : .primary,
                label: isSavedSomewhere ? "Saved. Change collections" : "Save to collection", feedback: isSavedSomewhere
            ) { showSave = true }
            roundButton(
                systemImage: model.isFavorite ? "heart.fill" : "heart", tint: model.isFavorite ? .pink : .primary,
                label: model.isFavorite ? "Remove from favorites" : "Add to favorites", feedback: model.isFavorite
            ) { model.toggleFavorite() }
            roundButton(
                systemImage: model.myReview == nil ? "star" : "star.fill", tint: model.myReview == nil ? .primary : .yellow,
                label: model.myReview == nil ? "Rate" : "My review", feedback: model.myReview != nil
            ) { showReviewEditor = true }
        }
        .frame(maxWidth: .infinity)
    }

    private func roundButton(
        systemImage: String, tint: Color, label: LocalizedStringKey, feedback: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 52, height: 52)
                .glassCircle()
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(trigger: feedback) { _, now in now ? .success : .impact(weight: .light) }
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var loadErrorBlock: some View {
        if let message = model.loadError {
            VStack(alignment: .leading, spacing: 8) {
                Label(message, systemImage: "exclamationmark.triangle").font(.subheadline)
                Button("Retry") { Task { await model.load() } }
            }
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder
    private var overview: some View {
        if let overview = shown.overview, !overview.isEmpty {
            Text("Description").font(.headline)
            if let tagline = model.extras?.tagline {
                Text("“\(tagline)”").font(.subheadline.italic()).foregroundStyle(.secondary)
            }
            ExpandableText(text: overview, lines: 3)
        } else if model.detail != nil {
            Text("No description available.").foregroundStyle(.secondary)
        }
    }

    /// Первые пять актёров и ключевая команда; полные списки открываются по заголовку.
    @ViewBuilder
    private var castAndCrew: some View {
        if let credits = shown.credits {
            PeopleStrip(
                title: "Cast", route: .cast(movieTitle: shown.title, credits.cast),
                people: credits.orderedCast.prefix(5).map(\.strip))
            PeopleStrip(
                title: "Crew", route: .crew(movieTitle: shown.title, credits.crew),
                people: credits.keyCrew(limit: 5).map(\.strip))
        }
    }

    /// До трёх отзывов сразу под описанием (свой первым); заголовок «Reviews ›» открывает все.
    private var reviewsPreview: some View {
        let mine = model.myReview
        let others = model.otherReviews
        let shownOthers = Array(others.prefix(mine == nil ? 3 : 2))
        return VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: MovieReviewsRoute(movie: shown)) {
                HStack(spacing: 5) {
                    Text("Reviews").font(.headline)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint("Shows all")
            if mine == nil && others.isEmpty {
                Text("No reviews yet. Be the first!").foregroundStyle(.secondary)
            } else {
                if let mine { ReviewRow(review: mine) }
                ForEach(shownOthers) { ReviewRow(review: $0) }
            }
        }
    }
}

/// Все отзывы о фильме: свой и других пользователей.
struct MovieReviewsRoute: Hashable { let movie: Movie }

struct MovieReviewsView: View {
    let movie: Movie
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        _ = dependencies.reviews.revision
        let list = dependencies.reviews.reviews(forMovie: movie.id)
        return ScrollView {
            if list.isEmpty {
                ContentUnavailableView(
                    "No reviews yet", systemImage: "star.bubble", description: Text("Be the first to rate this title."))
                    .padding(.top, 60)
            } else {
                LazyVStack(spacing: 12) { ForEach(list) { ReviewRow(review: $0) } }.padding(16)
            }
        }
        .navigationTitle("Reviews")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
    }
}

/// Описание в несколько строк: нажатие раскрывает полностью (всё ниже сдвигается), ещё раз — сворачивает.
struct ExpandableText: View {
    let text: String
    var lines = 3
    @State private var expanded = false
    @State private var fullHeight: CGFloat = 0
    @State private var shownHeight: CGFloat = 0

    private var truncatable: Bool { fullHeight > shownHeight + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
                .lineLimit(expanded ? nil : lines)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GeometryReader { Color.clear.preference(key: ExpandShownKey.self, value: $0.size.height) })
                .background(alignment: .top) {
                    Text(text)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .background(GeometryReader { Color.clear.preference(key: ExpandFullKey.self, value: $0.size.height) })
                }
            if truncatable || expanded {
                Text(expanded ? "less" : "more").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy(duration: 0.3)) { expanded.toggle() } }
        .onPreferenceChange(ExpandShownKey.self) { shownHeight = $0 }
        .onPreferenceChange(ExpandFullKey.self) { fullHeight = $0 }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(expanded ? "Collapse description" : "Expand description")
    }
}

private struct ExpandShownKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct ExpandFullKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
