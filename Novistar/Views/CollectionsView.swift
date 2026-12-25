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

private extension AnyTransition {
    /// Смена вида списка: новый элемент чуть вырастает и проявляется, прежний гаснет в самом начале движения,
    /// чтобы не накладываться на съезжающиеся строки.
    static var viewModeSwitch: AnyTransition {
        .asymmetric(
            insertion: .scale(scale: 0.94, anchor: .top).combined(with: .opacity),
            removal: .modifier(active: EarlyFade(progress: 0), identity: EarlyFade(progress: 1)))
    }
}

/// Непрозрачность уходит в ноль уже на 40% пути анимации.
private struct EarlyFade: ViewModifier, Animatable {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(max(0, min(1, progress * 2.5 - 1.5)))
    }
}

private extension SystemList {
    var symbol: String {
        self == .saved ? CollectionRowLabel.allSavedSymbol : CollectionRowLabel.watchedSymbol
    }
}

private struct CollectionsContent: View {
    @Bindable var model: CollectionsViewModel
    @State private var showEditor = false
    @State private var isDragging = false
    /// Подборка, отъехавшая свайпом, и та, которую спрашиваем удалить.
    @State private var swipedID: UUID?
    @State private var pendingDelete: MovieCollection?
    /// Вид списка: крупные карточки или компактные строки. Запоминается между запусками.
    /// `@State`, а не `@AppStorage`: изменения из UserDefaults приходят без анимации.
    @State private var compact = UserDefaults.standard.bool(forKey: Self.compactKey)
    private static let compactKey = "collectionsCompact"

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenTitle(title: "Collections").padding(.top, -1)
                PillPicker(selection: $model.scope, options: CollectionsViewModel.Scope.allCases) { Text($0.title) }
                    .padding(.horizontal, 16)

                // «All Saved» и под ним «Watched» всегда закреплены первыми: крупными карточками или строками.
                if model.scope == .mine {
                    ForEach(SystemList.allCases, id: \.self) { kind in
                        VStack(spacing: 0) {
                            if compact {
                                systemRow(kind).transition(.viewModeSwitch)
                            } else {
                                systemCard(kind).transition(.viewModeSwitch)
                            }
                        }
                    }
                }

                let list = model.visible
                if list.isEmpty {
                    emptyState.padding(.top, 40)
                } else {
                    // Подборки (свои и добавленные чужие) можно переставить: зажать и перенести.
                    ReorderableStack(
                        items: list, spacing: compact ? 2 : 18, lazy: true, isDragging: $isDragging,
                        onMove: { model.moveVisible(from: $0, to: $1) }
                    ) { c in
                        // Свои удаляются свайпом влево; чужие только убираются галочкой.
                        // Соавтор не удаляет чужую подборку: выйти из неё можно внутри.
                        if c.owner?.id != model.currentUserID {
                            collectionItem(c, in: list)
                        } else {
                            collectionItem(c, in: list)
                                .swipeToDelete(id: c.id, openID: $swipedID, enabled: !isDragging) { pendingDelete = c }
                        }
                    }
                    // У каждого раздела своя стопка: размеры и жест не переезжают между ними.
                    .id(model.scope)
                    .padding(.horizontal, 16)
                }
            }
        }
        .scrollDisabled(isDragging)
        .onChange(of: model.scope) { swipedID = nil }
        .onChange(of: compact) {
            swipedID = nil
            UserDefaults.standard.set(compact, forKey: Self.compactKey)
        }
        .alert(
            "Delete collection \"\(pendingDelete?.title ?? "")\"?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { c in
            Button("Delete", role: .destructive) { model.delete(c) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Movies in the catalog are unaffected, but the collection will be gone for good.")
        }
        .toolbar(.hidden, for: .navigationBar)
        .pinnedButton {
            HStack(spacing: 10) {
                headerButton(compact ? "rectangle.grid.1x2" : "list.bullet", label: compact ? "Card view" : "Compact view") {
                    withAnimation(.snappy(duration: 0.35)) { compact.toggle() }
                }
                headerButton("plus", label: "New collection") { showEditor = true }
            }
        }
        .sheet(isPresented: $showEditor) { CollectionEditorView() }
        .errorAlert($model.errorMessage)
        .navigationDestination(for: SystemList.self) { SavedMoviesView(model: model, list: $0) }
        .appDestinations()
    }

    private func headerButton(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Color.primary)
                .frame(width: 44, height: 44).glassCircle()
        }
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func collectionItem(_ c: MovieCollection, in list: [MovieCollection]) -> some View {
        // Общая обёртка: место элемента в стопке сохраняется, поэтому соседи плавно съезжаются и разъезжаются.
        VStack(spacing: 0) {
            if compact {
                compactRow(c).transition(.viewModeSwitch)
            } else {
                CollectionShowcaseCard(
                    collection: c, saves: model.saveCount(of: c), showsSave: isOthers(c), isSaved: model.isSaved(c),
                    mirrored: (list.firstIndex { $0.id == c.id } ?? 0) % 2 == 1, onToggleSave: { model.toggleSave(c) })
                .transition(.viewModeSwitch)
            }
        }
    }

    private func isOthers(_ c: MovieCollection) -> Bool { model.currentUserID.map { !c.canEdit($0) } ?? true }

    private func systemCard(_ kind: SystemList) -> some View {
        let items = model.items(of: kind)
        let posters = items.sorted { $0.addedAt > $1.addedAt }.compactMap(\.posterPath).prefix(CoverStack.maxCovers).map { Optional($0) }
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return NavigationLink(value: kind) {
            HStack(spacing: 16) {
                if posters.isEmpty {
                    Image(systemName: kind.symbol).font(.largeTitle)
                        .frame(width: 80, height: 120)
                        .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    PosterFan(paths: Array(posters), title: kind.title, mainWidth: 80)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(kind.title).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.8)
                    Text("\(filmsText(items.count)) · private").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .foregroundStyle(Color.primary)
            .padding(14)
            .frame(height: CollectionShowcaseCard.height)
            .background(Color.primary.opacity(0.09), in: shape)
            .contentShape(shape)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    /// Свёрнутый вид: такая же строка, как у остальных, и тонкая черта под ней.
    private func systemRow(_ kind: SystemList) -> some View {
        VStack(spacing: 6) {
            NavigationLink(value: kind) {
                CollectionRowLabel(
                    title: kind.title, films: model.items(of: kind).count, isPublic: false, symbol: kind.symbol)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 10).padding(.vertical, 6)
            Divider().padding(.horizontal, 10)
        }
        .padding(.horizontal, 16)
        // Расстояние до следующей строки — как между строками списка.
        .padding(.bottom, -10)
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
                Button("Create collection") { showEditor = true }.buttonStyle(.primary)
            }
        } else if model.scope == .savedCollections {
            ContentUnavailableView(
                "No added collections", systemImage: "bookmark",
                description: Text("Tap the bookmark on other people's collections to keep them here."))
        } else {
            ContentUnavailableView(
                "Nothing to show yet", systemImage: "globe",
                description: Text("Other users' public collections will appear here."))
        }
    }
}

