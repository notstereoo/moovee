import SwiftUI
import UIKit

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
                ProgressView().controlSize(.large).tint(Color.primary)
            case .swiping:
                DiscoverDeck(model: model)
            case .empty:
                message(
                    "Deck’s empty",
                    "These vibes ran dry. Shake the filters or wipe history.",
                    actions: [
                        ("Tweaks", { showFilters = true }),
                        ("Reset history", { model.resetHistory() }),
                    ]
                )
            case .failed(let text):
                message(
                    "Couldn’t load the deck",
                    text,
                    actions: [("Try again", { model.retry() })]
                )
            }
        }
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
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                        .frame(width: 44, height: 44).glassCircle()
                }
                .padding(.leading, 16).padding(.top, 0.3)
                .accessibilityLabel("Change mood")
            }
        }
        .sheet(isPresented: $showFilters) {
            DiscoverFilterSheet(filter: model.filter) { model.apply($0) }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private func message(
        _ title: LocalizedStringKey,
        _ text: String,
        actions: [(LocalizedStringKey, () -> Void)]
    ) -> some View {
        ZStack {
            DiscoverBackdrop(path: nil)
            VStack(spacing: 14) {
                Text(title).font(.title3.bold())
                Text(text).font(.subheadline).foregroundStyle(Color.primary.opacity(0.7)).multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    ForEach(Array(actions.enumerated()), id: \.offset) { index, item in
                        Button(item.0, action: item.1)
                            .buttonStyle(.borderedProminent)
                            .tint(index == 0 ? Color.primary : Color.primary.opacity(0.35))
                            .foregroundStyle(index == 0 ? Color(.systemBackground) : .primary)
                    }
                }
                .padding(.top, 6)
            }
            .foregroundStyle(Color.primary).padding(32)
        }
    }
}

// MARK: - Фон

