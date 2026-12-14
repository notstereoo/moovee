import SwiftUI

// MARK: - Маршруты

/// Полный список актёров или команды фильма.
enum CreditsRoute: Hashable {
    case cast(movieTitle: String, [CastMember])
    case crew(movieTitle: String, [CrewMember])
}

/// Человек в ряду или списке: ссылка на профиль и подпись (роль или должность).
struct StripPerson: Identifiable, Hashable {
    let id: String
    let ref: PersonRef
    let subtitle: String?
}

extension CastMember {
    var strip: StripPerson { StripPerson(id: listID, ref: ref, subtitle: character) }
}

extension CrewMember {
    var strip: StripPerson { StripPerson(id: listID, ref: ref, subtitle: job) }
}

// MARK: - Круглое фото

struct PersonAvatar: View {
    let path: String?
    let name: String
    var size: CGFloat = 72

    var body: some View {
        Group {
            if let url = TMDBImage.url(path, size > 100 ? .w342 : .w185) {
                RemoteImage(url: url) { placeholder }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.primary.opacity(0.1)))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Circle()
            .fill(ProfileColors.color(for: name))
            .overlay(
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white))
    }
}

// MARK: - Блоки на странице фильма

/// Заголовок-ссылка и горизонтальный ряд круглых фото (первые участники).
struct PeopleStrip: View {
    let title: LocalizedStringKey
    let route: CreditsRoute
    let people: [StripPerson]

