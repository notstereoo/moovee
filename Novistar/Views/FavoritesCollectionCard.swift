import SwiftUI

/// Строка «Favorites» в профиле: кликабельная надпись со стрелкой, справа — сколько фильмов и людей.
struct FavoritesLink: View {
    let user: UserAccount
    let films: Int
    let people: Int

    var body: some View {
        NavigationLink(value: ProfileRoute.favorites(user)) {
            HStack(spacing: 6) {
                Text("Favorites").font(.title3.bold())
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Text("\(filmsText(films)) · \(peopleText(people))")
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

func peopleText(_ n: Int) -> String { n == 1 ? "1 person" : "\(n) people" }