/// Размытый постер под тёмным градиентом: фон меняется вместе с карточкой.
private struct DiscoverBackdrop: View {
    let path: String?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        ZStack {
            LinearGradient(
                colors: dark
                    ? [Color(red: 0.12, green: 0.08, blue: 0.22), Color(red: 0.03, green: 0.03, blue: 0.08)]
                    : [Color(red: 0.93, green: 0.91, blue: 0.99), .white],
                startPoint: .top, endPoint: .bottom)
            if let url = TMDBImage.url(path, .w342) {
                GeometryReader { g in
                    RemoteImage(url: url) { Color.clear }
                        .scaledToFill()
                        .frame(width: g.size.width, height: g.size.height)
                        .clipped()
                        .blur(radius: 70).saturation(1.4).opacity(dark ? 0.75 : 0.35)
                }
                .transition(.opacity)
                .id(path)
            }
            LinearGradient(
                colors: dark
                    ? [.black.opacity(0.15), .black.opacity(0.35), .black.opacity(0.85)]
                    : [.white.opacity(0.15), .white.opacity(0.35), .white.opacity(0.85)],
                startPoint: .top, endPoint: .bottom)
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
    @State private var startPulse = 0

    var body: some View {
        ZStack {
            DiscoverBackdrop(path: nil)
            VStack(alignment: .leading, spacing: 20) {
                Spacer(minLength: 30)
                VStack(alignment: .leading, spacing: 8) {
                    Text("What are we watching?")
                        .font(.largeTitle.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Pick genres. Swipe right to save, left to skip — feel it.")
                        .font(.subheadline).foregroundStyle(Color.primary.opacity(0.7))
                }
                Picker("Type", selection: $series) {
                    Text("Movies").tag(false)
                    Text("Series").tag(true)
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: series)

                ScrollView {
                    FlowLayout(spacing: 10) {
                        ForEach(DiscoverOptions.genres(series: series)) { genre in
                            let on = selected.contains(genre.id)
                            Button {
                                if on { selected.remove(genre.id) } else { selected.insert(genre.id) }
                            } label: {
                                Text("\(DiscoverOptions.genreEmoji(id: genre.id)) \(genre.name)")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .foregroundStyle(on ? Color(.systemBackground) : .primary)
                                    .background(on ? Color.primary : Color.primary.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .sensoryFeedback(.selection, trigger: on)
                        }
                    }
                }
                .scrollIndicators(.hidden)

                VStack(spacing: 10) {
                    Button {
                        startPulse += 1
                        go()
                    } label: {
                        Text(selected.isEmpty ? "Surprise me" : "Let’s go")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .tint(Color.primary).foregroundStyle(Color(.systemBackground))
                    .sensoryFeedback(.success, trigger: startPulse)
                }
                .padding(.bottom, 8)
            }
            .foregroundStyle(Color.primary)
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
    @State private var opened: Movie?
    @State private var thresholdTick = 0
    @State private var pastThreshold = false
    @State private var commitTick = 0
    @State private var skipTick = 0
    @State private var bursts: [EmojiBurst] = []
    private let threshold: CGFloat = 110

    var body: some View {
        GeometryReader { geo in
            ZStack {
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

                ForEach(bursts) { burst in
                    EmojiBurstView(burst: burst)
                        .position(x: geo.size.width / 2, y: geo.size.height * 0.42)
                        .allowsHitTesting(false)
                }
            }
        }
        .background { DiscoverBackdrop(path: model.current?.posterPath) }
        .navigationDestination(item: $opened) { MovieDetailView(movie: $0) }
        .sensoryFeedback(.success, trigger: commitTick)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.85), trigger: skipTick)
        .sensoryFeedback(.impact(weight: .medium), trigger: thresholdTick)
    }

    // MARK: Карточка

    private func card(_ movie: Movie) -> some View {
        let progress = max(-1, min(1, drag.width / threshold))
        let showLater = progress > 0.25
        let showSkip = progress < -0.25
        return DiscoverCardContent(movie: movie, facts: model.facts[movie.id], community: model.communityRating(for: movie))
            .onTapGesture { opened = movie }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the movie")
            .id(movie.id)
            .overlay(alignment: .topLeading) {
                stamp("HELL YES", color: .green, show: showLater, progress: progress)
                    .padding(22)
                    .rotationEffect(.degrees(-14))
            }
            .overlay(alignment: .topTrailing) {
                stamp("NAH", color: .red, show: showSkip, progress: -progress)
                    .padding(22)
                    .rotationEffect(.degrees(14))
            }
            .offset(x: drag.width, y: drag.height * 0.3)
            .rotationEffect(.degrees(Double(drag.width) / 22), anchor: .bottom)
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        drag = value.translation
                        let crossed = abs(value.translation.width) >= threshold
                        if crossed && !pastThreshold {
                            pastThreshold = true
                            thresholdTick += 1
                        } else if !crossed {
                            pastThreshold = false
                        }
                    }
                    .onEnded { value in
                        if value.translation.width > threshold || value.predictedEndTranslation.width > 280 {
                            commit(direction: 1) { model.save() }
                        } else if value.translation.width < -threshold || value.predictedEndTranslation.width < -280 {
                            commit(direction: -1) { model.skip() }
                        } else {
                            pastThreshold = false
                            withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) { drag = .zero }
                        }
                    }
            )
    }

    private func stamp(_ text: String, color: Color, show: Bool, progress: CGFloat) -> some View {
        let t = max(0, min(1, (progress - 0.25) / 0.75))
        return Text(text)
            .font(.title2.weight(.heavy))
            .foregroundStyle(color)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: 3.5))
            .scaleEffect(show ? 0.85 + 0.2 * t : 0.7)
            .opacity(show ? Double(0.35 + 0.65 * t) : 0)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: show)
    }

    private func commit(direction: CGFloat, then action: @escaping () -> Void) {
        spawnBurst(saving: direction > 0)
        if direction > 0 {
            commitTick += 1
        } else {
            skipTick += 1
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            drag = CGSize(width: direction * 640, height: drag.height * 0.35)
        }
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            action()
            drag = .zero
            pastThreshold = false
        }
    }

    private func spawnBurst(saving: Bool) {
        let symbols = saving
            ? ["🔥", "💚", "🔖", "✨", "🎬"]
            : ["👋", "💨", "🙈", "➡️", "💤"]
        let burst = EmojiBurst(
            id: UUID(),
            symbols: symbols.shuffled(),
            tint: saving ? .green : .red
        )
        bursts.append(burst)
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            bursts.removeAll { $0.id == burst.id }
        }
    }

    // MARK: Кнопки

    private func buttons(_ movie: Movie) -> some View {
        HStack(spacing: 18) {
            round("xmark", tint: .red, size: 58, label: "Not interested") {
                commit(direction: -1) { model.skip() }
            }
            round("rectangle.stack.badge.plus", tint: .primary, size: 46, label: "Save to collection") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                SaveFlow.shared.openCollections(for: movie)
            }
            ShareLink(item: TitleLink.shareText(for: movie), preview: SharePreview(movie.title)) {
                Image(systemName: "square.and.arrow.up").font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                    .frame(width: 46, height: 46).glassCircle()
            }
            .accessibilityLabel("Share")
            round("bookmark.fill", tint: .green, size: 58, label: "Save") {
                commit(direction: 1) { model.save() }
            }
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

// MARK: - Emoji burst

private struct EmojiBurst: Identifiable {
    let id: UUID
    let symbols: [String]
    let tint: Color
}

private struct EmojiBurstView: View {
    let burst: EmojiBurst
    @State private var launched = false

    var body: some View {
        ZStack {
            ForEach(Array(burst.symbols.prefix(5).enumerated()), id: \.offset) { index, symbol in
                let angle = Double(index) / 5.0 * .pi * 2 - .pi / 2
                let radius: CGFloat = launched ? 78 + CGFloat(index % 2) * 18 : 8
                Text(symbol)
                    .font(.system(size: launched ? 28 : 14))
                    .opacity(launched ? 0 : 1)
                    .offset(
                        x: launched ? CGFloat(cos(angle)) * radius : 0,
                        y: launched ? CGFloat(sin(angle)) * radius - 20 : 0
                    )
                    .scaleEffect(launched ? 1.15 : 0.4)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.68)) {
                launched = true
            }
        }
    }
}

