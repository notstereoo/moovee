import SwiftUI

/// Крупный плюс посередине пустой подборки.
struct AddMoviesPrompt: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.system(size: 34, weight: .medium))
                    .frame(width: 88, height: 88)
                    .background(Color.primary.opacity(0.12), in: Circle())
                Text("Add movies").font(.headline)
                Text("Search the catalog or pick from your collections")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 32).padding(.vertical, 40)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Что отмечено для добавления; общее для поиска и всех открытых подборок.
@MainActor @Observable
private final class MovieSelection {
    private(set) var movies: [Movie] = []
    /// Что уже лежит в подборке: такие фильмы отмечены и не нажимаются.
    let existing: Set<Int>
    let capacity: Int
    private(set) var tick = 0

    init(target: MovieCollection) {
        existing = Set(target.items.map(\.movieID))
        capacity = target.isSystem ? .max : max(0, CollectionRules.maxItems - target.items.count)
    }

    func contains(_ movie: Movie) -> Bool { movies.contains { $0.id == movie.id } }

    func toggle(_ movie: Movie) {
        if let index = movies.firstIndex(where: { $0.id == movie.id }) {
            movies.remove(at: index)
        } else if movies.count < capacity {
            movies.append(movie)
        } else {
            ToastCenter.shared.show(String(localized: "This collection is full"))
            return
        }
        tick += 1
    }
}

private enum PickSource: Hashable {
    case system(SystemList)
    case collection(MovieCollection)
}

/// «Добавить фильмы»: сверху поиск по каталогу, ниже свои и добавленные подборки в свёрнутом виде.
/// Фильмы отмечаются нажатием на обложку, «Done» кладёт их в подборку.
struct AddMoviesSheet: View {
    let target: MovieCollection

    var body: some View {
        ViewModelHost(make: { $0.makeCollectionsViewModel() }) { AddMoviesContent(model: $0, target: target) }
    }
}

private struct AddMoviesContent: View {
    @Bindable var model: CollectionsViewModel
    let target: MovieCollection
    @Environment(\.dismiss) private var dismiss
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var selection: MovieSelection
    @State private var query = ""
    @State private var results: [Movie] = []
    @State private var isSearching = false
    @State private var failure: String?
    @State private var errorMessage: String?
    @FocusState private var typing: Bool

