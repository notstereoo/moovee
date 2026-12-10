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

    var body: some View {
        scrollContent
    }

    private var scrollContent: some View {
        Group {
            ScrollView {
                VStack(spacing: 16) {
                    ScreenTitle(title: "Collections").padding(.top, -1)
                    Picker("Section", selection: $model.scope) {
                        ForEach(CollectionsViewModel.Scope.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    if model.scope == .mine {
                        if let later = model.watchLater { WatchLaterBlock(collection: later).padding(.horizontal, 16) }
                        if let seen = model.watched { WatchedBlock(collection: seen).padding(.horizontal, 16) }
                    }

                    let list = model.visible
                    if list.isEmpty {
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