// MARK: - Содержимое карточки

private struct DiscoverCardContent: View {
    let movie: Movie
    let facts: DiscoverViewModel.Facts?
    let community: CommunityRating?
    @Environment(\.colorScheme) private var colorScheme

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
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.primary.opacity(0.6)))
                    }
                }
                .font(.footnote).foregroundStyle(Color.primary.opacity(0.75))
                HStack(spacing: 12) {
                    if let v = movie.voteAverage, v > 0 {
                        Label(String(format: "%.1f", v), systemImage: "star.fill").foregroundStyle(colorScheme == .dark ? Color.yellow.opacity(0.9) : Color.orange)
                    }
                    if let community {
                        Label(String(format: "%.1f · %d", community.average, community.count), systemImage: "person.2.fill")
                            .foregroundStyle(Color.primary.opacity(0.75))
                    }
                }
                .font(.caption.weight(.medium)).labelStyle(.titleAndIcon)
                if let genres = facts?.genres, !genres.isEmpty {
                    Text(genres.prefix(3).joined(separator: " · ")).font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                }
                if let text = movie.overview, !text.isEmpty {
                    Text(text).font(.footnote).foregroundStyle(Color.primary.opacity(0.85))
                        .multilineTextAlignment(.center).lineLimit(4).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
                }
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 6)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Фильтры (кастомный sheet)

