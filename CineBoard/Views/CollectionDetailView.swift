import SwiftUI

struct CollectionDetailView: View {
    let collection: MovieCollection

    var body: some View {
        ViewModelHost(make: { $0.makeCollectionDetailViewModel(collection) }) { CollectionDetailContent(model: $0) }
    }
}

private struct CollectionDetailContent: View {
    @Bindable var model: CollectionDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false
    @State private var editMode: EditMode = .inactive
    @State private var confirmDelete = false
    @State private var movieToSave: Movie?

    private var collection: MovieCollection { model.collection }

    var body: some View {
        switch model.availability {
        case .removed:
            ContentUnavailableView("Collection unavailable", systemImage: "eye.slash")
        case .privateToViewer:
            ContentUnavailableView(
                "Collection unavailable", systemImage: "lock.fill",
                description: Text("The author made this collection private."))
        case .available:
            content
        }
    }

    private var content: some View {
        List {
            header
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                .listRowSeparator(.hidden)
                .moveDisabled(true)
            if collection.items.isEmpty {
                ContentUnavailableView(
                    "Nothing here yet", systemImage: "film.stack",
                    description: Text(
                        model.isOwner
                            ? "Add movies from the feed and search with the plus button."
                            : "This collection has no movies yet.")
                )
                .listRowSeparator(.hidden).moveDisabled(true)
            } else if model.movies.isEmpty {
                ContentUnavailableView.search(text: model.query).listRowSeparator(.hidden).moveDisabled(true)
            } else {
                ForEach(model.movies) { movie in
                    MovieRow(
                        movie: movie, rating: model.communityRating(of: movie.id), reordering: editMode.isEditing,
                        onSave: { movieToSave = movie }
                    )
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                    .contextMenu {
                        ForEach(ownerActions(for: movie)) { a in
                            Button(role: a.isDestructive ? .destructive : nil) {
                                a.handler()
                            } label: {
                                Label(a.title, systemImage: a.systemImage)
                            }
                        }
                    }
                }
                .onMove(perform: model.isOwner ? { model.moveItems(from: $0, to: $1) } : nil)
            }
            TMDBAttribution().listRowSeparator(.hidden).moveDisabled(true)
        }
        .listStyle(.plain)
        .environment(\.editMode, $editMode)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $model.query, prompt: "Search in collection")
        .toolbar {
            if !collection.items.isEmpty && !editMode.isEditing {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Sort", selection: $model.sort) {
                            ForEach(CollectionSort.allCases) { Label($0.title, systemImage: $0.systemImage).tag($0) }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down.circle")
                    }
                    .accessibilityLabel("Sort")
                    .accessibilityValue(model.sort.title)
                }
            }
            if editMode.isEditing {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { withAnimation { editMode = .inactive } }
                }
            } else if model.isOwner {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if !collection.isWatchLater { Button("Edit", systemImage: "pencil") { showEdit = true } }
                        if collection.items.count > 1 {
                            Button("Reorder movies", systemImage: "arrow.up.and.down.text.horizontal") {
                                model.query = ""
                                model.sort = .manual
                                withAnimation { editMode = .active }
                            }
                        }
                        if !collection.isWatchLater {
                            Button("Delete collection", systemImage: "trash", role: .destructive) { confirmDelete = true }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Collection actions")
                }
            }
        }
        .sheet(isPresented: $showEdit) { CollectionEditorView(collection: collection) }
        .sheet(item: $movieToSave) { SaveToCollectionSheet(movie: $0) }
        .confirmationDialog(
            "Delete collection \"\(collection.title)\"?", isPresented: $confirmDelete, titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { if model.delete() { dismiss() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Movies in the catalog are unaffected, but the collection will be gone for good.")
        }
        .errorAlert($model.errorMessage)
        .task { await model.backfillMissingDetails() }
    }

    /// Название крупно под кнопкой «назад», ниже мелко число фильмов, статус и сохранения,
    /// затем автор и жанры подборки в прозрачных рамках (самые частые слева).
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(collection.title)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 6) {
                Text(filmsText(collection.items.count))
                Text("·")
                HStack(spacing: 4) {
                    Image(systemName: collection.isPublic ? "globe" : "lock.fill")
                    Text(collection.isPublic ? "Public" : "Private")
                }
                if !collection.isWatchLater {
                    Text("·")
                    Text(savesText(model.saveCount))
                }
            }
            .font(.caption).foregroundStyle(.secondary)

            if !collection.details.isEmpty { Text(collection.details).padding(.top, 2) }

            if let owner = collection.owner, !collection.isWatchLater {
                HStack(spacing: 8) {
                    AvatarView(user: owner, size: 30)
                    Text(owner.shownName).font(.callout.weight(.semibold))
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.top, 4)
                // Ссылка под строкой — без лишнего шеврона, который List рисует у NavigationLink.
                .background { NavigationLink(value: owner) { EmptyView() }.opacity(0) }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Open author profile \(owner.shownName)")
                .accessibilityAddTraits(.isLink)
            }

            let genres = model.genreRanking
            if !genres.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(genres, id: \.self) { genre in
                        Text(genre)
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .overlay(Capsule().stroke(Color.primary.opacity(0.28), lineWidth: 1))
                    }
                }
                .padding(.top, 4)
            }

            socialRow
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Сохранить подборку себе — только для чужих.
    @ViewBuilder
    private var socialRow: some View {
        if model.canInteract {
            Button {
                model.toggleSave()
            } label: {
                Label(model.isSaved ? "Saved" : "Save", systemImage: model.isSaved ? "bookmark.fill" : "bookmark")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .padding(.top, 6)
            .accessibilityLabel(model.isSaved ? "Remove from saved collections" : "Save collection")
        }
    }

    private func ownerActions(for movie: Movie) -> [CardAction] {
        guard model.isOwner else { return [] }
        return [
            CardAction(title: "Make cover", systemImage: "photo") { model.setCover(movieID: movie.id) },
            CardAction(title: "Remove from collection", systemImage: "trash", isDestructive: true) {
                model.remove(movieID: movie.id)
            },
        ]
    }
}

/// Строка фильма: слева обложка со свечением (как на странице фильма), справа краткая информация.
private struct MovieRow: View {
    let movie: Movie
    let rating: CommunityRating?
    let reordering: Bool
    let onSave: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            GlowPoster(path: movie.posterPath, title: movie.title)

            VStack(alignment: .leading, spacing: 6) {
                Text(movie.title).font(.headline).lineLimit(3)
                if let line = yearAndRuntime { Text(line).font(.subheadline).foregroundStyle(.secondary) }
                if let g = movie.genres, !g.isEmpty {
                    Text(g.map(\.name).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                ratings
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !reordering { SaveMovieButton(movie: movie, onTap: onSave) }
        }
        // Невидимая ссылка под строкой: открывает фильм без стрелки-шеврона, которую List рисует у NavigationLink.
        .background {
            if !reordering { NavigationLink(value: movie) { EmptyView() }.opacity(0) }
        }
        .accessibilityElement(children: .contain)
    }

    private var yearAndRuntime: String? {
        var parts: [String] = []
        if let y = movie.year { parts.append(y) }
        if let rt = movie.runtime, rt > 0 { parts.append("\(rt) min") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var ratings: some View {
        if let r = movie.voteAverage, r > 0 {
            Label("TMDB \(String(format: "%.1f", r))", systemImage: "star.fill")
                .font(.subheadline).foregroundStyle(.orange)
        }
        if let rating { CommunityRatingLabel(rating: rating) }
    }
}