/// «All Saved» или «Watched»: фильтр «всё / фильмы / сериалы», порядок и поиск по названию (открывается, если потянуть вниз).
private struct SavedMoviesView: View {
    let model: CollectionsViewModel
    let list: SystemList
    /// Сколько фильмов показано; растёт по мере прокрутки.
    @State private var shownCount = 30
    @State private var kind: SavedKind = .all
    @AppStorage private var sort: SavedSort
    @State private var query = ""
    @State private var showSearch = false
    @FocusState private var searching: Bool
    @State private var filter = SavedFilter()
    @State private var showFilters = false
    @State private var showAdd = false
    @Environment(AppDependencies.self) private var dependencies
    private let pageSize = 30

    private var target: MovieCollection? { list == .saved ? model.watchLater : model.watched }

    init(model: CollectionsViewModel, list: SystemList) {
        self.model = model
        self.list = list
        _sort = AppStorage(wrappedValue: .newest, list.sortKey)
    }

    var body: some View {
        let total = model.items(of: list)
        let all = savedItems(total, kind: kind, sort: sort, query: query, filter: filter).map(Movie.init(item:))
        let shown = Array(all.prefix(shownCount))
        ScrollView {
            VStack(spacing: 14) {
                if showSearch { searchField.transition(.move(edge: .top).combined(with: .opacity)) }
                if total.isEmpty {
                    AddMoviesPrompt { showAdd = true }.padding(.top, 60)
                } else {
                    PillPicker(selection: $kind, options: SavedKind.allCases) { Text($0.title) }
                        .padding(.horizontal, 16)
                    if all.isEmpty {
                        Text("Nothing found").foregroundStyle(.secondary).padding(.top, 40)
                        if filter.isActive {
                            Button("Reset filters") { filter = SavedFilter() }.font(.subheadline.weight(.semibold))
                        }
                    } else {
                        MovieGrid(movies: shown, showsSave: true, onAppearCard: { movie in
                            if movie.id == shown.last?.id, shownCount < all.count { shownCount += pageSize }
                        })
                    }
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        // Даже короткий список можно потянуть вниз, чтобы открыть поиск.
        .scrollBounceBehavior(.always)
        .scrollDismissesKeyboard(.immediately)
        .modifier(PullToReveal(enabled: !total.isEmpty) {
            withAnimation(.snappy) { showSearch = true }
        })
        .onChange(of: kind) { shownCount = pageSize }
        .onChange(of: query) { shownCount = pageSize }
        .onChange(of: filter) { shownCount = pageSize }
        // Жанры и длительность нужны фильтрам: у сохранённых из ленты и поиска их сначала нет.
        .task(id: total.count) { await backfillDetails(of: total, catalog: dependencies.catalog, limit: 200) }
        .sheet(isPresented: $showFilters) {
            SavedFilterSheet(filter: filter, items: savedItems(total, kind: kind, sort: sort, query: "")) { filter = $0 }
        }
        .sheet(isPresented: $showAdd) {
            if let target { AddMoviesSheet(target: target) }
        }
        .navigationTitle(list.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add movies")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showFilters = true } label: {
                    Image(systemName: filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                .disabled(total.isEmpty)
                .accessibilityLabel("Filters")
                .accessibilityValue(filter.isActive ? Text("\(filter.activeCount) selected") : Text(""))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(SavedSort.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Sort")
            }
        }
        .softTopEdge()
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(list == .saved ? "Search in All Saved" : "Search in Watched", text: $query)
                .focused($searching)
                .autocorrectionDisabled()
                .submitLabel(.search)
            Button {
                query = ""
                searching = false
                withAnimation(.snappy) { showSearch = false }
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close search")
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .contentShape(Capsule())
        .onTapGesture { searching = true }
        .background(Color.primary.opacity(0.08), in: Capsule())
        .padding(.horizontal, 16)
    }
}

/// Список потянули вниз дальше упора.
private struct PullToReveal: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < -50 } action: {
                _, pulled in
                if pulled && enabled { action() }
            }
        } else {
            content.refreshable { action() }
        }
    }
}