struct DiscoverFilterSheet: View {
    @State var filter: DiscoverFilter
    var onApply: (DiscoverFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(AppDependencies.self) private var dependencies
    @State private var actorQuery = ""
    @State private var actorName: String?
    @State private var actorResults: [PersonSummary] = []
    @State private var applyPulse = 0
    @State private var chipPulse = 0

    private let ages = ["G", "PG", "PG-13", "R", "NC-17"]
    private let ratingSnacks: [(title: String, value: Double)] = [
        ("Any", 0), ("6+", 6), ("7+", 7), ("8+", 8),
    ]
    private let runtimeSnacks: [(title: String, max: Int?)] = [
        ("Any", nil), ("< 90m", 90), ("< 2h", 120), ("< 3h", 180),
    ]

    private var selectedEraId: String {
        for era in DiscoverOptions.eras {
            if filter.yearFrom == era.from && filter.yearTo == era.to { return era.id }
        }
        if filter.yearFrom != nil || filter.yearTo != nil { return "custom" }
        return "any"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    typeSection
                    sectionTitle("Genres")
                    genreChips
                    sectionTitle("Era")
                    eraChips
                    if selectedEraId == "custom" {
                        yearSteppers
                    }
                    sectionTitle("Minimum rating")
                    ratingChips
                    sectionTitle("Length")
                    runtimeChips
                    sectionTitle("Language")
                    languageChips
                    if !filter.series {
                        sectionTitle("Age rating")
                        ageChips
                        actorBlock
                    }
                }
                .padding(20)
                .padding(.bottom, 88)
            }
            .background((colorScheme == .dark ? Color(red: 0.07, green: 0.06, blue: 0.1) : Color(.systemBackground)).ignoresSafeArea())
            .navigationTitle("Tune it")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") {
                        filter = DiscoverFilter(series: filter.series)
                        actorName = nil
                        actorQuery = ""
                        chipPulse += 1
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    applyPulse += 1
                    onApply(filter)
                    dismiss()
                } label: {
                    Text("Apply")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.primary)
                .foregroundStyle(Color(.systemBackground))
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
                .sensoryFeedback(.success, trigger: applyPulse)
            }
            .sensoryFeedback(.selection, trigger: chipPulse)
            .task(id: actorQuery) {
                let q = actorQuery.trimmingCharacters(in: .whitespaces)
                guard q.count >= 2 else { actorResults = []; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                actorResults = (try? await dependencies.catalog.searchPeople(query: q, page: 1).results) ?? []
            }
            .onChange(of: filter.series) { _, series in
                filter.genres = []
                if series {
                    filter.withCast = nil
                    filter.maxCertification = nil
                    actorName = nil
                }
            }
        }
    }

    // MARK: Sections

    private var typeSection: some View {
        Picker("Type", selection: $filter.series) {
            Text("Movies").tag(false)
            Text("Series").tag(true)
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: filter.series)
    }

    private var genreChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(DiscoverOptions.genres(series: filter.series)) { genre in
                let on = filter.genres.contains(genre.id)
                DiscoverSnackChip(
                    title: "\(DiscoverOptions.genreEmoji(id: genre.id)) \(genre.name)",
                    selected: on
                ) {
                    if on {
                        filter.genres.removeAll { $0 == genre.id }
                    } else {
                        filter.genres.append(genre.id)
                    }
                    chipPulse += 1
                }
            }
        }
    }

    private var eraChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(DiscoverOptions.eras, id: \.id) { era in
                DiscoverSnackChip(title: era.title, selected: selectedEraId == era.id) {
                    filter.yearFrom = era.from
                    filter.yearTo = era.to
                    chipPulse += 1
                }
            }
        }
    }

    private var yearSteppers: some View {
        HStack(spacing: 12) {
            yearNudge(title: "From", value: $filter.yearFrom, fallback: 1980)
            yearNudge(title: "To", value: $filter.yearTo, fallback: Calendar.current.component(.year, from: .now))
        }
    }

    private func yearNudge(title: String, value: Binding<Int?>, fallback: Int) -> some View {
        let current = value.wrappedValue ?? fallback
        return VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack {
                Button {
                    value.wrappedValue = max(1950, current - 1)
                    chipPulse += 1
                } label: {
                    Image(systemName: "minus").frame(width: 36, height: 36)
                }
                .buttonStyle(.bordered)
                Text(String(current))
                    .font(.headline.monospacedDigit())
                    .frame(minWidth: 52)
                Button {
                    let maxYear = Calendar.current.component(.year, from: .now) + 1
                    value.wrappedValue = min(maxYear, current + 1)
                    chipPulse += 1
                } label: {
                    Image(systemName: "plus").frame(width: 36, height: 36)
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var ratingChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(ratingSnacks, id: \.value) { snack in
                DiscoverSnackChip(title: snack.title, selected: filter.minRating == snack.value) {
                    filter.minRating = snack.value
                    chipPulse += 1
                }
            }
        }
    }

    private var runtimeChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(runtimeSnacks, id: \.title) { snack in
                DiscoverSnackChip(title: snack.title, selected: filter.maxRuntime == snack.max && filter.minRuntime == nil) {
                    filter.minRuntime = nil
                    filter.maxRuntime = snack.max
                    chipPulse += 1
                }
            }
        }
    }

    private var languageChips: some View {
        FlowLayout(spacing: 8) {
            DiscoverSnackChip(title: "Any", selected: filter.language == nil) {
                filter.language = nil
                chipPulse += 1
            }
            ForEach(DiscoverOptions.languages, id: \.code) { lang in
                DiscoverSnackChip(title: lang.name, selected: filter.language == lang.code) {
                    filter.language = lang.code
                    chipPulse += 1
                }
            }
        }
    }

    private var ageChips: some View {
        FlowLayout(spacing: 8) {
            DiscoverSnackChip(title: "Any", selected: filter.maxCertification == nil) {
                filter.maxCertification = nil
                chipPulse += 1
            }
            ForEach(ages, id: \.self) { age in
                DiscoverSnackChip(title: age, selected: filter.maxCertification == age) {
                    filter.maxCertification = age
                    chipPulse += 1
                }
            }
        }
    }

    private var actorBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Actor")
            if let actorName {
                HStack {
                    Text(actorName).font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("Clear") {
                        filter.withCast = nil
                        self.actorName = nil
                        chipPulse += 1
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .padding(12)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                TextField("Search actors", text: $actorQuery)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .autocorrectionDisabled()
                ForEach(actorResults.prefix(5)) { person in
                    Button {
                        filter.withCast = person.id
                        actorName = person.name
                        actorQuery = ""
                        actorResults = []
                        chipPulse += 1
                    } label: {
                        Text(person.name)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.primary.opacity(0.55))
    }
}

// MARK: - Chip

private struct DiscoverSnackChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .foregroundStyle(selected ? Color(.systemBackground) : .primary)
                .background(selected ? Color.primary : Color.primary.opacity(0.1), in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(selected ? 0 : 0.18)))
        }
        .buttonStyle(.plain)
    }
}
