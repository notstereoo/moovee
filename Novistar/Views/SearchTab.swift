import SwiftUI

/// Пятая кнопка дока: поиск устроен один в один как на Home — тот же системный `searchable` со шкалой разделов,
/// тот же крестик и размытие сверху. Отличие одно: вместо переключателя «Movies / Series» в панели стоит заголовок.
struct SearchTab: View {
    @State private var path = NavigationPath()
    @State private var query = ""
    @State private var isSearching = false
    @State private var scope: SearchScope = .movies

    @ToolbarContentBuilder private var titleItem: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) {
                Text("Search").font(.largeTitle.bold()).fixedSize()
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Text("Search").font(.largeTitle.bold()).fixedSize()
            }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            SearchContent(query: query, scope: scope, path: $path, opaque: false)
                .navigationBarTitleDisplayMode(.inline)
                // Заголовок стоит в пустой панели над строкой поиска и не сдвигает её вниз.
                .toolbar { titleItem }
                .softTopEdge()
                .searchable(
                    text: $query, isPresented: $isSearching, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: scope.prompt
                )
                .searchScopes($scope) {
                    Text("Movies").tag(SearchScope.movies)
                    Text("Series").tag(SearchScope.series)
                    Text("People").tag(SearchScope.people)
                    Text("Collections").tag(SearchScope.collections)
                }
                .appDestinations()
        }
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
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    private var recents: RecentSearchStore { dependencies.recentSearches }

    var body: some View {
        VStack(spacing: 0) {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                history
            } else {
                SearchResultsView(query: query, scope: scope, onOpen: open, opaque: opaque)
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
            .padding(.top, 220)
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
                    AvatarView(name: item.name, size: 52)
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
