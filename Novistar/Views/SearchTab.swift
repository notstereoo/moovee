import SwiftUI

/// Пятая кнопка дока: поиск. Клавиатуру открывает сам пользователь нажатием на поле.
struct SearchTab: View {
    @State private var path = NavigationPath()
    @State private var query = ""
    @State private var scope: SearchScope = .movies
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                field
                Picker("Search in", selection: $scope) {
                    Text("Movies").tag(SearchScope.movies)
                    Text("Series").tag(SearchScope.series)
                    Text("People").tag(SearchScope.people)
                    Text("Collections").tag(SearchScope.collections)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 4)
                .zIndex(1)
                SearchContent(query: query, scope: scope, path: $path) { focused = false }
            }
            .toolbar(.hidden, for: .navigationBar)
            .appDestinations()
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(scope.prompt, text: $query)
                .focused($focused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Color(.secondarySystemBackground), in: Capsule())
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

/// Общее содержимое поиска (Home и вкладка Search): без запроса — недавно открытое, с запросом — результаты.
struct SearchContent: View {
    let query: String
    let scope: SearchScope
    @Binding var path: NavigationPath
    /// Перед переходом: убрать клавиатуру.
    var onWillOpen: () -> Void = {}
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    private var recents: RecentSearchStore { dependencies.recentSearches }

    var body: some View {
        VStack(spacing: 0) {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                history
            } else {
                SearchResultsView(query: query, scope: scope, onOpen: open)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground), ignoresSafeAreaEdges: .bottom)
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
                description: Text("Movies, series and people you open from search will appear here."))
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Recently searched").font(.headline)
                        Spacer()
                        Button("Clear") { recents.clear() }.font(.subheadline)
                    }
                    ForEach(recents.items) { item in
                        Button { open(item) } label: { row(item) }
                            .buttonStyle(.plain)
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
