import SwiftUI

/// Куда ведёт следующий шаг окна публикации.
private enum ComposerRoute: Hashable {
    /// Фильмы выбранной подборки (для поста или оценки).
    case films(MovieCollection)
    case write(ComposerSubject)
}

/// О чём пост: подборка или фильм/сериал.
private enum ComposerSubject: Hashable {
    case collection(MovieCollection)
    case movie(Movie)
}

/// Окно «+» в ленте: сначала выбор (подборка или фильм), потом текст.
struct PostComposerSheet: View {
    let kind: ComposerKind

    var body: some View {
        ViewModelHost(make: { $0.makePostComposerViewModel(kind: kind) }) { ComposerContent(model: $0) }
    }
}

private struct ComposerContent: View {
    @Bindable var model: PostComposerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var path: [ComposerRoute] = []
    @State private var query = ""
    @State private var isSearching = false
    @State private var scope: SearchScope = .movies

    private var title: LocalizedStringKey {
        switch model.kind {
        case .collection: "Choose a collection"
        case .post: "Choose a movie or series"
        case .review: "What are you rating?"
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            root
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
                .navigationDestination(for: ComposerRoute.self) { route in
                    switch route {
                    case .films(let c): ComposerFilms(collection: c) { path.append(.write(.movie($0))) }
                    case .write(let subject): ComposerWrite(model: model, subject: subject) { dismiss() }
                    }
                }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private var root: some View {
        if model.kind == .collection {
            list
        } else {
            let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ZStack {
                if searching {
                    SearchResultsView(
                        query: query, scope: scope,
                        onOpen: { item in
                            if item.kind == .title { path.append(.write(.movie(item.movie))) }
                        }, opaque: false)
                } else {
                    list
                }
            }
            .searchable(
                text: $query, isPresented: $isSearching, placement: .navigationBarDrawer(displayMode: .always),
                prompt: scope.prompt
            )
            .searchScopes($scope) {
                Text("Movies").tag(SearchScope.movies)
                Text("Series").tag(SearchScope.series)
            }
        }
    }

    /// Те же подборки, что во вкладке «Collections»: сверху «Watch later» и «Watched».
    private var list: some View {
        List {
            Section {
                if let later = model.watchLater { row(later, systemImage: "clock.fill") }
                if let seen = model.watched { row(seen, systemImage: "eye.fill") }
            }
            Section("Collections") {
                let mine = model.mine
                if mine.isEmpty {
                    Text("You have no collections yet.").font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(mine) { row($0, systemImage: nil) }
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func row(_ c: MovieCollection, systemImage: String?) -> some View {
        Button {
            path.append(model.kind == .collection ? .write(.collection(c)) : .films(c))
        } label: {
            HStack(spacing: 12) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.title3).foregroundStyle(Color.accentColor)
                        .frame(width: 48, height: 48)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    PosterImage(path: c.coverPath, title: c.title, size: .w185, ratio: 1.0).frame(width: 48)
                }
                VStack(alignment: .leading) {
                    Text(c.title).foregroundStyle(.primary)
                    Text(filmsText(c.items.count)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Фильмы одной подборки: выбрать, о каком речь.
private struct ComposerFilms: View {
    let collection: MovieCollection
    let onPick: (Movie) -> Void

    var body: some View {
        List {
            ForEach(collection.sortedItems) { item in
                Button { onPick(Movie(item: item)) } label: {
                    CompactMovieRow(movie: Movie(item: item), linked: false)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay {
            if collection.items.isEmpty {
                ContentUnavailableView("No movies here yet", systemImage: "film",
                    description: Text("Pick another collection or search for a title."))
            }
        }
        .navigationTitle(collection.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Последний шаг: текст (и оценка для ревью).
private struct ComposerWrite: View {
    @Bindable var model: PostComposerViewModel
    let subject: ComposerSubject
    let onDone: () -> Void
    @State private var text = ""
    @State private var rating = 0
    @State private var loaded = false
    @FocusState private var focused: Bool

    private var limit: Int {
        model.kind == .review ? ReviewRules.maxTextLength : PostRules.maxCaptionLength
    }
    private var remaining: Int { limit - text.count }
    private var trimmedEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var canPublish: Bool {
        guard !model.isBusy, remaining >= 0 else { return false }
        switch model.kind {
        case .review: return ReviewRules.ratingRange.contains(rating)
        case .post: return !trimmedEmpty
        case .collection: return true
        }
    }

    var body: some View {
        Form {
            Section { subjectRow }
            if model.kind == .review {
                Section("Your rating") { RatingPicker(rating: $rating) }
            }
            Section {
                TextField(placeholder, text: $text, axis: .vertical)
                    .lineLimit(4...10)
                    .focused($focused)
            } footer: {
                Text("Characters left: \(remaining)").foregroundStyle(remaining < 0 ? Color.red : .secondary)
            }
            if case .collection(let c) = subject, !c.isPublic, !c.isSystem {
                Section {} footer: {
                    Text("This collection is private. Publishing makes it public so everyone can see it.")
                }
            }
        }
        .navigationTitle(model.kind == .review ? "Rate" : "New post")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Publish") { Task { if await publish() { onDone() } } }.disabled(!canPublish)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if case .movie(let movie) = subject, model.kind == .review,
                let old = model.existingReview(movieID: movie.id)
            {
                rating = old.rating
                text = old.text
            } else if model.kind != .review {
                focused = true
            }
        }
        .errorAlert($model.errorMessage)
    }

    private var placeholder: LocalizedStringKey {
        switch model.kind {
        case .collection: "Say something about this collection (optional)"
        case .post: "What do you want to say about it?"
        case .review: "What do you think about it? (optional)"
        }
    }

    @ViewBuilder
    private var subjectRow: some View {
        switch subject {
        case .collection(let c):
            HStack(spacing: 12) {
                PosterImage(path: c.coverPath, title: c.title, size: .w185, ratio: 1.0).frame(width: 48)
                VStack(alignment: .leading) {
                    Text(c.title).font(.headline)
                    Text(filmsText(c.items.count)).font(.caption).foregroundStyle(.secondary)
                }
            }
        case .movie(let m):
            CompactMovieRow(movie: m, linked: false)
        }
    }

    private func publish() async -> Bool {
        switch subject {
        case .collection(let c): await model.publish(collection: c, caption: text)
        case .movie(let m):
            if model.kind == .review {
                await model.publish(review: m, rating: rating, text: text.trimmingCharacters(in: .whitespacesAndNewlines))
            } else {
                await model.publish(topic: m, text: text)
            }
        }
    }
}
