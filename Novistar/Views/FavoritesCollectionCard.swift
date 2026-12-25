import SwiftUI

/// Матовая кнопка «Favorites» в шапке профиля, напротив аватарки: контур сердца без цвета и подпись.
struct FavoritesButton: View {
    let user: UserAccount
    let films: Int
    let people: Int
    var body: some View {
        NavigationLink(value: ProfileRoute.favorites(user)) {
            HStack(spacing: 7) {
                Text("Favorites").font(.subheadline.weight(.semibold)).lineLimit(1)
                Image(systemName: "heart").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 16)
            .frame(height: 44)
            // Матовая подложка, а не системное стекло.
            .background(.ultraThinMaterial, in: Capsule())
            .contentShape(Capsule())
            .fixedSize()
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Favorites")
        .accessibilityValue("\(filmsText(films)) · \(peopleText(people))")
        .accessibilityAddTraits(.isButton)
    }
}

func peopleText(_ n: Int) -> String { n == 1 ? "1 person" : "\(n) people" }
