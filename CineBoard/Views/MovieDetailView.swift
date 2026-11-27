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
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    private var isSavedSomewhere: Bool {
        _ = dependencies.collections.revision
        guard let me = session.currentUser else { return false }
        return dependencies.collections.isMovieSaved(shown.id, by: me)
    }

    private var shown: Movie { model.shown }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BackdropHeader(path: shown.backdropPath)
                headerBlock
                    .padding(.top, shown.backdropPath == nil ? 0 : -48)
                    .padding(.horizontal)
                actions
                    .padding(.horizontal)

                VStack(alignment: .leading, spacing: 16) {
                    if model.isLoading && model.detail == nil {
                        ProgressView("Loading details…").frame(maxWidth: .infinity)
                    }
                    loadErrorBlock
                    overview
                    castAndCrew
                    myReviewSection
                    reviewsSection
                    TMDBAttribution()
                }
                .padding(.horizontal)
            }
            .padding(.top, shown.backdropPath == nil ? 16 : 0)
            .padding(.bottom)
        }
        .coordinateSpace(name: BackdropHeader.scrollSpace)
        .preferredColorScheme(.dark)
        .ignoresSafeArea(edges: shown.backdropPath == nil ? [] : .top)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle(shown.backdropPath == nil ? shown.title : "")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showSave) { SaveToCollectionSheet(movie: shown) }
        .sheet(isPresented: $showReviewEditor) { ReviewEditorView(movie: shown) }
        .errorAlert($model.actionError)
        .task { await model.load() }
    }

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
                if let g = shown.genres, !g.isEmpty {
                    Text(g.map(\.name).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                }
            }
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

/// Широкая картинка фильма в самом верху страницы: внизу затухает в чёрный фон, а при протягивании вниз
/// увеличивается (как баннер в профиле), не съезжая вместе с содержимым.
private struct BackdropHeader: View {
    let path: String?
    static let scrollSpace = "movieScroll"

    var body: some View {
        if let url = TMDBImage.url(path, .w780) {
            Color.clear
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        let pulled = max(0, geo.frame(in: .named(Self.scrollSpace)).minY)
                        ZStack {
                            RemoteImage(url: url) { Color(.secondarySystemBackground) }
                                .frame(width: geo.size.width, height: geo.size.height + pulled)
                                .clipped()
                            LinearGradient(
                                stops: [
                                    .init(color: Color(.systemBackground).opacity(0.0), location: 0.0),
                                    .init(color: Color(.systemBackground).opacity(0.0), location: 0.5),
                                    .init(color: Color(.systemBackground).opacity(0.7), location: 0.82),
                                    .init(color: Color(.systemBackground), location: 1.0),
                                ], startPoint: .top, endPoint: .bottom)
                        }
                        .frame(width: geo.size.width, height: geo.size.height + pulled)
                        .offset(y: -pulled)
                    }
                }
                .accessibilityHidden(true)
        }
    }
}
