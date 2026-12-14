import SwiftUI

/// Цвет закреплённой коллекции «избранное»: стабильный «случайный» градиент по пользователю.
enum FavoritesTheme {
    static func theme(for user: UserAccount) -> CollectionTheme {
        let id = user.favoritesThemeID
        if let colors = CollectionTheme.parseCustom(id), CollectionTheme.isCustom(id) {
            return .custom(top: colors.top, bottom: colors.bottom)
        }
        if let chosen = CollectionTheme.theme(withID: id) { return chosen }
        let seed = user.username.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 9973 }
        return CollectionTheme.all[abs(seed) % CollectionTheme.all.count]
    }
}

/// Одна закреплённая коллекция в профиле: сверху стопка любимых фильмов, под ней наслоённые круглые аватарки актёров.
struct FavoritesCollectionCard: View {
    let user: UserAccount
    let movies: [FavoriteMovie]
    let people: [PersonRef]
    let isMe: Bool

    private var theme: CollectionTheme { FavoritesTheme.theme(for: user) }
    private var paths: [String?] {
        var seen = Set<String>()
        return movies.compactMap(\.posterPath).filter { seen.insert($0).inserted }.prefix(5).map { Optional($0) }
    }

    var body: some View {
        NavigationLink(value: ProfileRoute.favorites(user)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Favorites").font(.title3.bold()).foregroundStyle(.primary)
                    Image(systemName: "heart.fill").font(.subheadline).foregroundStyle(.pink)
                    Text(emptyHint ?? "\(filmsText(movies.count)) · \(peopleText(people.count))")
                        .font(.caption.weight(.medium)).foregroundStyle(.primary.opacity(0.7)).lineLimit(1)
                        .padding(.leading, 4)
                    Spacer(minLength: 0)
                }
                HStack(alignment: .center, spacing: 0) {
                    Group {
                        if paths.isEmpty {
                            Image(systemName: "heart.fill").font(.title).foregroundStyle(.white.opacity(0.85))
                                .frame(width: 60, height: 90)
                        } else {
                            PosterFan(paths: paths, title: "Favorites", mainWidth: 60)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Group {
                        if people.isEmpty {
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 48))
                                .foregroundStyle(.white.opacity(0.85))
                        } else {
                            PianoPeople(people: Array(people.prefix(5)))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background { AnimatedThemeBackground(theme: theme, seed: user.id) }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .background {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(theme.bottom).shadow(color: theme.bottom.opacity(0.3), radius: 14, y: 8)
            }
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var emptyHint: String? {
        guard movies.isEmpty else { return nil }
        return isMe ? String(localized: "Add movies with the heart on a movie page") : String(localized: "Nothing here yet")
    }
}

func peopleText(_ n: Int) -> String { n == 1 ? "1 person" : "\(n) people" }

/// Аватарки «пианино»: нижний ряд из трёх («белые клавиши»), над ним в стыках — верхний ряд («чёрные»). До пяти.
struct PianoPeople: View {
    let people: [PersonRef]
    private let size: CGFloat = 44
    private let step: CGFloat = 34
    private let rise: CGFloat = 30

    var body: some View {
        let bottom = Array(people.prefix(3))
        let top = Array(people.dropFirst(3))
        ZStack(alignment: .topLeading) {
            ForEach(Array(bottom.enumerated()), id: \.element.id) { i, person in
                avatar(person).offset(x: step * CGFloat(i), y: rise)
            }
            ForEach(Array(top.enumerated()), id: \.element.id) { i, person in
                avatar(person).offset(x: step * CGFloat(i) + step / 2, y: 0).zIndex(1)
            }
        }
        .frame(width: size + step * 2, height: size + rise, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func avatar(_ person: PersonRef) -> some View {
        PersonAvatar(path: person.profilePath, name: person.name, size: size)
            .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 2))
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
    }
}
