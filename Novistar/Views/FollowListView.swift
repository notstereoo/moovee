import SwiftUI

/// Список подписчиков или подписок пользователя.
struct FollowListView: View {
    let user: UserAccount
    let kind: FollowListViewModel.Kind

    var body: some View {
        ViewModelHost(make: { $0.makeFollowListViewModel(user: user, kind: kind) }) { FollowListContent(model: $0) }
    }
}

private struct FollowListContent: View {
    @Bindable var model: FollowListViewModel
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        VStack(spacing: 0) {
            if model.showsGroups {
                Picker("Show", selection: $model.group) {
                    Text("Users").tag(FollowListViewModel.Group.users)
                    Text("Actors").tag(FollowListViewModel.Group.actors)
                    Text("Directors").tag(FollowListViewModel.Group.directors)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            list
        }
        .navigationTitle(Text(model.kind.title))
        .navigationBarTitleDisplayMode(.inline)
        .softTopEdge()
        .task { await model.loadDepartments() }
        .keepsFollowsFresh(model.ownID)
        .errorAlert($model.errorMessage)
    }

    @ViewBuilder
    private var list: some View {
        switch model.group {
        case .users: usersList
        case .actors: peopleList(model.people(in: .actors), empty: "Not following any actors yet")
        case .directors: peopleList(model.people(in: .directors), empty: "Not following any directors yet")
        }
    }

    @ViewBuilder
    private var usersList: some View {
        let users = model.users.filter { !dependencies.moderation.isBlocked($0.id) }
        if users.isEmpty {
            ContentUnavailableView(
                model.kind == .followers ? "No followers yet" : "Not following anyone yet",
                systemImage: "person.2")
        } else {
            List(users) { user in
                HStack(spacing: 8) {
                    NavigationLink(value: user) {
                        HStack(spacing: 12) {
                            AvatarView(user: user, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(user.shownName).font(.body.weight(.semibold))
                                Text("@\(user.username)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                    if model.canManage { unfollowButton { model.unfollow(user) } }
                }
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private func peopleList(_ people: [PersonRef], empty: LocalizedStringKey) -> some View {
        if people.isEmpty {
            ContentUnavailableView(empty, systemImage: "person.crop.rectangle")
        } else {
            List(people) { person in
                HStack(spacing: 8) {
                    NavigationLink(value: person) {
                        HStack(spacing: 12) {
                            PersonAvatar(path: person.profilePath, name: person.name, size: 44)
                            Text(person.name).font(.body.weight(.semibold)).lineLimit(2)
                        }
                    }
                    unfollowButton { model.unfollow(person) }
                }
            }
            .listStyle(.plain)
        }
    }

    private func unfollowButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("Unfollow")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color(.systemGray4), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}