    var body: some View {
        if !people.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink(value: route) {
                    HStack(spacing: 5) {
                        Text(title).font(.headline)
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("Shows all")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(people) { person in
                            NavigationLink(value: person.ref) {
                                VStack(spacing: 6) {
                                    PersonAvatar(path: person.ref.profilePath, name: person.ref.name, size: 76)
                                    Text(person.ref.name).font(.caption.weight(.semibold)).lineLimit(2)
                                    if let sub = person.subtitle, !sub.isEmpty {
                                        Text(sub).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                }
                                .multilineTextAlignment(.center)
                                .frame(width: 88)
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
    }
}

/// Полный список: актёры или команда по отделам.
struct CreditsListView: View {
    let route: CreditsRoute

    var body: some View {
        List {
            switch route {
            case .cast(_, let cast):
                Section {
                    ForEach(cast.sorted { ($0.order ?? .max) < ($1.order ?? .max) }) { row($0.strip) }
                }
            case .crew(_, let crew):
                let credits = Credits(cast: [], crew: crew)
                ForEach(credits.crewByDepartment(), id: \.department) { group in
                    Section(group.department) { ForEach(group.members) { row($0.strip) } }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
    }

    private var title: LocalizedStringKey {
        switch route {
        case .cast: "Cast"
        case .crew: "Crew"
        }
    }

    private func row(_ p: StripPerson) -> some View {
        NavigationLink(value: p.ref) {
            HStack(spacing: 12) {
                PersonAvatar(path: p.ref.profilePath, name: p.ref.name, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.ref.name)
                    if let sub = p.subtitle, !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
    }
}

// MARK: - Профиль человека

struct PersonView: View {
    let ref: PersonRef

    var body: some View {
        ViewModelHost(make: { $0.makePersonViewModel(ref: ref) }) { PersonContent(model: $0) }
    }
}

private struct PersonContent: View {
    let model: PersonViewModel
    @State private var bioExpanded = false
    @State private var depth: CGFloat = 0
    @Environment(\.colorScheme) private var colorScheme
    private let previewCount = 12

    /// Есть фото — большая шапка; без фото остаётся кружок с буквой.
    private var photoURL: URL? { TMDBImage.url(model.person?.profilePath ?? model.ref.profilePath, .w780) }

    var body: some View {
        let photo = photoURL
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let photo { PersonHeader(url: photo) }
                VStack(alignment: .leading, spacing: 22) {
                    header(hasPhoto: photo != nil)
                    switch model.phase {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                    case .failed(let message):
                        ErrorStateView(message: message) { Task { await model.load() } }
                    case .loaded:
                        if let person = model.person { details(person) }
                    }
                    TMDBAttribution()
                }
                .padding(.horizontal, 16)
                // В тёмной теме имя начинается на затемнённом низу фото, в светлой — под обрезанным кадром.
                .padding(.top, photo == nil || colorScheme == .light ? 16 : -36)
                .padding(.bottom, 16)
            }
        }
        .coordinateSpace(name: PersonHeader.scrollSpace)
        .background(Color(.systemBackground).ignoresSafeArea())
        .toolbarColorScheme(colorScheme == .dark ? .dark : nil, for: .navigationBar)
        .ignoresSafeArea(edges: photo == nil ? [] : .top)
        .navigationTitle(photo == nil ? model.ref.name : "")
        .navigationBarTitleDisplayMode(.inline)
        .reportsScrollDepth($depth)
        // Над фото в покое размытия нет, оно появляется при прокрутке.
        .softTopEdge(strength: photo == nil ? 1 : min(1, max(0, (depth - 120) / 120)), height: 130)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { moreMenu }
        }
        .sensoryFeedback(trigger: model.isFavorite) { _, now in now ? .success : .impact(weight: .light) }
        .task { await model.load() }
        .task(id: model.isFavorite) { model.reconcileFavoriteList() }
        .errorAlert(Binding(get: { model.errorMessage }, set: { model.errorMessage = $0 }))
    }

    /// Имя, под ним «Подписаться» и сведения о человеке.
    private func header(hasPhoto: Bool) -> some View {
        let person = model.person
        return VStack(spacing: 10) {
            if !hasPhoto {
                PersonAvatar(path: nil, name: model.ref.name, size: 112)
            }
            Text(model.ref.name).font(.largeTitle.bold()).multilineTextAlignment(.center)
            if model.canSave { followButton }
            VStack(spacing: 4) {
                if let dept = person?.knownForDepartment, !dept.isEmpty {
                    Text(dept).font(.subheadline.weight(.medium))
                }
                if let life = person?.lifeSpan { Text(life).font(.footnote) }
                if let place = person?.placeOfBirth, !place.isEmpty {
                    Text(place).font(.footnote)
                }
            }
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    /// Троеточие справа сверху: добавить в любимые и поделиться.
    private var moreMenu: some View {
        let name = model.person?.name ?? model.ref.name
        return Menu {
            if model.canSave {
                Button { toggleFavorite() } label: {
                    Label(favoriteTitle, systemImage: model.isFavorite ? "heart.slash" : "heart")
                }
            }
            ShareLink(item: TitleLink.shareText(personID: model.ref.id, name: name), preview: SharePreview(name)) {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("More")
    }

    private var favoriteTitle: LocalizedStringKey {
        if model.isFavorite { return "Remove from Favorites" }
        return model.targetRole == .director ? "Add Director to Favorites" : "Add Actor to Favorites"
    }

    private func toggleFavorite() {
        let was = model.isFavorite
        model.toggleFavorite()
        guard model.isFavorite != was else { return }
        ToastCenter.shared.show(
            was ? String(localized: "Removed from Favorites") : String(localized: "Added to Favorites"))
    }

    /// «Подписаться» — на новые фильмы актёра.
    private var followButton: some View {
        let following = model.isFollowing
        return Button { model.toggleFollow() } label: {
            Text(following ? "Following" : "Follow")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(following ? Color.primary : .white)
                .padding(.horizontal, 22)
                .frame(minHeight: 34)
                .background(following ? Color(.systemGray4) : Color.red, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(trigger: following) { _, now in now ? .success : .impact(weight: .light) }
        .accessibilityLabel(following ? "Unfollow" : "Follow")
    }

    @ViewBuilder
    private func details(_ person: Person) -> some View {
        if let bio = person.biography, !bio.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("About").font(.headline)
                Text(bio).lineLimit(bioExpanded ? nil : 6)
                Button(bioExpanded ? "Less" : "More") { withAnimation { bioExpanded.toggle() } }
                    .font(.subheadline.weight(.semibold))
            }
        }
        creditsGrid(.acting, person.actingCredits)
        creditsGrid(.crew, person.crewCredits)
    }

    /// Первые четыре ряда; все фильмы открываются по заголовку.
    @ViewBuilder
    private func creditsGrid(_ kind: PersonFilmsRoute.Kind, _ list: [PersonMovieCredit]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink(value: PersonFilmsRoute(kind: kind, films: list)) {
                    HStack(spacing: 5) {
                        Text(kind.title).font(.headline)
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                        Text(filmsText(list.count)).font(.subheadline).foregroundStyle(.secondary).padding(.leading, 3)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint("Shows all")
                PersonFilmsGrid(kind: kind, films: Array(list.prefix(previewCount)))
            }
        }
    }
}

// MARK: - Фильмы человека

/// Все фильмы человека: где снимался или над чем работал.
struct PersonFilmsRoute: Hashable {
    enum Kind: Hashable {
        case acting, crew

        var title: LocalizedStringKey {
            switch self {
            case .acting: "Acting"
            case .crew: "Behind the camera"
            }
        }
    }

    let kind: Kind
    let films: [PersonMovieCredit]
}

private struct PersonFilmsGrid: View {
    let kind: PersonFilmsRoute.Kind
    let films: [PersonMovieCredit]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], alignment: .leading, spacing: 16) {
            ForEach(films, id: \.listID) { credit in
                NavigationLink(value: credit.movie) {
                    VStack(alignment: .leading, spacing: 4) {
                        PosterImage(path: credit.posterPath, title: credit.title, size: .w342)
                        Text(credit.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                        Text([credit.year, kind == .acting ? credit.character : credit.job]
                            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct PersonFilmsView: View {
    let route: PersonFilmsRoute

    var body: some View {
        ScrollView {
            PersonFilmsGrid(kind: route.kind, films: route.films).padding(16)
        }
        .navigationTitle(route.kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
    }
}