    init(model: CollectionsViewModel, target: MovieCollection) {
        self.model = model
        self.target = target
        _selection = State(initialValue: MovieSelection(target: target))
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                searchField
                if trimmed.isEmpty { collections } else { searchResults }
            }
            .padding(.top, 4)
            .modifier(PickerChrome(selection: selection, cancel: { dismiss() }, done: add))
            .navigationDestination(for: PickSource.self) { source in
                SourceGrid(model: model, source: source, selection: selection)
                    .modifier(PickerChrome(selection: selection, cancel: nil, done: add))
            }
        }
        .sensoryFeedback(.selection, trigger: selection.tick)
        .errorAlert($errorMessage)
        .task(id: trimmed) { await search(trimmed) }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search movies and series", text: $query)
                .focused($typing)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    query = ""
                    typing = false
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .contentShape(Capsule())
        .onTapGesture { typing = true }
        .background(Color.primary.opacity(0.08), in: Capsule())
        .padding(.horizontal, 16)
    }

    private var collections: some View {
        ScrollView {
            VStack(spacing: 0) {
                PillPicker(selection: $model.scope, options: CollectionsViewModel.Scope.allCases) { Text($0.title) }
                    .padding(.bottom, 8)
                if model.scope == .mine {
                    ForEach(SystemList.allCases, id: \.self) { list in
                        if !isTarget(list) {
                            row(.system(list)) {
                                CollectionRowLabel(
                                    title: list.title, films: model.items(of: list).count, isPublic: false,
                                    symbol: list == .saved ? CollectionRowLabel.allSavedSymbol : CollectionRowLabel.watchedSymbol)
                            }
                        }
                    }
                }
                ForEach(model.visible.filter { $0.id != target.id }) { c in
                    row(.collection(c)) { CollectionRowLabel(collection: c) }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func isTarget(_ list: SystemList) -> Bool { list == .saved ? target.isWatchLater : target.isWatched }

    private func row(_ source: PickSource, @ViewBuilder label: () -> some View) -> some View {
        VStack(spacing: 6) {
            NavigationLink(value: source) {
                HStack {
                    label()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
            .padding(.vertical, 6)
            Divider()
        }
    }

    @ViewBuilder
    private var searchResults: some View {
        if isSearching && results.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let failure, results.isEmpty {
            ContentUnavailableView("Search failed", systemImage: "wifi.slash", description: Text(failure))
        } else if results.isEmpty {
            ContentUnavailableView.search(text: trimmed)
        } else {
            ScrollView { SelectableMovieGrid(movies: results, selection: selection).padding(.vertical, 8) }
                .scrollDismissesKeyboard(.immediately)
        }
    }

    private func search(_ text: String) async {
        failure = nil
        results = []
        guard !text.isEmpty else { isSearching = false; return }
        isSearching = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let catalog = dependencies.catalog
        async let movies = catalog.search(query: text, page: 1)
        async let series = catalog.searchSeries(query: text, page: 1)
        var foundMovies: [Movie] = [], foundSeries: [Movie] = []
        var error: Error?
        do { foundMovies = try await movies.results } catch let e { error = e }
        do { foundSeries = try await series.results } catch let e { error = e }
        guard !Task.isCancelled else { return }
        results = SearchHit.ranked(query: text, movies: foundMovies, series: foundSeries, people: [])
            .compactMap { hit -> Movie? in
                if case .title(let movie) = hit { return movie }
                return nil
            }
        if results.isEmpty, let error { failure = userMessage(for: error) }
        isSearching = false
    }

    private func add() {
        guard let me = session.currentUser else { return }
        do {
            // С конца: первый отмеченный окажется в подборке самым новым, то есть первым.
            for movie in selection.movies.reversed() {
                try dependencies.collections.add(movie, to: target, as: me)
            }
            dismiss()
        } catch { errorMessage = userMessage(for: error) }
    }
}

/// Заголовок со счётчиком и кнопки «Cancel» / «Done» — на каждом экране выбора.
private struct PickerChrome: ViewModifier {
    let selection: MovieSelection
    let cancel: (() -> Void)?
    let done: () -> Void

    func body(content: Content) -> some View {
        content
            .navigationTitle(selection.movies.isEmpty ? Text("Add movies") : Text("\(selection.movies.count) selected"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let cancel {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: done).disabled(selection.movies.isEmpty)
                }
            }
    }
}

private struct SourceGrid: View {
    let model: CollectionsViewModel
    let source: PickSource
    let selection: MovieSelection

    private var movies: [Movie] {
        switch source {
        case .system(let list):
            model.items(of: list).sorted { $0.addedAt > $1.addedAt }.map(Movie.init(item:))
        case .collection(let c):
            c.sortedItems.map(Movie.init(item:))
        }
    }

    private var title: String {
        switch source {
        case .system(let list): list.title
        case .collection(let c): c.displayTitle
        }
    }

    var body: some View {
        let movies = movies
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(title).font(.title2.bold()).padding(.horizontal, 16)
                if movies.isEmpty {
                    Text("No movies here yet").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40)
                } else {
                    SelectableMovieGrid(movies: movies, selection: selection)
                }
            }
            .padding(.vertical, 12)
        }
    }
}

private struct SelectableMovieGrid: View {
    let movies: [Movie]
    let selection: MovieSelection
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(movies) { card($0) }
        }
        .padding(.horizontal, 12)
    }

    private func card(_ movie: Movie) -> some View {
        let added = selection.existing.contains(movie.id)
        let on = added || selection.contains(movie)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button {
            selection.toggle(movie)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                PosterImage(path: movie.posterPath, title: movie.title, size: .w342)
                    .overlay {
                        if on { shape.fill(.black.opacity(0.4)) }
                    }
                    .overlay { shape.stroke(Color.primary, lineWidth: on && !added ? 3 : 0) }
                    .overlay(alignment: .topTrailing) {
                        if on {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title2)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.black, .white)
                                .padding(6)
                        }
                    }
                Text(movie.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
            }
            .opacity(added ? 0.45 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(added)
        .accessibilityLabel(movie.title)
        .accessibilityValue(added ? Text("Already added") : Text(""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
