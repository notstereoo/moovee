import SwiftUI

struct CollectionsView: View {
    var body: some View {
        // NavigationStack — корень вкладки (а не ViewModelHost): иначе при первом открытии вкладки меню
        // сбрасывалось обратно в Feed.
        NavigationStack {
            ViewModelHost(make: { $0.makeCollectionsViewModel() }) { CollectionsContent(model: $0) }
        }
    }
}

/// Экран всех сохранённых фильмов.
private struct SavedRoute: Hashable {}

private struct CollectionsContent: View {
    @Bindable var model: CollectionsViewModel
    @State private var showEditor = false
    /// Вид списка: крупные карточки или компактные строки. Запоминается между запусками.
    @AppStorage("collectionsCompact") private var compact = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenTitle(title: "Collections").padding(.top, -1)
                GlassSegmented(
                    selection: $model.scope, options: CollectionsViewModel.Scope.allCases, lines: 2
                ) { Text($0.title) }
                .padding(.horizontal)

                // «Saved» — своя подборка, всегда закреплена первой.
                if model.scope == .mine { savedRow }

                let list = model.visible
                if list.isEmpty {
                    emptyState.padding(.top, 40)
                } else if compact {
                    LazyVStack(spacing: 2) {
                        ForEach(list) { compactRow($0) }
                    }
                    .padding(.horizontal, 16)
                } else {
                    LazyVStack(spacing: 18) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { index, c in
                            CollectionShowcaseCard(
                                collection: c, saves: model.saveCount(of: c), showsSave: isOthers(c),
                                isSaved: model.isSaved(c), mirrored: index % 2 == 1,
                                onToggleSave: { model.toggleSave(c) })
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .pinnedButton {
            HStack(spacing: 10) {
                headerButton(compact ? "rectangle.grid.1x2" : "list.bullet", label: compact ? "Card view" : "Compact view") {
                    withAnimation(.snappy) { compact.toggle() }
                }
                headerButton("plus", label: "New collection") { showEditor = true }
            }
        }
        .sheet(isPresented: $showEditor) { CollectionEditorView() }
        .errorAlert($model.errorMessage)
        .navigationDestination(for: SavedRoute.self) { _ in SavedMoviesView(model: model) }
        .appDestinations()
    }

    private func headerButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Color.primary)
                .frame(width: 44, height: 44).glassCircle()
        }
        .accessibilityLabel(label)
    }

    private func isOthers(_ c: MovieCollection) -> Bool { c.owner?.id != model.currentUserID }

    private var savedRow: some View {
        NavigationLink(value: SavedRoute()) {
            HStack(spacing: 12) {
                CollectionRowLabel(
                    title: String(localized: "Saved"), films: model.savedMovies.count, isPublic: false,
                    symbol: "bookmark.fill")
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private func compactRow(_ c: MovieCollection) -> some View {
        HStack(spacing: 12) {
            NavigationLink(value: c) { CollectionRowLabel(collection: c) }
                .buttonStyle(.plain)
            if isOthers(c) {
                SaveCollectionButton(isSaved: model.isSaved(c), size: 36) { model.toggleSave(c) }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.scope == .mine {
            ContentUnavailableView {
                Label("No collections yet", systemImage: "rectangle.stack.badge.plus")
            } description: {
                Text("Create your first collection and save movies to it from the feed and search.")
            } actions: {
                Button("Create collection") { showEditor = true }.buttonStyle(.borderedProminent)
            }
        } else if model.scope == .savedCollections {
            ContentUnavailableView(
                "No saved collections", systemImage: "bookmark",
                description: Text("Tap the bookmark on other people's collections to keep them here."))
        } else {
            ContentUnavailableView(
                "Nothing to show yet", systemImage: "globe",
                description: Text("Other users' public collections will appear here."))
        }
    }
}

/// Все сохранённые фильмы подряд (новые сверху).
private struct SavedMoviesView: View {
    let model: CollectionsViewModel
    /// Сколько фильмов показано; растёт по мере прокрутки.
    @State private var shownCount = 30
    private let pageSize = 30

    var body: some View {
        let all = model.savedMovies
        let shown = Array(all.prefix(shownCount))
        ScrollView {
            if all.isEmpty {
                ContentUnavailableView(
                    "Saved", systemImage: "bookmark", description: Text("Movies you save")
                ).padding(.top, 60)
            } else {
                MovieGrid(movies: shown, showsSave: true, onAppearCard: { movie in
                    if movie.id == shown.last?.id, shownCount < all.count { shownCount += pageSize }
                })
                .padding(.vertical, 12)
            }
        }
        .navigationTitle("Saved")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .softTopEdge()
    }
}
