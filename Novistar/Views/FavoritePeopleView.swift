import SwiftUI

/// Любимые актёры или режиссёры пользователя: сетка круглых фото.
struct FavoritePeopleView: View {
    let user: UserAccount
    var role: PersonRole = .actor

    var body: some View {
        ViewModelHost(make: { $0.makeProfileViewModel(user: user) }) { FavoritePeopleContent(model: $0, role: role) }
    }
}

private struct FavoritePeopleContent: View {
    let model: ProfileViewModel
    let role: PersonRole

    private var noun: String { role == .actor ? "actors" : "directors" }

    var body: some View {
        let list = model.favoritePeople(role: role)
        ScrollView {
            if list.isEmpty {
                ContentUnavailableView(
                    role == .actor ? "No favorite actors yet" : "No favorite directors yet", systemImage: "heart",
                    description: Text(
                        model.isMe
                            ? (role == .actor
                                ? "Tap the heart on an actor's page to add them here."
                                : "Tap the heart on a director's page to add them here.")
                            : (role == .actor
                                ? "This user hasn't picked any favorite actors yet."
                                : "This user hasn't picked any favorite directors yet."))
                )
                .padding(.top, 60)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 18) {
                    ForEach(list) { person in
                        NavigationLink(value: person) {
                            VStack(spacing: 6) {
                                PersonAvatar(path: person.profilePath, name: person.name, size: 96)
                                Text(person.name).font(.caption.weight(.semibold)).lineLimit(2)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if model.isMe {
                                Button("Remove from favorites", systemImage: "heart.slash", role: .destructive) {
                                    model.removeFavoritePerson(person, role: role)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle(
            model.isMe ? (role == .actor ? "Favorite actors" : "Favorite directors")
                : "\(model.user.shownName)'s favorite \(noun)")
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .errorAlert(Binding(get: { model.errorMessage }, set: { model.errorMessage = $0 }))
    }
}
