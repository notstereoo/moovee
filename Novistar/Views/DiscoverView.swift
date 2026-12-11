import SwiftUI

/// Вкладка Discover: «что посмотрим сегодня?», затем свайп-карточки фильмов.
struct DiscoverTab: View {
    var body: some View {
        NavigationStack {
            ViewModelHost(make: { $0.makeDiscoverViewModel() }) { DiscoverContent(model: $0) }
                .toolbar(.hidden, for: .navigationBar)
                .appDestinations()
        }
    }
}

private struct DiscoverContent: View {
    @Bindable var model: DiscoverViewModel
    @State private var showFilters = false

    var body: some View {
        ZStack {
            switch model.phase {
            case .intro:
                DiscoverIntro(model: model)
            case .loading:
                DiscoverBackdrop(path: nil)
                ProgressView().controlSize(.large).tint(.white)
            case .swiping:
                DiscoverDeck(model: model)
            case .empty:
                message("No more movies for these filters", "Try changing the filters or start over.", action: ("Reset history", { model.resetHistory() }))
            case .failed(let text):
                message("Could not load movies", text, action: ("Try again", { model.retry() }))
            }
        }
        .environment(\.colorScheme, .dark)
        .overlay(alignment: .topTrailing) {
            if model.phase != .intro {
                HeaderCircleButton(systemImage: model.filter.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle", label: "Filters") {
                    showFilters = true
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if model.phase != .intro {
                Button { model.backToIntro() } label: {
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 44, height: 44).glassCircle()
                }
                .padding(.leading, 16).padding(.top, 0.3)
                .accessibilityLabel("Change mood")
            }
        }
        .sheet(isPresented: $showFilters) {
            DiscoverFilterSheet(filter: model.filter) { model.apply($0) }
        }
    }

    private func message(_ title: LocalizedStringKey, _ text: String, action: (LocalizedStringKey, () -> Void)) -> some View {
        ZStack {
            DiscoverBackdrop(path: nil)
            VStack(spacing: 12) {
                Text(title).font(.title3.bold())
                Text(text).font(.subheadline).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                Button(action.0, action: action.1).buttonStyle(.borderedProminent).padding(.top, 6)
            }
            .foregroundStyle(.white).padding(32)
        }
    }
}

// MARK: - Фон

/// Размытый постер под тёмным градиентом: фон меняется вместе с карточкой.
private struct DiscoverBackdrop: View {
    let path: String?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.12, green: 0.08, blue: 0.22), Color(red: 0.03, green: 0.03, blue: 0.08)], startPoint: .top, endPoint: .bottom)
            if let url = TMDBImage.url(path, .w342) {
                GeometryReader { g in
                    RemoteImage(url: url) { Color.clear }
                        .scaledToFill()
                        .frame(width: g.size.width, height: g.size.height)
                        .clipped()
                        .blur(radius: 70).saturation(1.4).opacity(0.75)
                }
                .transition(.opacity)
                .id(path)
            }
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.35), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.4), value: path)
    }
}

// MARK: - Приветствие

private struct DiscoverIntro: View {
    let model: DiscoverViewModel
    @State private var selected: Set<Int> = []
    @State private var series = false

