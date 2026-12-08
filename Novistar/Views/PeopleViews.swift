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
    @State private var showAllActing = false
    @State private var showAllCrew = false
    private let previewCount = 12

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                actionRow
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
            .padding(16)
        }
        .navigationTitle(model.ref.name)
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .task { await model.load() }
        .task(id: model.isFavorite) { model.reconcileFavoriteList() }
        .errorAlert(Binding(get: { model.errorMessage }, set: { model.errorMessage = $0 }))
    }

    private var header: some View {
        let person = model.person
        return HStack(alignment: .center, spacing: 16) {
            PersonAvatar(path: person?.profilePath ?? model.ref.profilePath, name: model.ref.name, size: 112)
                .shadow(color: Color.primary.opacity(0.25), radius: 16)
            VStack(alignment: .leading, spacing: 5) {
                Text(model.ref.name).font(.title.bold())
                if let dept = person?.knownForDepartment, !dept.isEmpty {
                    Text(dept).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                }
                if let life = person?.lifeSpan { Text(life).font(.footnote).foregroundStyle(.secondary) }
                if let place = person?.placeOfBirth, !place.isEmpty {
                    Text(place).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// Лайк (как в фильмах) и «Подписаться» — на новые фильмы актёра.
    @ViewBuilder
    private var actionRow: some View {
        if model.canSave {
            let liked = model.isFavorite
            let following = model.isFollowing
            HStack(spacing: 12) {
                Button { model.toggleFavorite() } label: {
                    Image(systemName: liked ? "heart.fill" : "heart")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(liked ? Color.pink : .primary)
                        .frame(width: 52, height: 52)
                        .glassCircle()
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(trigger: liked) { _, now in now ? .success : .impact(weight: .light) }
                .accessibilityLabel(liked ? "Remove from favorites" : "Add to favorites")

                Button { model.toggleFollow() } label: {
                    Text(following ? "Following" : "Follow")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(following ? Color.primary : .white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            following ? Color(.systemGray4) : Color.red,
                            in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(trigger: following) { _, now in now ? .success : .impact(weight: .light) }
                .accessibilityLabel(following ? "Unfollow" : "Follow")
            }
        }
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
        creditsGrid("Acting", person.actingCredits, expanded: $showAllActing, subtitle: { $0.character })
        creditsGrid("Behind the camera", person.crewCredits, expanded: $showAllCrew, subtitle: { $0.job })
    }

    @ViewBuilder
    private func creditsGrid(
        _ title: LocalizedStringKey, _ list: [PersonMovieCredit], expanded: Binding<Bool>,
        subtitle: @escaping (PersonMovieCredit) -> String?
    ) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(title).font(.headline)
                    Text(filmsText(list.count)).font(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], alignment: .leading, spacing: 16) {
                    ForEach(expanded.wrappedValue ? list : Array(list.prefix(previewCount)), id: \.listID) { credit in
                        NavigationLink(value: credit.movie) {
                            VStack(alignment: .leading, spacing: 4) {
                                PosterImage(path: credit.posterPath, title: credit.title, size: .w342)
                                Text(credit.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                                Text([credit.year, subtitle(credit)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.caption2).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if list.count > previewCount {
                    Button(expanded.wrappedValue ? "Show less" : "Show all \(list.count)") {
                        withAnimation { expanded.wrappedValue.toggle() }
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
        }
    }
}
