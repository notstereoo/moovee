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

private struct CollectionsContent: View {
    @Bindable var model: CollectionsViewModel
    @State private var showEditor = false
    /// Сколько фильмов показано в Watch later / Watched; растёт по мере прокрутки.
    @State private var shownCount = 30
    private let pageSize = 30

    var body: some View {
        scrollContent
    }

    private var scrollContent: some View {
        Group {
            ScrollView {
                VStack(spacing: 16) {
                    ScreenTitle(title: "Collections").padding(.top, -1)
                    GlassSegmented(
                        selection: $model.scope, options: CollectionsViewModel.Scope.allCases
                    ) { Text($0.title) }
                    .padding(.horizontal)

                    let list = model.visible
                    if model.scope == .watchLater || model.scope == .watched {
                        movieGrid
                    } else if list.isEmpty {
                        emptyState.padding(.top, 40)
                    } else {
                        LazyVStack(spacing: 18) {
                            ForEach(Array(list.enumerated()), id: \.element.id) { index, c in
                                let others = c.owner?.id != model.currentUserID
                                CollectionShowcaseCard(
                                    collection: c, saves: model.saveCount(of: c), showsSave: others,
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
                Button { showEditor = true } label: {
                    Image(systemName: "plus").font(.title2).foregroundStyle(Color.primary)
                        .frame(width: 44, height: 44).glassCircle()
                }
                .accessibilityLabel("New collection")
            }
            .sheet(isPresented: $showEditor) { CollectionEditorView() }
            .errorAlert($model.errorMessage)
            .appDestinations()
        }
    }

    @ViewBuilder
    private var movieGrid: some View {
        let all = model.scopeMovies
        if all.isEmpty {
            ContentUnavailableView(
                model.scope == .watchLater ? "Watch later" : "Watched",
                systemImage: model.scope == .watchLater ? "clock" : "eye",
                description: Text(model.scope == .watchLater ? "Movies you save for later" : "Movies you have already seen")
            ).padding(.top, 40)
        } else {
            let shown = Array(all.prefix(shownCount))
            MovieGrid(movies: shown, onAppearCard: { movie in
                if movie.id == shown.last?.id, shownCount < all.count { shownCount += pageSize }
            })
            .onChange(of: model.scope) { shownCount = pageSize }
        }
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
        } else if model.scope == .saved {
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