    var body: some View {
        ZStack {
            DiscoverBackdrop(path: nil)
            VStack(alignment: .leading, spacing: 20) {
                Spacer(minLength: 30)
                VStack(alignment: .leading, spacing: 8) {
                    Text("What do you want to watch today?").font(.largeTitle.bold()).fixedSize(horizontal: false, vertical: true)
                    Text("Pick a mood or genre. Swipe right to save for later, left to skip.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                }
                Picker("Type", selection: $series) {
                    Text("Movies").tag(false)
                    Text("Series").tag(true)
                }
                .pickerStyle(.segmented)
                ScrollView {
                    FlowLayout(spacing: 10) {
                        ForEach(DiscoverOptions.genres(series: series)) { genre in
                            let on = selected.contains(genre.id)
                            Button {
                                if on { selected.remove(genre.id) } else { selected.insert(genre.id) }
                            } label: {
                                Text(genre.name)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .foregroundStyle(on ? Color.black : .white)
                                    .background(on ? Color.white : Color.white.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .sensoryFeedback(.selection, trigger: on)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                VStack(spacing: 10) {
                    Button { go() } label: {
                        Text(selected.isEmpty ? "Surprise me" : "Show me movies").font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .tint(.white).foregroundStyle(.black)
                }
                .padding(.bottom, 8)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
        }
        .onChange(of: series) { selected = [] }
    }

    private func go() { model.start(genres: Array(selected), series: series) }
}

// MARK: - Колода

private struct DiscoverDeck: View {
    let model: DiscoverViewModel
    @State private var drag: CGSize = .zero
    @State private var movieToSave: Movie?
    @State private var opened: Movie?
    private let threshold: CGFloat = 110

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                if let movie = model.current {
                    Spacer(minLength: 54)
                    card(movie)
                        .frame(width: geo.size.width - 36)
                    buttons(movie)
                        .padding(.top, 10).padding(.bottom, 8)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background { DiscoverBackdrop(path: model.current?.posterPath) }
        .navigationDestination(item: $opened) { MovieDetailView(movie: $0) }
        .sheet(item: $movieToSave, onDismiss: nil) { movie in
            SaveToCollectionSheet(movie: movie)
        }
    }

    // MARK: Карточка

    private func card(_ movie: Movie) -> some View {
        let progress = max(-1, min(1, drag.width / threshold))
        return DiscoverCardContent(movie: movie, facts: model.facts[movie.id], community: model.communityRating(for: movie))
        .onTapGesture { opened = movie }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the movie")
        .id(movie.id)
        .overlay(alignment: .topLeading) { stamp("WATCH LATER", color: .green, show: progress > 0.25).padding(26).rotationEffect(.degrees(-12)) }
        .overlay(alignment: .topTrailing) { stamp("SKIP", color: .red, show: progress < -0.25).padding(26).rotationEffect(.degrees(12)) }
        .offset(x: drag.width, y: drag.height * 0.3)
        .rotationEffect(.degrees(Double(drag.width) / 22), anchor: .bottom)
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { drag = $0.translation }
                .onEnded { value in
                    if value.translation.width > threshold || value.predictedEndTranslation.width > 320 {
                        fling(to: 1) { model.watchLater() }
                    } else if value.translation.width < -threshold || value.predictedEndTranslation.width < -320 {
                        fling(to: -1) { model.skip() }
                    } else {
                        withAnimation(.spring(duration: 0.35)) { drag = .zero }
                    }
                }
        )
        .sensoryFeedback(.impact(weight: .light), trigger: abs(progress) >= 1)
    }

    private func stamp(_ text: String, color: Color, show: Bool) -> some View {
        Text(text).font(.title3.weight(.heavy)).foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(color, lineWidth: 3))
            .opacity(show ? 1 : 0)
    }

    private func fling(to direction: CGFloat, then action: @escaping () -> Void) {
        withAnimation(.easeIn(duration: 0.22)) { drag = CGSize(width: direction * 600, height: drag.height) }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            action()
            drag = .zero
        }
    }

    // MARK: Кнопки

    private func buttons(_ movie: Movie) -> some View {
        HStack(spacing: 18) {
            round("xmark", tint: .red, size: 58, label: "Not interested") { fling(to: -1) { model.skip() } }
            round("rectangle.stack.badge.plus", tint: .white, size: 46, label: "Save to collection") { movieToSave = movie }
            ShareLink(item: TitleLink.shareText(for: movie), preview: SharePreview(movie.title)) {
                Image(systemName: "square.and.arrow.up").font(.title3.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 46, height: 46).glassCircle()
            }
            .accessibilityLabel("Share")
            round("clock.fill", tint: .green, size: 58, label: "Watch later") { fling(to: 1) { model.watchLater() } }
        }
    }

    private func round(_ icon: String, tint: Color, size: CGFloat, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(tint)
                .frame(width: size, height: size).glassCircle()
        }
        .accessibilityLabel(label)
    }
}

// MARK: - Содержимое карточки

private struct DiscoverCardContent: View {
    let movie: Movie
    let facts: DiscoverViewModel.Facts?
    let community: CommunityRating?

    private var meta: String {
        var parts: [String] = [movie.isSeries ? String(localized: "Series") : String(localized: "Movie")]
        if let y = movie.year { parts.append(y) }
        if let r = facts?.runtime, r > 0 { parts.append(r >= 60 ? "\(r / 60)h \(r % 60)m" : "\(r)m") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 12) {
            PosterImage(path: movie.posterPath, title: movie.title, size: .w500)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
                .frame(maxHeight: .infinity)
            VStack(spacing: 6) {
                Text(movie.title).font(.title2.bold()).multilineTextAlignment(.center).lineLimit(2)
                HStack(spacing: 8) {
                    Text(meta)
                    if let cert = facts?.certification, !cert.isEmpty, cert != "0", cert.lowercased() != "nr" {
                        Text(cert).font(.caption2.weight(.bold)).padding(.horizontal, 5).padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.white.opacity(0.6)))
                    }
                }
                .font(.footnote).foregroundStyle(.white.opacity(0.75))
                HStack(spacing: 12) {
                    if let v = movie.voteAverage, v > 0 {
                        Label(String(format: "%.1f", v), systemImage: "star.fill").foregroundStyle(.yellow.opacity(0.9))
                    }
                    if let community {
                        Label(String(format: "%.1f · %d", community.average, community.count), systemImage: "person.2.fill")
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .font(.caption.weight(.medium)).labelStyle(.titleAndIcon)
                if let genres = facts?.genres, !genres.isEmpty {
                    Text(genres.prefix(3).joined(separator: " · ")).font(.caption).foregroundStyle(.white.opacity(0.6))
                }
                if let text = movie.overview, !text.isEmpty {
                    Text(text).font(.footnote).foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.center).lineLimit(4).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Фильтры

struct DiscoverFilterSheet: View {
    @State var filter: DiscoverFilter
    var onApply: (DiscoverFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppDependencies.self) private var dependencies
    @State private var actorQuery = ""
    @State private var actorName: String?
    @State private var actorResults: [PersonSummary] = []

    private let ages = ["G", "PG", "PG-13", "R", "NC-17"]
    private let runtimes: [(title: LocalizedStringKey, max: Int?)] = [("Any", nil), ("Under 90 min", 90), ("Under 2 hours", 120), ("Under 3 hours", 180)]

    var body: some View {
        NavigationStack {
            Form {
                Section("Type") {
                    Picker("Type", selection: $filter.series) {
                        Text("Movies").tag(false)
                        Text("Series").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                Section("Genres") {
                    FlowLayout(spacing: 8) {
                        ForEach(DiscoverOptions.genres(series: filter.series)) { genre in
                            let on = filter.genres.contains(genre.id)
                            Button {
                                if on { filter.genres.removeAll { $0 == genre.id } } else { filter.genres.append(genre.id) }
                            } label: {
                                Text(genre.name).font(.footnote.weight(.medium))
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .foregroundStyle(on ? Color(.systemBackground) : .primary)
                                    .background(on ? Color.primary : .clear, in: Capsule())
                                    .overlay(Capsule().stroke(Color.primary.opacity(on ? 0 : 0.3)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                if !filter.series {
                    Section("Actor") {
                        if let actorName {
                            HStack {
                                Text(actorName)
                                Spacer()
                                Button("Remove") { filter.withCast = nil; self.actorName = nil }
                            }
                        } else {
                            TextField("Search actors", text: $actorQuery).autocorrectionDisabled()
                            ForEach(actorResults.prefix(5)) { p in
                                Button(p.name) {
                                    filter.withCast = p.id; actorName = p.name; actorQuery = ""; actorResults = []
                                }
                            }
                        }
                    }
                    Section("Age rating") {
                        Picker("Up to", selection: $filter.maxCertification) {
                            Text("Any").tag(String?.none)
                            ForEach(ages, id: \.self) { Text($0).tag(String?.some($0)) }
                        }
                    }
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
                Section("Minimum rating") {
                    Stepper(filter.minRating == 0 ? String(localized: "Any") : String(format: "%.1f+", filter.minRating),
                            value: $filter.minRating, in: 0...9, step: 0.5)
                }
                Section("Length") {
                    Picker("Length", selection: $filter.maxRuntime) {
                        ForEach(runtimes, id: \.max) { Text($0.title).tag($0.max) }
                    }
                }
                Section("Language") {
                    Picker("Original language", selection: $filter.language) {
                        Text("Any").tag(String?.none)
                        ForEach(DiscoverOptions.languages, id: \.code) { Text($0.name).tag(String?.some($0.code)) }
                    }
                }
                Section {
                    Button("Reset filters", role: .destructive) {
                        filter = DiscoverFilter(series: filter.series); actorName = nil
                    }
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { onApply(filter); dismiss() }
                }
            }
            .task(id: actorQuery) {
                let q = actorQuery.trimmingCharacters(in: .whitespaces)
                guard q.count >= 2 else { actorResults = []; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                actorResults = (try? await dependencies.catalog.searchPeople(query: q, page: 1).results) ?? []
            }
            .onChange(of: filter.series) { _, series in
                filter.genres = []
                if series { filter.withCast = nil; filter.maxCertification = nil; actorName = nil }
            }
        }
    }
}
