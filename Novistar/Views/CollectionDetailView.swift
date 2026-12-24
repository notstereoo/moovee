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
    @State private var showAdd = false
    @State private var editMode: EditMode = .inactive
    @State private var confirmDelete = false
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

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
                .listRowBackground(Color.clear)
                .moveDisabled(true)
            if collection.items.isEmpty {
                Group {
                    if model.isOwner {
                        AddMoviesPrompt { showAdd = true }
                    } else {
                        ContentUnavailableView(
                            "Nothing here yet", systemImage: "film.stack",
                            description: Text("This collection has no movies yet."))
                    }
                }
                .listRowSeparator(.hidden).listRowBackground(Color.clear).moveDisabled(true)
            } else if model.movies.isEmpty {
                Group {
                    if model.selectedGenres.isEmpty {
                        ContentUnavailableView.search(text: model.query)
                    } else {
                        ContentUnavailableView(
                            "No movies with these genres", systemImage: "line.3.horizontal.decrease.circle",
                            description: Text("Tap a selected genre again to remove it from the filter."))
                    }
                }
                .listRowSeparator(.hidden).listRowBackground(Color.clear).moveDisabled(true)
            } else {
                ForEach(Array(model.movies.enumerated()), id: \.element.id) { index, movie in
                    Group {
                        if model.isCompact {
                            CompactMovieRow(movie: movie, inList: true, linked: !editMode.isEditing)
                                .contextMenu { menu(for: movie) }
                        } else {
                            MovieRow(
                                movie: movie, rating: model.communityRating(of: movie.id), reordering: editMode.isEditing,
                                mirrored: index % 2 == 1, rank: collection.editorialKey.isEmpty ? nil : index + 1
                            )
                            // Свайп, а не меню по долгому нажатию: в списке меню накрывает всю строку вместе с «+».
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) { menu(for: movie) }
                        }
                    }
                    // Вне режима перестановки долгое нажатие не должно поднимать строку: оно нужно кнопке «+».
                    .moveDisabled(!editMode.isEditing)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(
                        EdgeInsets(
                            top: model.isCompact ? 6 : 10, leading: 16, bottom: model.isCompact ? 6 : 10, trailing: 16))
                }
                .onMove(perform: model.isOwner ? { model.moveItems(from: $0, to: $1) } : nil)
            }
            TMDBAttribution().listRowSeparator(.hidden).listRowBackground(Color.clear).moveDisabled(true)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        // Фон — тот же градиент, что и у карточки подборки снаружи.
        .background {
            let theme = CollectionTheme.resolve(for: collection)
            LinearGradient(colors: [theme.top, theme.bottom], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .environment(\.editMode, $editMode)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .searchable(text: $model.query, prompt: "Search in collection")
        .toolbar {
            if !collection.items.isEmpty && !editMode.isEditing {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        withAnimation(.snappy) { model.isCompact.toggle() }
                    } label: {
                        Image(systemName: model.isCompact ? "rectangle.grid.1x2" : "list.bullet")
                    }
                    .accessibilityLabel(model.isCompact ? "Show large rows" : "Show compact list")
                }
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
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if model.isOwner { Button("Add movies", systemImage: "plus") { showAdd = true } }
                        ShareLink(item: shareText) { Label("Share collection", systemImage: "square.and.arrow.up") }
                        if model.isOwner && !collection.isSystem { Button("Edit", systemImage: "pencil") { showEdit = true } }
                        if model.isOwner && collection.items.count > 1 {
                            Button("Reorder movies", systemImage: "arrow.up.and.down.text.horizontal") {
                                model.query = ""
                                model.sort = .manual
                                withAnimation { editMode = .active }
                            }
                        }
                        if model.isOwner && !collection.isSystem {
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
        .sheet(isPresented: $showAdd) { AddMoviesSheet(target: collection) }
        .confirmationDialog(
            "Delete collection \"\(collection.title)\"?", isPresented: $confirmDelete, titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { if model.delete() { dismiss() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Movies in the catalog are unaffected, but the collection will be gone for good.")
        }
        .errorAlert($model.errorMessage)
        .task(id: collection.items.count) { await model.backfillMissingDetails() }
    }

    private var shareText: String {
        let films = collection.sortedItems.map { item in item.year.map { "\(item.title) (\($0.prefix(4)))" } ?? item.title }
        // Чужую приватную не открыть, поэтому ссылка только у открытых.
        let link = collection.isPublic && !collection.isSystem
            ? LinkedCollection(id: collection.id, ownerID: collection.owner?.id, editorialKey: collection.editorialKey)
            : nil
        return TitleLink.shareText(collectionTitle: collection.displayTitle, films: films, link: link)
    }

    /// Название крупно под кнопкой «назад», ниже мелко число фильмов, статус и сохранения,
    /// затем автор и жанры подборки в прозрачных рамках (самые частые слева).
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                Text(collection.displayTitle)
                    .font(.largeTitle.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if model.canInteract { saveButton }
            }

            HStack(spacing: 6) {
                Text(filmsText(collection.items.count))
                Text("·")
                HStack(spacing: 4) {
                    Image(systemName: collection.isPublic ? "globe" : "lock.fill")
                    Text(collection.isPublic ? "Public" : "Private")
                }
                if !collection.isSystem {
                    Text("·")
                    Text(savesText(model.saveCount))
                }
            }
            .font(.caption).foregroundStyle(.secondary)

            if !collection.details.isEmpty { Text(collection.details).padding(.top, 2) }

            if let owner = collection.owner, !collection.isSystem, collection.editorialKey.isEmpty, collection.isPublic {
                EngagementBar(target: .collection(id: collection.id, ownerID: owner.id))
                .padding(.top, 4)
            }

            if !collection.editorialKey.isEmpty {
                Text("Collection by Novistar").font(.callout.weight(.semibold)).padding(.top, 4)
            } else if let owner = collection.owner, !collection.isSystem {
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
                        let on = model.selectedGenres.contains(genre)
                        Button {
                            withAnimation(.snappy) { model.toggleGenre(genre) }
                        } label: {
                            Text(genre)
                                .font(.footnote.weight(on ? .bold : .medium))
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(on ? Color.primary.opacity(0.18) : .clear, in: Capsule())
                                .overlay(Capsule().stroke(Color.primary.opacity(on ? 0.7 : 0.28), lineWidth: on ? 1.5 : 1))
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.selection, trigger: on)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .accessibilityHint("Filters movies by genre")
                    }
                }
                .padding(.top, 4)
            }

        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var saveButton: some View {
        SaveCollectionButton(isSaved: model.isSaved) { model.toggleSave() }
    }

    private func menu(for movie: Movie) -> some View {
        ForEach(ownerActions(for: movie)) { a in
            Button(role: a.isDestructive ? .destructive : nil) {
                a.handler()
            } label: {
                Label(a.title, systemImage: a.systemImage)
            }
        }
    }

    private func ownerActions(for movie: Movie) -> [CardAction] {
        guard model.isOwner else { return [] }
        return [
            CardAction(title: "Make cover", systemImage: "photo") { model.setCover(movieID: movie.id) },
            CardAction(
                title: collection.isWatchLater ? "Remove from Saved and collections" : "Remove from collection",
                systemImage: "trash", isDestructive: true
            ) {
                model.remove(movieID: movie.id)
            },
        ]
    }
}

/// Строка фильма: обложка (как на странице фильма) и краткая информация. Соседние строки зеркальны.
private struct MovieRow: View {
    let movie: Movie
    let rating: CommunityRating?
    let reordering: Bool
    let mirrored: Bool
    let rank: Int?

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            if mirrored {
                if !reordering { saveButton }
                info
                poster
            } else {
                poster
                info
                if !reordering { saveButton }
            }
        }
        // Высота строки всегда равна высоте обложки — ряды идут ровно при любом тексте.
        .frame(height: GlowPoster.width * 1.5)
        // Невидимая ссылка под строкой: открывает фильм без стрелки-шеврона, которую List рисует у NavigationLink.
        .background {
            if !reordering { NavigationLink(value: movie) { EmptyView() }.opacity(0) }
        }
        .accessibilityElement(children: .contain)
    }

    /// Кнопка по центру высоты постера.
    private var saveButton: some View { SaveMovieButton(movie: movie) }

    private var poster: some View {
        PosterImage(path: movie.posterPath, title: movie.title, size: .w500)
            .frame(width: GlowPoster.width)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }

    private var info: some View {
        VStack(alignment: mirrored ? .trailing : .leading, spacing: 6) {
            if let rank {
                Text("#\(rank)").font(.title3.weight(.heavy)).foregroundStyle(.secondary)
            }
            Text(movie.title).font(.headline).lineLimit(2)
            if let line = yearAndRuntime { Text(line).font(.subheadline).foregroundStyle(.secondary) }
            if let g = movie.genres, !g.isEmpty {
                Text(g.map(\.name).joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            ratings.padding(.top, 2)
        }
        .multilineTextAlignment(mirrored ? .trailing : .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: mirrored ? .topTrailing : .topLeading)
    }

    private var yearAndRuntime: String? {
        var parts: [String] = []
        if let y = movie.year { parts.append(y) }
        if let rt = movie.runtime, rt > 0 { parts.append("\(rt) min") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var ratings: some View {
        RatingBadges(tmdb: movie.voteAverage, novistar: rating?.average)
    }
}
