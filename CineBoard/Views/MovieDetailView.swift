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
                    .padding(.top, hasHeader ? -48 : 0)
                    .padding(.horizontal)

                VStack(alignment: .leading, spacing: 16) {
                    if model.isLoading && model.detail == nil {
                        ProgressView("Loading details…").frame(maxWidth: .infinity)
                    }
                    loadErrorBlock
                    overview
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
                    myReviewSection
                    reviewsSection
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
        .preferredColorScheme(.dark)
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
        HStack(alignment: .top, spacing: 16) {
            PosterImage(path: shown.posterPath, title: shown.title, size: .w500).frame(width: 140)
                .overlay(alignment: .topLeading) { WatchedButton(movie: shown, size: 34).padding(6) }
            VStack(alignment: .leading, spacing: 8) {
                Text(shown.title).font(.title2.bold())
                if shown.isSeries {
                    Label("Series", systemImage: "tv").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                if let y = shown.year { Text(y).foregroundStyle(.secondary) }
                CommunityRatingLabel(rating: model.communityRating)
                if let r = shown.voteAverage, r > 0 {
                    Label("TMDB \(String(format: "%.1f", r))", systemImage: "star.fill")
                        .font(.subheadline).foregroundStyle(.orange)
                }
                if let rt = shown.runtime, rt > 0 {
                    Text(shown.isSeries ? "\(rt) min per episode" : "\(rt) min").foregroundStyle(.secondary)
                }
                if let cert = model.extras?.certification {
                    Text(cert)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(Color.primary.opacity(0.5), lineWidth: 1))
                        .accessibilityLabel("Age rating \(cert)")
                }
                if let g = shown.genres, !g.isEmpty {
                    Text(g.map(\.name).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                }
                actionRow.padding(.top, 4)
            }
        }
    }

    /// Три круглые стеклянные кнопки сразу под информацией: сохранить в подборку, в избранное, оценить.
    private var actionRow: some View {
        HStack(spacing: 14) {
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
            Text(overview)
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

    @ViewBuilder
    private var myReviewSection: some View {
        if let mine = model.myReview {
            Text("Your review").font(.headline)
            ReviewRow(review: mine)
        }
    }

    private var reviewsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Reviews").font(.headline)
            let others = model.otherReviews
            if others.isEmpty {
                Text(model.myReview == nil ? "No reviews yet. Be the first!" : "No other reviews yet.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(others) { ReviewRow(review: $0) }
            }
        }
    }
}
