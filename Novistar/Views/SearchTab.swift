import SwiftUI

/// Вкладка поиска в духе Apple Music: крупный заголовок «Search» и под ним строка поиска лежат над лентой.
/// При прокрутке заголовок уезжает вверх вместе с лентой, а строка поиска поднимается и остаётся у Dynamic Island.
struct SearchTab: View {
    @State private var path = NavigationPath()
    @State private var query = ""
    @State private var scope: SearchScope = .all
    @State private var depth: CGFloat = 0
    @FocusState private var focused: Bool
    /// Растёт, когда пользователь повторно нажимает на вкладку Search: тогда открываем поиск с клавиатурой.
    var focusTick = 0

    private let titleHeight: CGFloat = 44
    private let fieldHeight: CGFloat = 44
    private let gap: CGFloat = 12
    private let scopesHeight: CGFloat = 44

    private var showsScopes: Bool { focused || !query.isEmpty }
    /// Насколько строка поиска успевает подняться: до верха области под Dynamic Island.
    private var pinDistance: CGFloat { titleHeight - 1 + gap - 4 }
    /// Место под шапку, которое занимает лента.
    private var inset: CGFloat {
        titleHeight - 1 + gap + fieldHeight + gap + (showsScopes ? scopesHeight + gap : 0) - (focused ? pinDistance : 0)
    }

    var body: some View {
        NavigationStack(path: $path) {
            SearchContent(query: query, scope: scope, path: $path, opaque: false, topInset: inset)
                .toolbar(.hidden, for: .navigationBar)
                .reportsScrollDepth($depth)
                .softTopEdge(strength: min(1, max(0, (depth - 6) / 50)), height: 130)
                .overlay(alignment: .top) { header }
                .animation(.easeInOut(duration: 0.25), value: showsScopes)
                .animation(.easeInOut(duration: 0.25), value: focused)
                .onChange(of: focusTick) { _, _ in focused = true }
                .appDestinations()
        }
    }

    private var header: some View {
        // С клавиатурой строка сразу уезжает к Dynamic Island, а заголовок скрывается.
        let pinned = focused ? pinDistance : min(depth, pinDistance)
        return ZStack(alignment: .top) {
            // Под закреплённой строкой лента плавно уходит в фон.
            LinearGradient(
                colors: [Color(.systemBackground), Color(.systemBackground).opacity(0.9), .clear],
                startPoint: .top, endPoint: .bottom)
                .frame(height: 190)
                .ignoresSafeArea(edges: .top)
                .opacity(focused ? 1 : min(1, max(0, (depth - 6) / 40)))
                .allowsHitTesting(false)
            VStack(spacing: gap) {
                ScreenTitle(title: "Search")
                    .padding(.top, -1)
                    .offset(y: focused ? 0 : -(depth - pinned))   // вместе с `pinned` ниже даёт полный ход вверх за лентой
                    .opacity(focused ? 0 : max(0, 1 - depth / titleHeight))
                searchField
                if showsScopes {
                    GlassSegmented(
                        selection: $scope, options: [.all, .movies, .series, .people, .collections]
                    ) { scope in
                        switch scope {
                        case .all: Text("All")
                        case .movies: Text("Movies")
                        case .series: Text("Series")
                        case .people: Text("People")
                        case .collections: Text("Collections")
                        }
                    }
                    .padding(.horizontal, 16)
                    .transition(.opacity)
                }
            }
            .offset(y: -pinned)
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(text: $query, prompt: Text(scope.prompt)) { EmptyView() }
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
                }
            }
            .padding(.horizontal, 12)
            .frame(height: fieldHeight)
            // Сам TextField — тонкая полоска в середине: без этого нажатие по лупе или краю строки ничего не делает.
            .contentShape(Capsule())
            .onTapGesture { focused = true }
            .glassCapsule()
            if focused {
                Button { query = ""; focused = false } label: {
                    Image(systemName: "xmark").font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
                        .frame(width: fieldHeight, height: fieldHeight).glassCircle()
                }
                .accessibilityLabel("Close search")
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .animation(.easeInOut(duration: 0.2), value: focused)
    }
}

/// Общее содержимое поиска (Home и вкладка Search): без запроса — недавно открытое, с запросом — результаты.
struct SearchContent: View {
    let query: String
    let scope: SearchScope
    @Binding var path: NavigationPath
    /// Перед переходом: убрать клавиатуру.
    var onWillOpen: () -> Void = {}
    /// На Home поиск лежит поверх ленты и должен её закрывать; на вкладке Search фона нет — контент виден сквозь док и строку.
    var opaque = true
    /// Отступ сверху под закреплённую шапку (вкладка Search).
    var topInset: CGFloat = 12
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    private var recents: RecentSearchStore { dependencies.recentSearches }

    var body: some View {
        VStack(spacing: 0) {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                history
            } else {
                SearchResultsView(query: query, scope: scope, onOpen: open, opaque: opaque, topInset: topInset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { if opaque { Color(.systemBackground).ignoresSafeArea(edges: .bottom) } }
        .onAppear {
            if let me = session.currentUser { recents.load(for: me.id) }
        }
    }

    private func open(_ item: RecentSearch) {
        recents.record(item)
        onWillOpen()
        switch item.kind {
        case .title: path.append(item.movie)
        case .person: path.append(PersonRef(id: item.number, name: item.name, profilePath: item.imagePath))
        case .user: if let id = item.userID { path.append(UserRoute(id: id)) }
        }
    }

    @ViewBuilder
    private var history: some View {
        if recents.items.isEmpty {
            ContentUnavailableView(
                "No recent searches", systemImage: "clock",
                description: Text("Movies, series and people you open from search will appear here.")
            )
            // Привязано к экрану (не к строке поиска и не к клавиатуре), поэтому текст не прыгает при открытии и закрытии поиска.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 150)
            .ignoresSafeArea(.all, edges: .top)
            .ignoresSafeArea(.keyboard)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Recently searched").font(.headline)
                        Spacer()
                        Button("Clear") { recents.clear() }.font(.subheadline)
                    }
                    .padding(.bottom, 10)
                    ForEach(recents.items) { item in
                        Button { open(item) } label: {
                            HStack(spacing: 8) {
                                row(item)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 8)
                        Divider()
                    }
                }
                .padding(16)
            }
            .contentMargins(.top, topInset, for: .scrollContent)
            .scrollDismissesKeyboard(.immediately)
        }
    }

    /// Все строки истории одной высоты, чтобы список шёл ровно.
    private func row(_ item: RecentSearch) -> some View {
        Group {
            switch item.kind {
            case .title: CompactMovieRow(movie: item.movie, linked: false)
            case .person:
                SearchPersonRow(name: item.name, detail: nil) {
                    PersonAvatar(path: item.imagePath, name: item.name, size: 52)
                }
            case .user:
                SearchPersonRow(name: item.name, detail: item.detail.map { "@\($0)" }) {
                    AvatarView(name: item.name, url: item.imagePath.flatMap { URL(string: $0) }, size: 52)
                }
            }
        }
        .frame(height: 70)
    }
}

/// Строка человека в поиске: круглая аватарка и имя.
struct SearchPersonRow<Avatar: View>: View {
    let name: String
    let detail: String?
    @ViewBuilder let avatar: Avatar

    var body: some View {
        HStack(spacing: 14) {
            avatar
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.subheadline.weight(.semibold))
                if let detail, !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
