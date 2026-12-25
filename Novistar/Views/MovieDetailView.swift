import SwiftUI

struct MovieDetailView: View {
    let movie: Movie

    var body: some View {
        ViewModelHost(make: { $0.makeMovieDetailViewModel(movie) }) { MovieDetailContent(model: $0) }
    }
}

private struct MovieDetailContent: View {
    @Bindable var model: MovieDetailViewModel
    @State private var showReviewEditor = false
    @State private var showProof = false
    @State private var trailer: TrailerLink?
    @State private var depth: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppDependencies.self) private var dependencies

    /// Отметки подписок без заблокированных.
    private var proof: [ProofPerson] { model.proof.filter { !dependencies.moderation.isBlocked($0.id) } }

    private var shown: Movie { model.shown }
    /// Обложка — та же, что была на карточке, по которой открыли: не подменяется после загрузки описания.
    private var posterPath: String? { model.movie.posterPath ?? model.shown.posterPath }
    private var hasHeader: Bool { !model.extrasFinished || model.headerPath != nil }
    /// Светлая тема: вместо резкого кадра сверху — большая обложка на размытом фоне.
    private var light: Bool { colorScheme == .light }
    private var edgeToEdge: Bool { light || hasHeader }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !light && hasHeader { DetailHeader(path: model.headerPath) }
                VStack(alignment: .leading, spacing: 16) {
                    headerBlock
                        .padding(.top, light ? 108 : hasHeader ? -135 : 0)
                        .padding(.horizontal)
                    genreChips
                        .padding(.horizontal)
                    actionRow
                        .padding(.top, 2)
                        .padding(.horizontal, 8)
                    if !proof.isEmpty {
                        SocialProofBadge(people: proof) { showProof = true }
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal)
                            .transition(.opacity)
                    }
                }
                // Светлая тема: за всем верхом, до самого описания, лежит размытая обложка.
                .background { if light { BlurredHeader(path: posterPath) } }
                .animation(.snappy, value: model.proof)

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
                    TMDBAttribution()
                }
                .padding(.horizontal)
            }
            .padding(.top, edgeToEdge ? 0 : 16)
            .padding(.bottom)
        }
        .coordinateSpace(name: DetailHeader.scrollSpace)
        .background(Color(.systemBackground).ignoresSafeArea())
        .toolbarColorScheme(colorScheme == .dark ? .dark : nil, for: .navigationBar)
        .ignoresSafeArea(edges: edgeToEdge ? .top : [])
        // Как на главной: в покое кадр чистый, размытие сверху проявляется при прокрутке.
        .reportsScrollDepth($depth)
        .softTopEdge(strength: min(1, max(0, (depth - 6) / 50)), height: 110)
        .navigationTitle(edgeToEdge ? "" : shown.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
        .sensoryFeedback(trigger: model.isFavorite) { _, now in now ? .success : .impact(weight: .light) }
        .sheet(isPresented: $showReviewEditor) { ReviewEditorView(movie: shown) }
        .trailerPlayer($trailer)
        .errorAlert($model.actionError)
        // Открытое, но не сохранённое, со временем уходит из «Picks for You».
        .onAppear { dependencies.recommendations.markOpened(model.movie.id) }
        .task { await model.load() }
        .task { await model.loadExtras() }
        .task { await model.loadProof() }
        .sheet(isPresented: $showProof) { SocialProofSheet(title: shown.title, people: proof) }
    }

    // MARK: Блоки

    private var headerBlock: some View {
        VStack(spacing: 12) {
            PosterImage(path: posterPath, title: shown.title, size: .w500)
                .frame(width: light ? 268 : 205)
                .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
            Text(shown.title).font(.title.bold()).multilineTextAlignment(.center)
            if shown.isSeries {
                Label("Series", systemImage: "tv").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            factsRow
        }
        .frame(maxWidth: .infinity)
    }

    /// Две маленькие рамки справа от года и длительности: оценка Novistar (малиновая звезда) и TMDB.
    private var ratingBoxes: some View {
        HStack(spacing: 6) {
            Button { showReviewEditor = true } label: {
                ratingBox(
                    tint: .brand, value: model.communityRating.map { String(format: "%.1f", $0.average) } ?? "—",
                    source: "Novistar", tappable: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint(model.myReview == nil ? "Rate" : "My review")
            if let r = shown.voteAverage, r > 0 {
                ratingBox(tint: .orange, value: String(format: "%.1f", r), source: "TMDB")
            }
        }
    }

    /// Чья оценка — видно по цвету звезды; `tappable`: яркая рамка показывает, что на неё можно нажать.
    private func ratingBox(tint: Color, value: String, source: String, tappable: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 3) {
            Image(systemName: "star.fill").font(.caption2).foregroundStyle(tint)
            Text(value).font(.footnote.weight(.bold)).foregroundStyle(.primary)
        }
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(Color.primary.opacity(0.07), in: shape)
        .overlay(shape.stroke(Color.primary.opacity(tappable ? 0.85 : 0.25), lineWidth: 1))
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(source) \(value)")
    }

    @ViewBuilder
    private var genreChips: some View {
        if let g = shown.genres, !g.isEmpty {
            FlowLayout(spacing: 6, centered: true) {
                ForEach(g, id: \.name) { genre in
                    Text(genre.name)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .overlay(Capsule().stroke(Color.primary.opacity(0.35), lineWidth: 1))
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// Год · возраст (в белой рамке, с плюсом: «12+») · длительность и справа две оценки — в одну строку.
    private var factsRow: some View {
        let cert = AgeRating.label(model.extras?.certification)
        let runtime = shown.runtime.flatMap { $0 > 0 ? (shown.isSeries ? "\($0) min/ep" : "\($0) min") : nil }
        return HStack(spacing: 10) {
            if shown.year != nil || cert != nil || runtime != nil {
                HStack(spacing: 6) {
                    if let y = shown.year { Text(y) }
                    if let cert {
                        if shown.year != nil { Text("·") }
                        Text(cert)
                            .font(.caption.weight(.semibold)).foregroundStyle(.primary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.primary.opacity(0.8), lineWidth: 1))
                            .accessibilityLabel("Age rating \(cert)")
                    }
                    if let runtime {
                        if shown.year != nil || cert != nil { Text("·") }
                        Text(runtime)
                    }
                }
                .foregroundStyle(light ? AnyShapeStyle(Color.primary.opacity(0.65)) : AnyShapeStyle(.secondary))
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            ratingBoxes
        }
    }

    /// Троеточие справа сверху: поделиться, любимое, оценка.
    private var moreMenu: some View {
        Menu {
            ShareLink(item: TitleLink.shareText(for: shown), preview: SharePreview(shown.title)) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            Button { toggleFavorite() } label: {
                Label(
                    model.isFavorite ? LocalizedStringKey("Remove from Favorites") : "Add to Favorites",
                    systemImage: model.isFavorite ? "heart.slash" : "heart")
            }
            Button { showReviewEditor = true } label: {
                Label(rateTitle, systemImage: model.myReview == nil ? "star" : "star.fill")
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("More")
    }

    private var rateTitle: LocalizedStringKey {
        if model.myReview != nil { return "My Review" }
        return shown.isSeries ? "Rate a Series" : "Rate a Movie"
    }

    private func toggleFavorite() {
        let was = model.isFavorite
        model.toggleFavorite()
        guard model.isFavorite != was else { return }
        ToastCenter.shared.show(
            was ? String(localized: "Removed from Favorites") : String(localized: "Added to Favorites"))
    }

    /// Ряд под жанрами: трейлер и сохранить.
    private var actionRow: some View {
        HStack(spacing: 10) {
            trailerButton
            SaveMovieButton(movie: shown, size: 52)
        }
        .frame(maxWidth: .infinity)
    }

    /// Пока список видео грузится, кнопка уже стоит на месте (чтобы ряд не прыгал); без трейлера убирается.
    @ViewBuilder
    private var trailerButton: some View {
        let key = model.extras?.trailer?.key
        if key != nil || !model.extrasFinished {
            TrailerButton(height: 52, padding: 18) {
                if let key { $trailer.present(TrailerLink(key: key)) }
            }
            .disabled(key == nil)
            .opacity(key == nil ? 0.5 : 1)
        }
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
        let others = model.otherReviews.filter { !dependencies.moderation.isBlocked($0.author?.id) }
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
            .filter { !dependencies.moderation.isBlocked($0.author?.id) }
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
