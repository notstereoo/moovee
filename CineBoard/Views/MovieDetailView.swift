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
                if let words = model.extras?.keywords, !words.isEmpty {
                    KeywordChips(keywords: words).padding(.horizontal)
                }
                actions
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
                    if let extras = model.extras { GallerySection(backdrops: extras.backdrops, posters: extras.posters) }
                    if let franchise = model.franchise, franchise.parts.count > 1 {
                        TitleStrip(title: franchise.name, movies: franchise.parts, highlightID: shown.id)
                    }
                    myReviewSection
                    reviewsSection
                    if let extras = model.extras {
                        TitleStrip(title: shown.isSeries ? String(localized: "Similar series") : String(localized: "Similar movies"), movies: extras.similar)
                        TitleStrip(title: String(localized: "Recommended for you"), movies: extras.recommendations)
                    }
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
                moneyLine
            }
        }
    }

    @ViewBuilder
    private var moneyLine: some View {
        if let e = model.extras, e.hasMoney {
            VStack(alignment: .leading, spacing: 2) {
                if let b = e.budget, b > 0 { Text("Budget \(MoneyFormat.short(b))") }
                if let r = e.revenue, r > 0 { Text("Box office \(MoneyFormat.short(r))") }
            }
            .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            Button {
                showSave = true
            } label: {
                Label(
                    isSavedSomewhere ? "Saved · change" : "Save to collection",
                    systemImage: isSavedSomewhere ? "checkmark.circle.fill" : "plus"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { secondaryButtons }
                VStack(spacing: 10) { secondaryButtons }
            }
        }
        .controlSize(.large)
    }

    @ViewBuilder
    private var secondaryButtons: some View {
        Button {
            model.toggleFavorite()
        } label: {
            Label(
                model.isFavorite ? "In favorites" : "Add to favorites",
                systemImage: model.isFavorite ? "heart.fill" : "heart"
            )
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(model.isFavorite ? .pink : .accentColor)

        Button {
            showReviewEditor = true
        } label: {
            Label(model.myReview == nil ? "Rate" : "My review", systemImage: "star.bubble")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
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
